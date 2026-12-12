function out_path = loading_window_shard(array_index)
% ══════════════════════════════════════════════════════════════════
% LOADING_WINDOW_SHARD
% E1 on one array: max SINR's SINR loss for every loading, and the selective
% null's for every threshold, on the exact covariance.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = LOADING_WINDOW_SHARD(array_index)
%
%   EXACT COVARIANCE, NARROWBAND. At the carrier, with the TRUE steering
%   vectors a_s, a_j of one hardware build:
%
%       R_in = J a_j a_j' + I        R = R_in + S a_s a_s'      (sigma^2 = 1)
%
%   No snapshots and no estimation error, so what remains is exactly the
%   loading's two effects: null depth against the jammer and self-cancellation
%   through the clean model's e_s. Each case is a few small solves.
%
%   PORT POWERS, as [C1]-[C2]: S and J are quoted at the element port, so the
%   isotropic powers are SNR_port - G_port(signal) and JNR_port - G_port(jammer),
%   G_port the mean realized gain of the CLEAN elements toward that direction.
%
%   TRUTH BOUNDARY. The algorithms (max_sinr_weights, selective_null_weights)
%   see R and the CLEAN array only. The truth array sets R, the oracle and the
%   score.
%
%   loss = SINR_oracle - SINR_method, in dB, >= 0 (asserted): the oracle
%   R_in^-1 a_s is the true optimum for the true channel.
%
%   Input:
%       array_index : row of loading_window_design's arrays.
%
%   Output:
%       out_path : loading_window/results/<array>.mat with
%           loss_max_sinr  (pair x variant x snr x jnr x loading)  dB
%           loss_selective (pair x variant x snr x jnr x threshold) dB
%           n_nulled       (pair x variant x snr x jnr x threshold)
%           loss_quiescent (pair x variant x snr x jnr)            dB
%           oracle_db      (pair x variant x snr x jnr)            dB
%           pairs, variants (scale, seed), port gains, guard_deg, design.

this_folder = fileparts(mfilename('fullpath'));
ofdm_folder = fileparts(this_folder);
addpath(this_folder);
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
data_dir = fullfile(ofdm_folder, '..', '..', 'data');
out_dir  = fullfile(this_folder, 'results');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

% Loss below zero beyond rounding would mean the oracle is not the optimum,
% i.e. a bug in the scoring. Units: dB.
LOSS_TOLERANCE_DB = 1e-6;

design = loading_window_design();
folder    = design.arrays{array_index, 1};
component = design.arrays{array_index, 2};
phi_deg   = design.phi_deg;

% ── the clean array, its scope, its pairs ──
base = make_array(fullfile(data_dir, folder), component, 0, phi_deg);
guard_deg = zeros(1, 61);
for signal_deg = 0:60
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    guard_deg(signal_deg + 1) = profile.guard_deg;
    if ~profile.is_target_illuminated
        guard_deg(signal_deg + 1) = Inf;
    end
end
if all(~isfinite(guard_deg))
    error('loading_window_shard:NoScope', '%s: no illuminated signal angle in 0..60 deg at phi %g.', ...
          folder, phi_deg);
end
pair_rows = sweep_statistics_design(guard_deg);
pairs = pair_rows(pair_rows(:, 1) == design.pair_set, 2:3);

% ── the hardware variants: clean once, then each scale x build ──
variants = [0, NaN];
for scale = design.mismatch_scale(design.mismatch_scale > 0)
    for seed = design.hardware_seeds
        variants(end + 1, :) = [scale, seed]; %#ok<AGROW>
    end
end
truths = cell(size(variants, 1), 1);
for v = 1:size(variants, 1)
    if variants(v, 1) == 0
        truths{v} = base;
    else
        knobs = design.combined;
        knobs.phase_rms_deg = variants(v, 1) * knobs.phase_rms_deg;
        knobs.gain_rms_db   = variants(v, 1) * knobs.gain_rms_db;
        knobs.sigma_db      = knobs.sigma_db + 20 * log10(variants(v, 1));
        truths{v} = perturb_array_patterns(base, knobs, variants(v, 2));
    end
end

n_pairs = size(pairs, 1);
n_var   = size(variants, 1);
n_snr   = numel(design.snr_port_db);
n_jnr   = numel(design.jnr_port_db);
n_load  = numel(design.loading_factors);
n_thr   = numel(design.thresholds);

loss_max_sinr  = zeros(n_pairs, n_var, n_snr, n_jnr, n_load);
loss_selective = zeros(n_pairs, n_var, n_snr, n_jnr, n_thr);
n_nulled       = zeros(n_pairs, n_var, n_snr, n_jnr, n_thr, 'int8');
loss_quiescent = zeros(n_pairs, n_var, n_snr, n_jnr);
oracle_db      = zeros(n_pairs, n_var, n_snr, n_jnr);
signal_port_db = zeros(n_pairs, 1);
jammer_port_db = zeros(n_pairs, 1);

n_el = base.n_elements;
fprintf('%s (%d el): %d pairs x %d variants x %d SNR x %d JNR\n', base.name, n_el, ...
        n_pairs, n_var, n_snr, n_jnr);
tic;
for p = 1:n_pairs
    signal_deg = pairs(p, 1);
    jammer_deg = pairs(p, 2);
    clean = base;
    clean.profile.signal_theta_deg = signal_deg;
    clean.profile.signal_phi_deg   = phi_deg;
    clean_signal = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    clean_jammer = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, jammer_deg, phi_deg);
    signal_port_db(p) = 10 * log10(mean(abs(clean_signal) .^ 2));
    jammer_port_db(p) = 10 * log10(mean(abs(clean_jammer) .^ 2));
    quiescent = clean_signal / (clean_signal' * clean_signal);

    for v = 1:n_var
        a_s = steering_vector(truths{v}.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
        a_j = steering_vector(truths{v}.element_patterns, base.theta_deg, base.phi_deg, jammer_deg, phi_deg);
        for si = 1:n_snr
            S = 10 ^ ((design.snr_port_db(si) - signal_port_db(p)) / 10);
            for ji = 1:n_jnr
                J = 10 ^ ((design.jnr_port_db(ji) - jammer_port_db(p)) / 10);
                R_in = J * (a_j * a_j') + eye(n_el);
                R    = R_in + S * (a_s * a_s');

                sinr = @(w) S * abs(w' * a_s) ^ 2 / real(w' * R_in * w);
                oracle = S * real(a_s' * (R_in \ a_s));
                oracle_db(p, v, si, ji) = 10 * log10(oracle);
                loss_quiescent(p, v, si, ji) = 10 * log10(oracle / sinr(quiescent));

                for li = 1:n_load
                    w = max_sinr_weights(R, clean, design.loading_factors(li));
                    loss_max_sinr(p, v, si, ji, li) = 10 * log10(oracle / sinr(w));
                end
                for ti = 1:n_thr
                    [w, k] = selective_null_weights(R, clean, design.thresholds(ti));
                    loss_selective(p, v, si, ji, ti) = 10 * log10(oracle / sinr(w));
                    n_nulled(p, v, si, ji, ti) = k;
                end
            end
        end
    end
    if mod(p, 10) == 0
        fprintf('  %d/%d pairs, %.0f s\n', p, n_pairs, toc);
    end
end

all_losses = [loss_max_sinr(:); loss_selective(:); loss_quiescent(:)];
if any(~isfinite(all_losses)) || min(all_losses) < -LOSS_TOLERANCE_DB
    error('loading_window_shard:BadLoss', ...
        '%s: a loss is non-finite or below zero (min %g dB); the oracle must bound every method.', ...
        base.name, min(all_losses));
end

out_path = fullfile(out_dir, sprintf('%s.mat', base.name));
array_name = base.name;
save(out_path, 'loss_max_sinr', 'loss_selective', 'n_nulled', 'loss_quiescent', 'oracle_db', ...
     'pairs', 'variants', 'signal_port_db', 'jammer_port_db', 'guard_deg', 'design', ...
     'array_name', 'n_el', '-v7');
fprintf('%s done in %.0f s -> %s\n', base.name, toc, out_path);
end
