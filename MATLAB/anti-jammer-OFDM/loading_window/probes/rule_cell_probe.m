function result = rule_cell_probe(array_index, snr_port, jnr_port)
% ══════════════════════════════════════════════════════════════════
% RULE_CELL_PROBE
% Max SINR at the D5 rule's exact loading on one E2 cell, simulated, to
% check the value the preamble pilot interpolates in log L.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   result = RULE_CELL_PROBE(array_index, snr_port, jnr_port)
%
%   Replays loading_ofdm_shard for every pair x variant of one (array, port
%   SNR, port JNR) with the same seeds, truths and scenario, and runs max SINR
%   at L = 1, L_rule, 3 (the grid neighbours as a reproduction check against
%   the stored E2 shard, which must agree to 1e-9 dB).
%   L_rule = eps * N * SNR_port, eps^2 per array as analyze_preamble_pilot.
%
%   Launch: matlab -batch "cd probes; rule_cell_probe(1, 5, -5)"
%
%   Inputs:
%       array_index : row of design.arrays (1 = irregular_array_4).
%       snr_port    : port SNR (dB), an entry of design.snr_port_db.
%       jnr_port    : port JNR (dB), an entry of design.jnr_port_db.
%
%   Output:
%       result : struct with meta (pair, variant, build), oracle, mer
%                (n_cases x 3: L = 1, L_rule, 3), stored E2 mer at L = 1, 3,
%                the quiescent MER, rule_l and the median gaps per hardware.
%                Also saved to results/rule_cell_probe_<array>_snr<S>_jnr<J>.mat.

probe_folder = fileparts(mfilename('fullpath'));
this_folder  = fileparts(probe_folder);
ofdm_folder  = fileparts(this_folder);
addpath(this_folder);
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
data_dir = fullfile(ofdm_folder, '..', '..', 'data');

design = loading_ofdm_design();
EPS2_DB = [-23.5, -29.6];          % as analyze_preamble_pilot (D5, 1x)
N_EL    = [8, 6];
rule_l  = 10 ^ ((EPS2_DB(array_index) / 2 + 10 * log10(N_EL(array_index)) + snr_port) / 10);
probe_loads = [1, rule_l, 3];

CARRIER_HZ       = 2.4e9;
BUILT_IN_LOADING = 30;
lambda  = design.forgetting_lambda;
horizon = round(1 / (1 - lambda));
settle  = 3 * horizon;
phi_deg = design.phi_deg;
n_var   = size(design.variants, 1);
ji      = find(design.jnr_port_db == jnr_port, 1);
if isempty(ji) || ~any(design.snr_port_db == snr_port)
    error('rule_cell_probe:Cell', 'SNR %g / JNR %g is not on the E2 grid.', snr_port, jnr_port);
end

ofdm    = wifi_numerology(design.modulation_order, design.n_data_symbols);
tone_hz = design.tone_subcarriers * ofdm.subcarrier_spacing_hz;

EXTRAS = struct('name', {}, 'weights_fn', {});
for li = 1:numel(probe_loads)
    l = probe_loads(li);
    EXTRAS(end + 1) = struct('name', sprintf('probe_l%d', li), 'weights_fn', ...
        @(arr, jammer_state, covariance, samples) deal(max_sinr_weights(covariance, arr, l), [NaN, NaN])); %#ok<AGROW>
end

% ── the array and truths, as loading_ofdm_shard ──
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
n_pairs = size(pairs, 1);
cache = load(fullfile(ofdm_folder, 'results', sprintf('phase_centres_%s.mat', base.name)), ...
             'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);
[cube, frequencies_hz, theta_deg, phi_grid] = ...
    load_ffs_sweep(fullfile(data_dir, design.arrays{array_index, 2}), design.arrays{array_index, 3});
measured = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_grid);
clear cube linear
truths = cell(1, numel(design.hardware_seeds) + 1);
truths{1} = measured;
for b = 1:numel(design.hardware_seeds)
    truths{b + 1} = perturb_array_patterns(measured, design.combined, design.hardware_seeds(b));
end

stored = load(fullfile(this_folder, 'results', 'ofdm', sprintf('%s_snr%d.mat', base.name, snr_port)));
col_l1 = find(strcmp(stored.names, 'max_sinr_l1'));
col_l3 = find(strcmp(stored.names, 'max_sinr_l3'));

n_cases = n_pairs * n_var;
meta = zeros(n_cases, 3);   % pair, variant, build
oracle = zeros(n_cases, 1);
mer = zeros(n_cases, numel(probe_loads));
quiescent = zeros(n_cases, 1);
stored_l = zeros(n_cases, 2);
row = 0;
clock_start = tic;
for p = 1:n_pairs
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    measured.profile = profile;
    clean_signal = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    clean_jammer = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, jammer_deg, phi_deg);
    snr_iso_db = snr_port - 10 * log10(mean(abs(clean_signal) .^ 2));
    jnr_iso_db = jnr_port - 10 * log10(mean(abs(clean_jammer) .^ 2));
    scenario0 = make_ofdm_scenario( ...
        make_scenario(profile, 'steady', signal_deg, phi_deg, jammer_deg - signal_deg, ...
                      snr_iso_db, jnr_iso_db, lambda), 'cw', tone_hz, ofdm);
    scored = settle:scenario0.n_steps;
    for v = 1:n_var
        build = design.variants(v, 2);
        seed  = design.noise_seeds(design.variants(v, 3));
        truth = truths{build + 1};
        truth.profile = profile;
        scenario = scenario0;
        row = row + 1;
        oracle(row) = predict_cw_mer_db(wideband_oracles(scenario, scored(end), truth, ofdm), ...
                                        scenario, scored(end), truth, ofdm);
        scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
        run = run_ofdm_closed_loop(measured, scenario, ofdm, lambda, horizon, ...
                                   BUILT_IN_LOADING, EXTRAS, truth);
        quiescent(row) = mer_over(run.weights(:, :, 1), scored, scenario, truth, ofdm);
        for li = 1:numel(probe_loads)
            mer(row, li) = mer_over(run.weights(:, :, 3 + li), scored, scenario, truth, ofdm);
        end
        s = find(stored.meta(1:stored.row, 1) == p & stored.meta(1:stored.row, 5) == v & ...
                 stored.meta(1:stored.row, 10) == jnr_port);
        if numel(s) ~= 1
            error('rule_cell_probe:Pairing', 'No unique stored case for pair %d variant %d.', p, v);
        end
        stored_l(row, :) = stored.mer(s, [col_l1, col_l3]);
        meta(row, :) = [p, v, build];
        if abs(stored.meta(s, 13) - oracle(row)) > 1e-9
            error('rule_cell_probe:Oracle', 'Oracle differs from E2 on pair %d variant %d.', p, v);
        end
    end
    fprintf('  pair %d/%d, %.0f s\n', p, n_pairs, toc(clock_start));
end

repro_db = max(max(abs(mer(:, [1, 3]) - stored_l)));
fprintf('reproduction of E2 at L = 1, 3: max |diff| = %.2e dB\n', repro_db);
if repro_db > 1e-9
    error('rule_cell_probe:Reproduction', 'Probe does not reproduce E2 (%.2e dB).', repro_db);
end

% interpolated value, as analyze_preamble_pilot (log L between L = 1 and 3)
t = (log10(rule_l) - 0) / (log10(3) - 0);
interpolated = (1 - t) * mer(:, 1) + t * mer(:, 3);
hw_names = {'clean', 'combined'};
for h = 0:1
    in = (meta(:, 3) > 0) == h;
    g = oracle(in) - [quiescent(in), mer(in, :), interpolated(in)];
    fprintf('%-9s n=%d  median gap: none %.2f | L=1 %.2f | L_rule=%.3f simulated %.2f, interpolated %.2f | L=3 %.2f\n', ...
            hw_names{h + 1}, nnz(in), median(g(:, 1)), median(g(:, 2)), rule_l, ...
            median(g(:, 3)), median(g(:, 5)), median(g(:, 4)));
    result.median_gap.(hw_names{h + 1}) = struct('none', median(g(:, 1)), 'l1', median(g(:, 2)), ...
        'rule_simulated', median(g(:, 3)), 'rule_interpolated', median(g(:, 5)), 'l3', median(g(:, 4)));
end
result.array = base.name;
result.snr_port = snr_port;
result.jnr_port = jnr_port;
result.rule_l = rule_l;
result.meta = meta;
result.oracle = oracle;
result.mer = mer;
result.quiescent = quiescent;
result.interpolated = interpolated;
result.stored_l1_l3 = stored_l;
save(fullfile(this_folder, 'results', sprintf('rule_cell_probe_%s_snr%d_jnr%d.mat', ...
     base.name, snr_port, jnr_port)), 'result', '-v7');
end


function mer_db = mer_over(weights, scored, scenario, array, ofdm)
% Closed-form MER of one approach's weights on one truth (as loading_ofdm_shard).
error_power = zeros(numel(scored), numel(ofdm.data_bins));
for k = 1:numel(scored)
    [~, subcarrier_db] = predict_cw_mer_db(weights(:, scored(k)), scenario, scored(k), array, ofdm);
    error_power(k, :) = 10 .^ (-subcarrier_db / 10);
end
mer_db = -10 * log10(mean(error_power(:)));
end
