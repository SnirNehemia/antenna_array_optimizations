function out_path = loading_onset_shard(array_index, cell_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% LOADING_ONSET_SHARD
% E3's onset cost: C3's switch-on / switch-off runs (E3.2), repeated for the
% loadings and thresholds the rule analysis chose.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = LOADING_ONSET_SHARD(array_index, cell_index)
%   out_path = LOADING_ONSET_SHARD(array_index, cell_index, pair_limit)   % smoke
%
%   THE RUN is reaction_shard's 'onset' kind, unchanged: the jammer off for
%   60 packets (the cold-start phantom is held for the first 30), on for 60,
%   then off for a derived post segment; lambda 0.90; one update per packet;
%   both latencies (same: weights from packet t on t; next: from t-1).
%   Cells: reaction_time_design's s20_j20 and s20_j40 (cell_index 2 / 3).
%   Pairs: its 8 pairs.
%
%   HARDWARE (new against C3): clean (C3's 3 noise seeds), and the C2 combined
%   point (3 builds, build b with seed b), which is the calibration class the
%   rules were fitted for. Algorithms always see the clean array.
%
%   METHODS, all on one packet set:
%     quiescent, detect & null, max SINR L30   (the delivered loop),
%     L_rule  = eps N SNR,                      D5: eps per array, SNR = the cell's port SNR
%     L_top   = eps N (SNR + 10 dB),            the cell at the bottom of a 10 dB range
%                                               quoted at its top (D5, no offset)
%     tau_const, tau_rule = 10^(c_tau/10) N SNR (selective null, results/loading_rules.mat),
%     and the oracle of each packet.
%   The selective settings are read from analyze_loading_rules' output; a
%   missing file is an error. (Before 2026-12-02, L_rule / L_top used that
%   file's fitted c_nominal = -12.5 dB / c_top = -17.5 dB with the cell's SNR;
%   those results are kept in results/onset_c_fit/.)
%
%   SAVES per run (single precision series):
%     mer_same, mer_next : (n_steps x 8) the 7 methods, then the oracle.
%     n_nulled           : (n_steps x 2) directions the two selective nulls
%                          nulled (same latency).
%     jammer_on, detected, hold_predicted, post_steps.
%
%   Inputs:
%       array_index : row of reaction_time_design's arrays (1 irr4, 2 patchs).
%       cell_index  : 2 (s20_j20) or 3 (s20_j40).
%       pair_limit  : OPTIONAL positive integer: first pairs only (smoke).
%
%   Output:
%       out_path : loading_window/results/onset/<array>_<cell>.mat.

this_folder = fileparts(mfilename('fullpath'));
ofdm_folder = fileparts(this_folder);
addpath(this_folder);
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
out_dir = fullfile(this_folder, 'results', 'onset');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

FORGETTING_LAMBDA = 0.90;
LOADING_FACTOR    = 30;
HORIZON           = round(1 / (1 - FORGETTING_LAMBDA));
PRE_STEPS         = 3 * HORIZON;
CARRIER_HZ        = 2.4e9;
PHI_DEG           = 0;
TONE_SUBCARRIERS  = 10.5;
CELLS_ALLOWED     = [2, 3];

if ~ismember(cell_index, CELLS_ALLOWED)
    error('loading_onset_shard:Cell', 'cell_index must be 2 (s20_j20) or 3 (s20_j40); got %d.', cell_index);
end
rules_file = fullfile(this_folder, 'results', 'loading_rules.mat');
if ~exist(rules_file, 'file')
    error('loading_onset_shard:NoRules', 'Run analyze_loading_rules first: %s is missing.', rules_file);
end
rules = load(rules_file);
rules = rules.rules;
lw_design = loading_ofdm_design();

[~, design] = reaction_time_design();
cell_spec = design.cells(cell_index);
ofdm    = wifi_numerology(lw_design.modulation_order, lw_design.n_data_symbols);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

[measured, base, guard_deg] = load_measured_band_array(design.arrays(array_index, :), ofdm, ...
                                                       CARRIER_HZ, PHI_DEG);
n_el = measured.n_elements;
rule = @(c_db) 10 ^ ((c_db + 10 * log10(n_el) + cell_spec.snr_port_db) / 10);
% D5 (2026-11-27): c = eps per array, eps from the C2 calibration spec at 1x
% (measured eps^2: probes/leak_probe.m); the deployment does not know whether
% its units are clean, so both hardware classes use the 1x eps.
EPS2_1X_DB = struct('irregular_array_4', -23.5, 'patchs_with_monopoles', -29.6);
if ~isfield(EPS2_1X_DB, base.name)
    error('loading_onset_shard:NoEps', 'No eps^2 for array %s; measure it with probes/leak_probe.m.', base.name);
end
c_eps_db = EPS2_1X_DB.(base.name) / 2;
RANGE_DB = 10;                       % L_top: the cell is the BOTTOM of a 10 dB range quoted at its top
settings = struct('L_rule', rule(c_eps_db), 'L_top', rule(c_eps_db + RANGE_DB), ...
                  'tau_const', rules.const_tau, 'tau_rule', rule(rules.c_tau_db));
EXTRAS = struct('name', {'L_rule', 'L_top', 'tau_const', 'tau_rule'}, 'weights_fn', ...
    {@(arr, js, cov, smp) loaded_max_sinr(arr, cov, settings.L_rule), ...
     @(arr, js, cov, smp) loaded_max_sinr(arr, cov, settings.L_top), ...
     @(arr, js, cov, smp) selective_extra(arr, cov, settings.tau_const), ...
     @(arr, js, cov, smp) selective_extra(arr, cov, settings.tau_rule)});
METHODS = {'quiescent', 'detect_and_null', 'max_sinr_l30', 'L_rule', 'L_top', 'tau_const', ...
           'tau_rule', 'oracle'};
SELECTIVE_EXTRAS = [3, 4];
fprintf('%s, %s: L_rule %.1f, L_top %.1f, tau_const %g, tau_rule %.1f\n', base.name, ...
        cell_spec.name, settings.L_rule, settings.L_top, settings.tau_const, settings.tau_rule);

pairs = reaction_time_design(guard_deg);
smoke = nargin >= 3 && ~isempty(pair_limit);
if smoke
    pairs = pairs(1:pair_limit, :);
end

% Hardware variants: [build (0 = clean), noise seed].
variants = [zeros(numel(design.seeds), 1), design.seeds(:);
            (1:numel(lw_design.hardware_seeds)).', design.seeds(:)];
truths = cell(1, numel(lw_design.hardware_seeds) + 1);
truths{1} = measured;
for b = 1:numel(lw_design.hardware_seeds)
    truths{b + 1} = perturb_array_patterns(measured, lw_design.combined, lw_design.hardware_seeds(b));
end

out_path = fullfile(out_dir, sprintf('%s_%s.mat', base.name, cell_spec.name));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
runs = [];
done_pairs = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.variants, variants) && ...
       isequal(partial.settings, settings)
        runs = partial.runs;
        done_pairs = partial.done_pairs;
        fprintf('  resuming after %d finished pairs\n', done_pairs);
    end
end

clock_start = tic;
for p = done_pairs + 1:size(pairs, 1)
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    measured.profile = profile;
    snr_iso_db = cell_spec.snr_port_db - port_gain_db(base, signal_deg, PHI_DEG);
    jnr_iso_db = cell_spec.jnr_port_db - port_gain_db(base, jammer_deg, PHI_DEG);
    steady = make_ofdm_scenario( ...
        make_scenario(profile, 'steady', signal_deg, PHI_DEG, jammer_deg - signal_deg, ...
                      snr_iso_db, jnr_iso_db, FORGETTING_LAMBDA), 'cw', tone_hz, ofdm);
    quiescent = quiescent_weights(steering_vector(measured.element_patterns, measured.theta_deg, ...
                                                  measured.phi_deg, signal_deg, PHI_DEG));

    % Derived switch-off segment, as reaction_shard.
    jammer_eigenvalue = steady.jammer_power * ...
        sum(abs(wideband_steering(measured, jammer_deg, PHI_DEG, tone_hz)) .^ 2);
    edge = (1 + sqrt(n_el / ofdm.packet_length)) ^ 2;
    decay_db = -10 * log10(FORGETTING_LAMBDA);
    hold_steps = ceil(max(0, 10 * log10(jammer_eigenvalue / edge)) / decay_db) + 3 * HORIZON;
    post_steps = max(3 * HORIZON, hold_steps + 2 * HORIZON);
    spec = struct('kind', 'onset', 'pre_steps', 2 * PRE_STEPS, ...
                  'on_steps', design.onset_on_steps, 'post_steps', post_steps);

    for v = 1:size(variants, 1)
        truth = truths{variants(v, 1) + 1};
        truth.profile = profile;
        oracle_on = wideband_oracles(steady, 1, truth, ofdm);
        silent = steady;
        silent.jammer_on(:) = false;
        oracle_off = wideband_oracles(silent, 1, truth, ofdm);

        scenario = make_pulsed_scenario(steady, spec, ofdm, FORGETTING_LAMBDA);
        scenario.random_stream = RandStream('mt19937ar', 'Seed', variants(v, 2));
        loop = run_ofdm_closed_loop(measured, scenario, ofdm, FORGETTING_LAMBDA, HORIZON, ...
                                    LOADING_FACTOR, EXTRAS, truth);

        n_steps = scenario.n_steps;
        n_app = numel(METHODS) - 1;
        mer_same = zeros(n_steps, numel(METHODS));
        mer_next = zeros(n_steps, numel(METHODS));
        for t = 1:n_steps
            for a = 1:n_app
                mer_same(t, a) = predict_gated_cw_mer_db(loop.weights(:, t, a), scenario, t, truth, ofdm);
                if t == 1
                    previous = quiescent;
                else
                    previous = loop.weights(:, t - 1, a);
                end
                mer_next(t, a) = predict_gated_cw_mer_db(previous, scenario, t, truth, ofdm);
            end
            if scenario.jammer_on(t)
                oracle = oracle_on;
            else
                oracle = oracle_off;
            end
            mer_same(t, end) = predict_gated_cw_mer_db(oracle, scenario, t, truth, ofdm);
            mer_next(t, end) = mer_same(t, end);
        end
        n_nulled = loop.extra_diagnostic(:, SELECTIVE_EXTRAS, 1);
        if ~all(isfinite(mer_same(:))) || ~all(isfinite(mer_next(:))) || ~all(isfinite(n_nulled(:)))
            error('loading_onset_shard:NonFinite', 'Non-finite result: pair %d, variant %d.', p, v);
        end
        entry = struct('pair', p, 'set', pairs(p, 1), 'signal_deg', signal_deg, ...
            'jammer_deg', jammer_deg, 'build', variants(v, 1), 'seed', variants(v, 2), ...
            'post_steps', post_steps, 'hold_predicted', hold_steps, ...
            'mer_same', single(mer_same), 'mer_next', single(mer_next), ...
            'n_nulled', int8(n_nulled), 'detected', isfinite(loop.music_theta_deg), ...
            'jammer_on', scenario.jammer_on);
        if isempty(runs)
            runs = entry;
        else
            runs(end + 1) = entry; %#ok<AGROW>
        end
    end
    done_pairs = p;
    fprintf('  pair %d (%d -> %d deg) done, %.0f s\n', p, signal_deg, jammer_deg, toc(clock_start));
    save(out_path, 'runs', 'pairs', 'variants', 'settings', 'done_pairs', 'METHODS', 'guard_deg', ...
         'cell_spec', '-v7');
end
save(out_path, 'runs', 'pairs', 'variants', 'settings', 'done_pairs', 'METHODS', 'guard_deg', ...
     'cell_spec', '-v7');
fprintf('wrote %s\n', out_path);
end


% ────────────────────────── HELPERS ───────────────────────────────

function [weights, diagnostic] = loaded_max_sinr(array, covariance, loading_factor)
weights = max_sinr_weights(covariance, array, loading_factor);
diagnostic = [NaN, NaN];
end

function [weights, diagnostic] = selective_extra(array, covariance, threshold)
[weights, n_nulled] = selective_null_weights(covariance, array, threshold);
diagnostic = [n_nulled, NaN];
end

function gain_db = port_gain_db(array, theta_deg, phi_deg)
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
