function out_path = loading_ofdm_shard(array_index, snr_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% LOADING_OFDM_SHARD
% E2 on one (array, port SNR): the loading window and the selective null on
% Wi-Fi packets, measured band, clean calibration / real hardware.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = LOADING_OFDM_SHARD(array_index, snr_index)
%   out_path = LOADING_OFDM_SHARD(array_index, snr_index, pair_limit)
%
%   Every pair x variant x port JNR of loading_ofdm_design at one port SNR.
%   Per case, ONE packet set (run_ofdm_closed_loop, CW tone, steady jammer)
%   serves every approach:
%     quiescent, detect & null (antijam_clear, unmodified),
%     max SINR at every L of the design (max_sinr_weights, unmodified),
%     the selective null at every tau (selective_null_weights).
%   The algorithms see the clean measured array; packets, closed-form MER
%   and the oracle use the truth (perturb_array_patterns of it, or itself).
%
%   PER CASE it stores
%     mer      (n_app)  closed-form MER on the truth, mean over scored packets.
%     ltf      (n_app)  MER after the Wi-Fi receiver's own LTF equalisation.
%     oracle             the best single weight's MER on the truth.
%     analytic_loading / analytic_selective (7 each): E1's narrowband loss
%                        for this very case (exact covariance at the carrier,
%                        same pair, hardware and powers), so E1 and E2 are
%                        compared paired, not cell against cell.
%     nulled_mean / nulled_toggle (7 each): per tau, the mean number of
%                        directions the selective null nulled over the scored
%                        packets, and the fraction of scored packets on which
%                        that number changed from the previous packet.
%
%   Powers are at the element port of the CLEAN array (the nominal link
%   budget, as C2 and E1), so the hardware changes, not the scenario.
%
%   RESUMES after the last finished pair of an existing file of this design.
%   pair_limit (optional) runs only the first pairs: the smoke test.
%
%   Launch: matlab -batch "cd <this folder>; loading_ofdm_shard(1, 2)"
%
%   Inputs:
%       array_index : row of design.arrays.
%       snr_index   : entry of design.snr_port_db.
%       pair_limit  : OPTIONAL positive integer, or [].
%
%   Output:
%       out_path : results/ofdm/<array>_snr<SNR>.mat.

this_folder = fileparts(mfilename('fullpath'));
ofdm_folder = fileparts(this_folder);
addpath(this_folder);
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');   % stated in the report
data_dir = fullfile(ofdm_folder, '..', '..', 'data');
out_dir  = fullfile(this_folder, 'results', 'ofdm');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

design = loading_ofdm_design();
smoke = nargin >= 3 && ~isempty(pair_limit);

CARRIER_HZ        = 2.4e9;
BUILT_IN_LOADING  = 30;     % run_ofdm_closed_loop's own max SINR
LOSS_TOLERANCE_DB = 1e-6;   % analytic losses must be >= 0 (oracle bound)
lambda   = design.forgetting_lambda;
horizon  = round(1 / (1 - lambda));
settle   = 3 * horizon;
phi_deg  = design.phi_deg;
snr_port = design.snr_port_db(snr_index);
loads    = design.loading_factors;
taus     = design.thresholds;
n_load   = numel(loads);
n_tau    = numel(taus);
n_jnr    = numel(design.jnr_port_db);
n_var    = size(design.variants, 1);

ofdm    = wifi_numerology(design.modulation_order, design.n_data_symbols);
tone_hz = design.tone_subcarriers * ofdm.subcarrier_spacing_hz;

% ── the approaches: built-in 3, then every other L, then every tau ──
extra_loads = loads(loads ~= BUILT_IN_LOADING);
EXTRAS = struct('name', {}, 'weights_fn', {});
for l = extra_loads
    EXTRAS(end + 1) = struct('name', sprintf('max_sinr_l%d', l), 'weights_fn', ...
        @(arr, jammer_state, covariance, samples) loaded_max_sinr(arr, covariance, l)); %#ok<AGROW>
end
for t = taus
    EXTRAS(end + 1) = struct('name', sprintf('selective_t%d', t), 'weights_fn', ...
        @(arr, jammer_state, covariance, samples) selective_extra(arr, covariance, t)); %#ok<AGROW>
end
names = [{'quiescent', 'detect_and_null', 'max_sinr_l30'}, {EXTRAS.name}];
n_app = numel(names);
loading_columns = zeros(1, n_load);          % column of each L of the grid in names
for li = 1:n_load
    loading_columns(li) = find(strcmp(names, sprintf('max_sinr_l%d', loads(li))));
end
selective_columns = 3 + numel(extra_loads) + (1:n_tau);
selective_extras  = numel(extra_loads) + (1:n_tau);   % index into extra_diagnostic

% ── the array, measured band ──
folder = design.arrays{array_index, 1};
base = make_array(fullfile(data_dir, folder), design.arrays{array_index, 3}, 0, phi_deg);
guard_deg = zeros(1, 61);
for signal_deg = 0:60
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    guard_deg(signal_deg + 1) = profile.guard_deg;
    if ~profile.is_target_illuminated
        guard_deg(signal_deg + 1) = Inf;
    end
end
pairs = pattern_noise_design(guard_deg);
if smoke
    pairs = pairs(1:pair_limit, :);
end
n_pairs = size(pairs, 1);
cache = load(fullfile(ofdm_folder, 'results', sprintf('phase_centres_%s.mat', base.name)), ...
             'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);
[cube, frequencies_hz, theta_deg, phi_grid] = ...
    load_ffs_sweep(fullfile(data_dir, design.arrays{array_index, 2}), design.arrays{array_index, 3});
measured = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_grid);
clear cube linear

truths = cell(1, numel(design.hardware_seeds) + 1);   % {clean, build 1..3}
truths{1} = measured;
for b = 1:numel(design.hardware_seeds)
    truths{b + 1} = perturb_array_patterns(measured, design.combined, design.hardware_seeds(b));
end

meta_columns = {'pair', 'set', 'signal_deg', 'jammer_deg', 'variant', 'scale', 'build', ...
                'noise_seed', 'snr_port_db', 'jnr_port_db', 'snr_iso_db', 'jnr_iso_db', 'oracle'};
n_cases = n_pairs * n_var * n_jnr;
meta                = zeros(n_cases, numel(meta_columns));
mer                 = zeros(n_cases, n_app);
ltf                 = zeros(n_cases, n_app);
analytic_loading    = zeros(n_cases, n_load);
analytic_selective  = zeros(n_cases, n_tau);
nulled_mean         = zeros(n_cases, n_tau);
nulled_toggle       = zeros(n_cases, n_tau);

out_path = fullfile(out_dir, sprintf('%s_snr%d.mat', base.name, snr_port));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
row = 0;
first_pair = 1;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.names, names) && ...
       isequal(partial.design, design) && mod(partial.row, n_var * n_jnr) == 0
        row = partial.row;
        meta(1:row, :) = partial.meta(1:row, :);
        mer(1:row, :) = partial.mer(1:row, :);
        ltf(1:row, :) = partial.ltf(1:row, :);
        analytic_loading(1:row, :) = partial.analytic_loading(1:row, :);
        analytic_selective(1:row, :) = partial.analytic_selective(1:row, :);
        nulled_mean(1:row, :) = partial.nulled_mean(1:row, :);
        nulled_toggle(1:row, :) = partial.nulled_toggle(1:row, :);
        first_pair = row / (n_var * n_jnr) + 1;
        fprintf('  resuming after %d finished pairs\n', first_pair - 1);
    end
end
fprintf('%s, port SNR %d: %d pairs x %d variants x %d JNR, %d approaches\n', ...
        base.name, snr_port, n_pairs, n_var, n_jnr, n_app);

clock_start = tic;
for p = first_pair:n_pairs
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    measured.profile = profile;
    clean_signal = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    clean_jammer = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, jammer_deg, phi_deg);
    signal_port_db = 10 * log10(mean(abs(clean_signal) .^ 2));
    jammer_port_db = 10 * log10(mean(abs(clean_jammer) .^ 2));
    snr_iso_db = snr_port - signal_port_db;

    for ji = 1:n_jnr
        jnr_iso_db = design.jnr_port_db(ji) - jammer_port_db;
        scenario0 = make_ofdm_scenario( ...
            make_scenario(profile, 'steady', signal_deg, phi_deg, jammer_deg - signal_deg, ...
                          snr_iso_db, jnr_iso_db, lambda), 'cw', tone_hz, ofdm);
        scored = settle:scenario0.n_steps;

        for v = 1:n_var
            scale = design.variants(v, 1);
            build = design.variants(v, 2);
            seed  = design.noise_seeds(design.variants(v, 3));
            truth = truths{build + 1};
            truth.profile = profile;
            scenario = scenario0;
            oracle = predict_cw_mer_db(wideband_oracles(scenario, scored(end), truth, ofdm), ...
                                       scenario, scored(end), truth, ofdm);
            scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
            run = run_ofdm_closed_loop(measured, scenario, ofdm, lambda, horizon, ...
                                       BUILT_IN_LOADING, EXTRAS, truth);
            if ~isequal(run.names(4:end), {EXTRAS.name})
                error('loading_ofdm_shard:Names', 'Approach order changed in run_ofdm_closed_loop.');
            end

            row = row + 1;
            for a = 1:n_app
                mer(row, a) = mer_over(run.weights(:, :, a), scored, scenario, truth, ofdm);
                error_power = run.error_power(scored, :, a);
                ltf(row, a) = -10 * log10(mean(error_power(:)));
            end
            nulled = run.extra_diagnostic(scored, selective_extras, 1);   % n_scored x n_tau
            nulled_mean(row, :)   = mean(nulled, 1);
            nulled_toggle(row, :) = mean(diff(nulled, 1, 1) ~= 0, 1);

            [analytic_loading(row, :), analytic_selective(row, :)] = analytic_losses( ...
                truth, measured, signal_deg, jammer_deg, phi_deg, ...
                snr_port - signal_port_db, design.jnr_port_db(ji) - jammer_port_db, loads, taus);

            meta(row, :) = [p, pairs(p, :), v, scale, build, seed, snr_port, ...
                            design.jnr_port_db(ji), snr_iso_db, jnr_iso_db, oracle];
            % Trap 1 of the rewrite brief: a run that completes is not a run that worked.
            if ~all(isfinite([oracle, mer(row, :), ltf(row, :), nulled_mean(row, :)])) || ...
               min([analytic_loading(row, :), analytic_selective(row, :)]) < -LOSS_TOLERANCE_DB
                error('loading_ofdm_shard:BadScore', ...
                    'Bad score: pair %d (%g -> %g deg), variant %d, JNR %d.', p, signal_deg, ...
                    jammer_deg, v, design.jnr_port_db(ji));
            end
        end
    end
    fprintf('  pair %d/%d done, %d/%d cases, %.0f s\n', p, n_pairs, row, n_cases, toc(clock_start));
    save_shard(out_path, row, meta, meta_columns, mer, ltf, names, analytic_loading, ...
               analytic_selective, nulled_mean, nulled_toggle, pairs, design, loading_columns, ...
               selective_columns, base.name, base.n_elements);
end
save_shard(out_path, row, meta, meta_columns, mer, ltf, names, analytic_loading, ...
           analytic_selective, nulled_mean, nulled_toggle, pairs, design, loading_columns, ...
           selective_columns, base.name, base.n_elements);
fprintf('wrote %s in %.0f s\n', out_path, toc(clock_start));
end


% ────────────────────────── HELPERS ───────────────────────────────

function [weights, diagnostic] = loaded_max_sinr(array, covariance, loading_factor)
% antijam_clear's max_sinr_weights at another loading, as an extra approach.
weights = max_sinr_weights(covariance, array, loading_factor);
diagnostic = [NaN, NaN];
end

function [weights, diagnostic] = selective_extra(array, covariance, threshold)
% The selective null as an extra approach; diagnostic(1) = directions nulled.
[weights, n_nulled] = selective_null_weights(covariance, array, threshold);
diagnostic = [n_nulled, NaN];
end

function [loss_loading, loss_selective] = analytic_losses(truth, clean, signal_deg, jammer_deg, ...
                                                         phi_deg, snr_iso_db, jnr_iso_db, loads, taus)
% E1 for this one case: exact narrowband covariance at the carrier on the
% truth's carrier patterns; weights from the clean array. Units: dB.
a_s = steering_vector(truth.element_patterns, truth.theta_deg, truth.phi_deg, signal_deg, phi_deg);
a_j = steering_vector(truth.element_patterns, truth.theta_deg, truth.phi_deg, jammer_deg, phi_deg);
S = 10 ^ (snr_iso_db / 10);
J = 10 ^ (jnr_iso_db / 10);
R_in = J * (a_j * a_j') + eye(numel(a_s));
R = R_in + S * (a_s * a_s');
oracle = S * real(a_s' * (R_in \ a_s));
sinr = @(w) S * abs(w' * a_s) ^ 2 / real(w' * R_in * w);
loss_loading = zeros(1, numel(loads));
for li = 1:numel(loads)
    loss_loading(li) = 10 * log10(oracle / sinr(max_sinr_weights(R, clean, loads(li))));
end
loss_selective = zeros(1, numel(taus));
for ti = 1:numel(taus)
    loss_selective(ti) = 10 * log10(oracle / sinr(selective_null_weights(R, clean, taus(ti))));
end
end

function mer_db = mer_over(weights, scored, scenario, array, ofdm)
% Closed-form MER of one approach's weights on one truth (as pattern_noise_shard).
error_power = zeros(numel(scored), numel(ofdm.data_bins));
for k = 1:numel(scored)
    [~, subcarrier_db] = predict_cw_mer_db(weights(:, scored(k)), scenario, scored(k), array, ofdm);
    error_power(k, :) = 10 .^ (-subcarrier_db / 10);
end
mer_db = -10 * log10(mean(error_power(:)));
end

function save_shard(out_path, row, meta, meta_columns, mer, ltf, names, analytic_loading, ...
                    analytic_selective, nulled_mean, nulled_toggle, pairs, design, loading_columns, ...
                    selective_columns, array_name, n_el) %#ok<INUSD>
% Partial results survive an interruption.
save(out_path, 'row', 'meta', 'meta_columns', 'mer', 'ltf', 'names', 'analytic_loading', ...
     'analytic_selective', 'nulled_mean', 'nulled_toggle', 'pairs', 'design', 'loading_columns', ...
     'selective_columns', 'array_name', 'n_el', '-v7');
end
