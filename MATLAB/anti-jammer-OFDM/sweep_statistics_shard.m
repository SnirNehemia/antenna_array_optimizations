function out_path = sweep_statistics_shard(array_index, jsr_index, shard_index, n_shards)
% ══════════════════════════════════════════════════════════════════
% SWEEP_STATISTICS_SHARD
% One slice of the measured-band statistics study, for parallel headless runs.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   out_path = SWEEP_STATISTICS_SHARD(array_index, jsr_index, shard_index, n_shards)
%
%   Runs run_sweep_ab_study's comparison for one array and one port JSR, over
%   the angle pairs p of this array's sweep_statistics_design with mod(p-1, n_shards) =
%   shard_index-1, at every seed. Each case is scored exactly as
%   run_sweep_ab_study does (closed-form MER, last packets, three columns:
%   linear/linear, linear/MEASURED, MEASURED/MEASURED).
%
%   One change from run_sweep_ab_study: the linear and the measured run of a
%   case each get a FRESH stream with the case's seed, so the two band models
%   see the same noise, bits and tone phase (a paired comparison). In
%   run_sweep_ab_study the measured run continued the linear run's stream.
%
%   The oracle does not depend on the seed and is computed once per pair.
%
%   Launch: matlab -batch "cd <this folder>; sweep_statistics_shard(1, 2, 3, 8)"
%
%   Inputs:
%       array_index : row of the design's arrays.
%       jsr_index   : entry of the design's jsr_db.
%       shard_index : 1..n_shards.
%       n_shards    : how many shards share the pairs of this array and JSR.
%
%   Outputs:
%       out_path : results/sweep_statistics/<array>_jsr<J>_shard<k>of<n>.mat, holding
%                  rows (n_cases x n_columns), columns (cellstr), and the
%                  array's design and guard_deg (sweep_statistics_design).

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');   % stated in the report
data_dir = fullfile(this_folder, '..', '..', 'data');
out_dir  = fullfile(this_folder, 'results', 'sweep_statistics');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

% ────────────────── SETTINGS (as run_sweep_ab_study) ──────────────

FORGETTING_LAMBDA        = 0.90;
LOADING_FACTOR           = 30;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
SETTLE_STEPS             = 3 * COVARIANCE_HORIZON_STEPS;
CARRIER_HZ         = 2.4e9;
MODULATION_ORDER   = 64;
N_DATA_SYMBOLS     = 20;
PHI_DEG            = 0;
SIGNAL_TO_NOISE_DB = 20;
TONE_SUBCARRIERS   = 10.5;

[~, seeds, arrays, jsr_list] = sweep_statistics_design();
jsr_db = jsr_list(jsr_index);
ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

EXTRAS = struct('name', {'frequency_aware_null', 'band_null'}, 'weights_fn', ...
    {@(arr, jammer_state, covariance, samples) frequency_aware_null(arr, jammer_state, covariance, samples, ofdm), ...
     @(arr, jammer_state, covariance, samples) band_null(arr, jammer_state, covariance, ofdm)});
NAMES = {'no_nulling', 'detect_and_null', 'max_sinr', 'frequency_aware_null', 'band_null'};

columns = [{'set', 'signal_deg', 'jammer_deg', 'seed', 'jsr_db', 'signal_port_db', ...
            'jammer_port_db', 'jnr_db', 'oracle_ll', 'oracle_mm'}, ...
           strcat(repelem(NAMES, 3), repmat({'_ll', '_lm', '_mm'}, 1, numel(NAMES))), ...
           {'detector_deg_m', 'fix1_tone_mhz_m', 'fix1_deg_m', 'band_rank_m', 'band_deg_m', ...
            'detector_deg_l', 'band_rank_l'}];

% ────────────────── THE ARRAY, BOTH BAND MODELS ───────────────────

base = make_array(fullfile(data_dir, arrays{array_index, 1}), arrays{array_index, 3}, 0, PHI_DEG);

% This array's guard at every signal angle the design can use; it decides
% which pairs are in scope (make_scenario refuses the rest).
guard_deg = zeros(1, 61);
for signal_deg = 0:60
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    guard_deg(signal_deg + 1) = profile.guard_deg;
    if ~profile.is_target_illuminated
        guard_deg(signal_deg + 1) = Inf;
    end
end
design = sweep_statistics_design(guard_deg);
cache = load(fullfile(this_folder, 'results', sprintf('phase_centres_%s.mat', base.name)), ...
             'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);
[cube, frequencies_hz, theta_deg, phi_deg] = ...
    load_ffs_sweep(fullfile(data_dir, arrays{array_index, 2}), arrays{array_index, 3});
measured = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_deg);
clear cube

pairs = find(mod((1:size(design, 1)) - 1, n_shards) == shard_index - 1);
rows = zeros(numel(pairs) * numel(seeds), numel(columns));
out_path = fullfile(out_dir, sprintf('%s_jsr%d_shard%dof%d.mat', base.name, jsr_db, shard_index, n_shards));
fprintf('%s, JSR %+d dB, shard %d/%d: %d pairs x %d seeds\n', base.name, jsr_db, ...
        shard_index, n_shards, numel(pairs), numel(seeds));

row = 0;
clock_start = tic;
for p = pairs
    signal_deg = design(p, 2);
    jammer_deg = design(p, 3);
    % Only the profile depends on the signal direction (make_array).
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    linear.profile   = profile;
    measured.profile = profile;

    signal_port_db = port_gain_db(base, signal_deg, PHI_DEG);
    jammer_port_db = port_gain_db(base, jammer_deg, PHI_DEG);
    jammer_to_noise_db = SIGNAL_TO_NOISE_DB + jsr_db + (signal_port_db - jammer_port_db);

    scenario = make_ofdm_scenario( ...
        make_scenario(profile, 'steady', signal_deg, PHI_DEG, jammer_deg - signal_deg, ...
                      SIGNAL_TO_NOISE_DB, jammer_to_noise_db, FORGETTING_LAMBDA), 'cw', tone_hz, ofdm);
    scored = SETTLE_STEPS:scenario.n_steps;
    oracle_ll = predict_cw_mer_db(wideband_oracles(scenario, scored(end), linear, ofdm), ...
                                  scenario, scored(end), linear, ofdm);
    oracle_mm = predict_cw_mer_db(wideband_oracles(scenario, scored(end), measured, ofdm), ...
                                  scenario, scored(end), measured, ofdm);

    for seed = seeds
        scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
        run_linear = run_ofdm_closed_loop(linear, scenario, ofdm, FORGETTING_LAMBDA, ...
                                          COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS);
        scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
        run_measured = run_ofdm_closed_loop(measured, scenario, ofdm, FORGETTING_LAMBDA, ...
                                            COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS);

        mer = zeros(1, 3 * numel(NAMES));
        for a = 1:numel(NAMES)
            mer(3 * a - 2) = mer_over(run_linear.weights(:, :, a),   scored, scenario, linear,   ofdm);
            mer(3 * a - 1) = mer_over(run_linear.weights(:, :, a),   scored, scenario, measured, ofdm);
            mer(3 * a)     = mer_over(run_measured.weights(:, :, a), scored, scenario, measured, ofdm);
        end
        last = scenario.n_steps;
        diagnostics = [run_measured.music_theta_deg(last), ...
                       run_measured.extra_diagnostic(last, 1, 1) / 1e6, run_measured.extra_diagnostic(last, 1, 2), ...
                       run_measured.extra_diagnostic(last, 2, 1), run_measured.extra_diagnostic(last, 2, 2), ...
                       run_linear.music_theta_deg(last), run_linear.extra_diagnostic(last, 2, 1)];

        row = row + 1;
        rows(row, :) = [design(p, 1), signal_deg, jammer_deg, seed, jsr_db, signal_port_db, ...
                        jammer_port_db, jammer_to_noise_db, oracle_ll, oracle_mm, mer, diagnostics];
    end
    fprintf('  pair %3d (%2d -> %2d deg) done, %d/%d cases, %.0f s\n', p, signal_deg, jammer_deg, ...
            row, size(rows, 1), toc(clock_start));
    save(out_path, 'rows', 'columns', 'row', 'design', 'guard_deg');   % partial results survive an interruption
end
rows = rows(1:row, :);
save(out_path, 'rows', 'columns', 'row', 'design', 'guard_deg');
fprintf('wrote %s\n', out_path);
end


% ────────────────────────── HELPERS ───────────────────────────────

function mer_db = mer_over(weights, scored, scenario, array, ofdm)
% Closed-form MER of one approach's weights on one truth (run_sweep_ab_study).
error_power = zeros(numel(scored), numel(ofdm.data_bins));
for k = 1:numel(scored)
    [~, subcarrier_db] = predict_cw_mer_db(weights(:, scored(k)), scenario, scored(k), array, ofdm);
    error_power(k, :) = 10 .^ (-subcarrier_db / 10);
end
mer_db = -10 * log10(mean(error_power(:)));
end

function gain_db = port_gain_db(array, theta_deg, phi_deg)
% Mean realized gain of the elements toward one direction. Units: dBi.
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
