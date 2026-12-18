function out_path = w12_steady_shard(array_index, snr_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% W12_STEADY_SHARD
% [M8-PRE] W1 + W2 contestants on the loading study's E2 cases, replayed
% packet for packet (as agnostic_pilot/agnostic_steady_shard).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = W12_STEADY_SHARD(array_index, snr_index)
%   out_path = W12_STEADY_SHARD(array_index, snr_index, pair_limit)   % smoke
%
%   Every pair x variant x port JNR of loading_ofdm_design at one port SNR,
%   built exactly as agnostic_steady_shard builds them (same packets, same
%   16 us gap stream: gap_source, seed + 7919). Contestants: w12_design's
%   (gap_edge, gap_guard, gap_edge_fb, gap_guard_fb, max_sinr_rule), with the
%   rule's L = eps N SNR at this port SNR. The built-in columns are checked
%   equal, case by case, to E2's stored file (pairing).
%
%   PER CASE: mer (closed-form MER, mean error over the scored packets),
%   ltf (after the LTF receiver), meta (E2's columns), and per logged
%   contestant the share of scored packets that fell back, that were
%   suspicious, and the lowest contrast over the scored packets.
%
%   Inputs:
%       array_index : 1 irregular_array_4, 2 patchs_with_monopoles.
%       snr_index   : entry of loading_ofdm_design().snr_port_db ({0, 5, 10, 20}).
%       pair_limit  : OPTIONAL positive integer (smoke).
%
%   Output:
%       out_path : m8_prework/results/w12_steady/<array>_snr<SNR>.mat.

this_folder    = fileparts(mfilename('fullpath'));
ofdm_folder    = fileparts(this_folder);
pilot_folder   = fullfile(ofdm_folder, 'agnostic_pilot');
loading_folder = fullfile(ofdm_folder, 'loading_window');
addpath(this_folder);
addpath(pilot_folder);
addpath(ofdm_folder);
addpath(loading_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
data_dir = fullfile(ofdm_folder, '..', '..', 'data');
out_dir  = fullfile(this_folder, 'results', 'w12_steady');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

design = loading_ofdm_design();
d = w12_design();
smoke = nargin >= 3 && ~isempty(pair_limit);

CARRIER_HZ       = 2.4e9;
BUILT_IN_LOADING = 30;
PAIRING_TOL_DB   = 1e-9;
GAP_SAMPLES      = 320;

lambda   = design.forgetting_lambda;
horizon  = round(1 / (1 - lambda));
settle   = 3 * horizon;
phi_deg  = design.phi_deg;
snr_port = design.snr_port_db(snr_index);
n_jnr    = numel(design.jnr_port_db);
n_var    = size(design.variants, 1);
ofdm     = wifi_numerology(design.modulation_order, design.n_data_symbols);
tone_hz  = design.tone_subcarriers * ofdm.subcarrier_spacing_hz;

names = [{'quiescent', 'detect_and_null', 'max_sinr_l30'}, d.methods];
n_app = numel(names);
logged = find(~strcmp(d.methods, 'max_sinr_rule'));
n_log = numel(logged);

% ── the array, measured band (as agnostic_steady_shard) ──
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
eps_1x = sqrt(10 ^ (d.eps2_1x_db.(base.name) / 10));
loading_rule = eps_1x * measured.n_elements * 10 ^ (snr_port / 10);

truths = cell(1, numel(design.hardware_seeds) + 1);
truths{1} = measured;
for b = 1:numel(design.hardware_seeds)
    truths{b + 1} = perturb_array_patterns(measured, design.combined, design.hardware_seeds(b));
end

e2_path = fullfile(loading_folder, 'results', 'ofdm', sprintf('%s_snr%d.mat', base.name, snr_port));
if ~exist(e2_path, 'file')
    error('w12_steady_shard:NoE2', 'E2 result %s is missing; it is the pairing check.', e2_path);
end
e2 = load(e2_path, 'meta', 'mer', 'names', 'pairs');
if ~isequal(e2.names(1:3), names(1:3)) || ~isequal(e2.pairs(1:n_pairs, :), pairs)
    error('w12_steady_shard:E2Design', 'E2''s file does not have this design''s pairs / approaches.');
end

meta_columns = {'pair', 'set', 'signal_deg', 'jammer_deg', 'variant', 'scale', 'build', ...
                'noise_seed', 'snr_port_db', 'jnr_port_db', 'snr_iso_db', 'jnr_iso_db', 'oracle'};
n_cases = n_pairs * n_var * n_jnr;
meta = zeros(n_cases, numel(meta_columns));
mer  = zeros(n_cases, n_app);
ltf  = zeros(n_cases, n_app);
fallback_rate   = zeros(n_cases, n_log);
suspicious_rate = zeros(n_cases, n_log);
contrast_min    = nan(n_cases, n_log);
log_names = d.methods(logged);

out_path = fullfile(out_dir, sprintf('%s_snr%d.mat', base.name, snr_port));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
row = 0;
first_pair = 1;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.names, names) && isequal(partial.d, d) && ...
       mod(partial.row, n_var * n_jnr) == 0
        row = partial.row;
        meta(1:row, :) = partial.meta(1:row, :);
        mer(1:row, :)  = partial.mer(1:row, :);
        ltf(1:row, :)  = partial.ltf(1:row, :);
        fallback_rate(1:row, :)   = partial.fallback_rate(1:row, :);
        suspicious_rate(1:row, :) = partial.suspicious_rate(1:row, :);
        contrast_min(1:row, :)    = partial.contrast_min(1:row, :);
        first_pair = row / (n_var * n_jnr) + 1;
        fprintf('  resuming after %d finished pairs\n', first_pair - 1);
    end
end

fprintf('%s, port SNR %d: %d pairs x %d variants x %d JNR, L_rule %.1f\n', ...
        base.name, snr_port, n_pairs, n_var, n_jnr, loading_rule);
clock_start = tic;
for p = first_pair:n_pairs
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    measured.profile = profile;
    clean_signal = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    clean_jammer = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, jammer_deg, phi_deg);
    snr_iso_db = snr_port - 10 * log10(mean(abs(clean_signal) .^ 2));
    for ji = 1:n_jnr
        jnr_iso_db = design.jnr_port_db(ji) - 10 * log10(mean(abs(clean_jammer) .^ 2));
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
            factory = @() gap_source(scenario, truth, ofdm, GAP_SAMPLES, seed + d.gap_seed_offset);
            [extras, log_fns] = w12_extras(d, factory, loading_rule);
            run = run_ofdm_closed_loop(measured, scenario, ofdm, lambda, horizon, ...
                                       BUILT_IN_LOADING, extras, truth);
            row = row + 1;
            for a = 1:n_app
                mer(row, a) = mer_over(run.weights(:, :, a), scored, scenario, truth, ofdm);
                error_power = run.error_power(scored, :, a);
                ltf(row, a) = -10 * log10(mean(error_power(:)));
            end
            for k = 1:n_log
                entries = log_fns{logged(k)}();
                fallback_rate(row, k)   = mean(entries(scored, 2));
                suspicious_rate(row, k) = mean(entries(scored, 3));
                contrast_min(row, k)    = min(entries(scored, 1));
            end
            meta(row, :) = [p, pairs(p, :), v, scale, build, seed, snr_port, ...
                            design.jnr_port_db(ji), snr_iso_db, jnr_iso_db, oracle];
            if ~all(isfinite([oracle, mer(row, :), ltf(row, :)])) || ~all(isfinite(run.weights(:)))
                error('w12_steady_shard:NonFinite', 'Non-finite score or weights: pair %d, variant %d, JNR %d.', ...
                      p, v, design.jnr_port_db(ji));
            end
            if max(abs([meta(row, :) - e2.meta(row, :), mer(row, 1:3) - e2.mer(row, 1:3)])) > PAIRING_TOL_DB
                error('w12_steady_shard:NotPaired', ...
                      'Case %d differs from E2''s (pair %d, variant %d, JNR %d): not the same packets.', ...
                      row, p, v, design.jnr_port_db(ji));
            end
        end
    end
    fprintf('  pair %d/%d done, %d/%d cases, %.0f s\n', p, n_pairs, row, n_cases, toc(clock_start));
    save(out_path, 'row', 'meta', 'meta_columns', 'mer', 'ltf', 'names', 'fallback_rate', ...
         'suspicious_rate', 'contrast_min', 'log_names', 'pairs', 'design', 'd', 'loading_rule', '-v7');
end
save(out_path, 'row', 'meta', 'meta_columns', 'mer', 'ltf', 'names', 'fallback_rate', ...
     'suspicious_rate', 'contrast_min', 'log_names', 'pairs', 'design', 'd', 'loading_rule', '-v7');
fprintf('wrote %s in %.0f s\n', out_path, toc(clock_start));
end

% ────────────────────────── HELPERS ───────────────────────────────

function mer_db = mer_over(weights, scored, scenario, array, ofdm)
% Closed-form MER of one approach's weights on one truth (as agnostic_steady_shard).
error_power = zeros(numel(scored), numel(ofdm.data_bins));
for k = 1:numel(scored)
    [~, subcarrier_db] = predict_cw_mer_db(weights(:, scored(k)), scenario, scored(k), array, ofdm);
    error_power(k, :) = 10 .^ (-subcarrier_db / 10);
end
mer_db = -10 * log10(mean(error_power(:)));
end
