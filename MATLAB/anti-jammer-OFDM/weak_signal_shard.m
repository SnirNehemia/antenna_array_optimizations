function out_path = weak_signal_shard(array_index, snr_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% WEAK_SIGNAL_SHARD
% One slice of the weak-signal / weak-jammer study [C1], for headless runs.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   out_path = WEAK_SIGNAL_SHARD(array_index, snr_index)
%   out_path = WEAK_SIGNAL_SHARD(array_index, snr_index, pair_limit)
%
%   One array, one port SNR, every pair of weak_signal_design x every port JNR
%   x every seed. A CW tone at +3.28 MHz (as every published OFDM study), on
%   the MEASURED band only (add_sweep_patterns): algorithms and truth both on
%   the CST sweep, the MEASURED/MEASURED column of sweep_statistics_shard.
%   The linear-phase model is not run; it is not the question here.
%
%   PORT POWERS. make_scenario takes powers as an isotropic antenna would
%   receive them. The design quotes them at the element port, so each is
%   converted with the mean element gain toward its own direction:
%       SNR_iso = SNR_port - G_port(signal),   JNR_iso = JNR_port - G_port(jammer).
%
%   PER CASE it records, for no nulling, detect & null, max SINR and fix 1:
%     mer     closed-form MER (predict_cw_mer_db) averaged over the scored
%             packets, as every published number. The headline.
%     ltf     MER after the Wi-Fi receiver's own LTF equalisation.
%     ber     raw 64-QAM bit error rate (a footnote at low SNR).
%   plus the oracle's MER, the detector's hit rate and median angle error over
%   the scored packets, and fix 1's tone estimate.
%
%   pair_limit (optional) runs only the first pair_limit pairs: the smoke test.
%
%   Launch: matlab -batch "cd <this folder>; weak_signal_shard(1, 2)"
%
%   Inputs:
%       array_index : row of the design's arrays.
%       snr_index   : entry of the design's snr_port_db.
%       pair_limit  : OPTIONAL, positive integer.
%
%   Outputs:
%       out_path : results/weak_signal/<array>_snr<S>.mat, holding rows
%                  (n_cases x n_columns), columns (cellstr), pairs, guard_deg.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');   % stated in the report
data_dir = fullfile(this_folder, '..', '..', 'data');
out_dir  = fullfile(this_folder, 'results', 'weak_signal');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

% ────────────────── SETTINGS (as sweep_statistics_shard) ──────────

FORGETTING_LAMBDA        = 0.90;
LOADING_FACTOR           = 30;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
SETTLE_STEPS             = 3 * COVARIANCE_HORIZON_STEPS;
CARRIER_HZ         = 2.4e9;
MODULATION_ORDER   = 64;
N_DATA_SYMBOLS     = 20;
PHI_DEG            = 0;
TONE_SUBCARRIERS   = 10.5;

[~, seeds, arrays, snr_list, jnr_list] = weak_signal_design();
snr_port_db = snr_list(snr_index);
ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

EXTRAS = struct('name', {'frequency_aware_null'}, 'weights_fn', ...
    {@(arr, jammer_state, covariance, samples) frequency_aware_null(arr, jammer_state, covariance, samples, ofdm)});
NAMES = {'no_nulling', 'detect_and_null', 'max_sinr', 'frequency_aware_null'};

columns = [{'set', 'signal_deg', 'jammer_deg', 'seed', 'snr_port_db', 'jnr_port_db', ...
            'signal_port_db', 'jammer_port_db', 'snr_iso_db', 'jnr_iso_db', 'oracle'}, ...
           strcat(repmat(NAMES, 1, 3), repelem({'_mer', '_ltf', '_ber'}, numel(NAMES))), ...
           {'detect_fraction', 'detector_error_deg', 'fix1_tone_mhz'}];

% ────────────────── THE ARRAY, MEASURED BAND ──────────────────────

base = make_array(fullfile(data_dir, arrays{array_index, 1}), arrays{array_index, 3}, 0, PHI_DEG);
guard_deg = zeros(1, 61);
for signal_deg = 0:60
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    guard_deg(signal_deg + 1) = profile.guard_deg;
    if ~profile.is_target_illuminated
        guard_deg(signal_deg + 1) = Inf;
    end
end
pairs = weak_signal_design(guard_deg);
if nargin >= 3
    pairs = pairs(1:pair_limit, :);
end
cache = load(fullfile(this_folder, 'results', sprintf('phase_centres_%s.mat', base.name)), ...
             'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);
[cube, frequencies_hz, theta_deg, phi_deg] = ...
    load_ffs_sweep(fullfile(data_dir, arrays{array_index, 2}), arrays{array_index, 3});
measured = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_deg);
clear cube linear

n_cases = size(pairs, 1) * numel(jnr_list) * numel(seeds);
rows = zeros(n_cases, numel(columns));
out_path = fullfile(out_dir, sprintf('%s_snr%d.mat', base.name, snr_port_db));
if nargin >= 3
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
fprintf('%s, port SNR %+d dB: %d pairs x %d JNR x %d seeds\n', base.name, snr_port_db, ...
        size(pairs, 1), numel(jnr_list), numel(seeds));

row = 0;
clock_start = tic;
for p = 1:size(pairs, 1)
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    measured.profile = profile;
    signal_port_db = port_gain_db(base, signal_deg, PHI_DEG);
    jammer_port_db = port_gain_db(base, jammer_deg, PHI_DEG);
    snr_iso_db     = snr_port_db - signal_port_db;

    for jnr_port_db = jnr_list
        jnr_iso_db = jnr_port_db - jammer_port_db;
        scenario = make_ofdm_scenario( ...
            make_scenario(profile, 'steady', signal_deg, PHI_DEG, jammer_deg - signal_deg, ...
                          snr_iso_db, jnr_iso_db, FORGETTING_LAMBDA), 'cw', tone_hz, ofdm);
        scored = SETTLE_STEPS:scenario.n_steps;
        oracle = predict_cw_mer_db(wideband_oracles(scenario, scored(end), measured, ofdm), ...
                                   scenario, scored(end), measured, ofdm);

        for seed = seeds
            scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
            run = run_ofdm_closed_loop(measured, scenario, ofdm, FORGETTING_LAMBDA, ...
                                       COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS);
            mer = zeros(1, numel(NAMES));
            ltf = zeros(1, numel(NAMES));
            ber = zeros(1, numel(NAMES));
            for a = 1:numel(NAMES)
                mer(a) = mer_over(run.weights(:, :, a), scored, scenario, measured, ofdm);
                error_power = run.error_power(scored, :, a);
                ltf(a) = -10 * log10(mean(error_power(:)));
                ber(a) = sum(run.bit_errors(scored, a)) / (numel(scored) * run.bits_per_step);
            end
            detected = run.music_theta_deg(scored);
            detected = detected(isfinite(detected));
            detect_fraction = numel(detected) / numel(scored);
            detector_error  = NaN;
            if ~isempty(detected)
                detector_error = median(abs(detected - jammer_deg));
            end
            fix1_tone_mhz = run.extra_diagnostic(scenario.n_steps, 1, 1) / 1e6;

            values = [pairs(p, 1), signal_deg, jammer_deg, seed, snr_port_db, jnr_port_db, ...
                      signal_port_db, jammer_port_db, snr_iso_db, jnr_iso_db, oracle, ...
                      mer, ltf, ber, detect_fraction, detector_error, fix1_tone_mhz];
            % Trap 1 of the rewrite brief: a run that completes is not a run that worked.
            if ~all(isfinite([oracle, mer, ltf, ber]))
                error('weak_signal_shard:NonFinite', ...
                    'Non-finite score: pair %d -> %d deg, JNR %+d dB, seed %d.', ...
                    signal_deg, jammer_deg, jnr_port_db, seed);
            end
            row = row + 1;
            rows(row, :) = values;
        end
    end
    fprintf('  pair %2d (%2d -> %2d deg) done, %d/%d cases, %.0f s\n', p, signal_deg, jammer_deg, ...
            row, n_cases, toc(clock_start));
    save(out_path, 'rows', 'columns', 'row', 'pairs', 'guard_deg');   % partial results survive an interruption
end
rows = rows(1:row, :);
save(out_path, 'rows', 'columns', 'row', 'pairs', 'guard_deg');
fprintf('wrote %s\n', out_path);
end


% ────────────────────────── HELPERS ───────────────────────────────

function mer_db = mer_over(weights, scored, scenario, array, ofdm)
% Closed-form MER of one approach's weights (as sweep_statistics_shard).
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
