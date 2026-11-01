% ══════════════════════════════════════════════════════════════════
% RUN_SWEEP_AB_STUDY
% What the measured band changes in the Wi-Fi anti-jam results.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% Every array with a CST sweep (ARRAYS below: irregular_array_4 from
% data/Sparse_sweep, patchs_with_monopoles from data/patchs_with_monopoles_sweep),
% the CW tone of run_cw_vs_ofdm_study, scored by MER. Each
% approach is run twice, once on the linear-phase model and once on the CST
% sweep (add_sweep_patterns), then its weights are scored three ways:
%
%   linear / linear   algorithms and truth on the linear-phase model. This is
%                     how every earlier OFDM number was made.
%   linear / MEASURED the weights the linear-phase model produced, scored
%                     against the measured band. The model's real cost.
%   MEASURED / MEASURED  algorithms and truth on the measured band.
%
% Why the middle column exists: the simulator and the algorithms share one
% array struct, so a model error is invisible in linear/linear -- the null is
% built and judged on the same wrong steering vectors. Only scoring the weights
% on the other model exposes it. The oracle row is the best single weight set
% under each truth (wideband_oracles).
%
% Scoring is the closed-form MER of predict_cw_mer_db, per step, averaged as
% run_cw_vs_ofdm_study does.
%
% OUTPUT: results/sweep_ab_study.json and .mat.

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
results_dir = fullfile(this_folder, 'results');
if ~exist(results_dir, 'dir'), mkdir(results_dir); end
data_dir = fullfile(this_folder, '..', '..', 'data');

%% ────────────────────── SETTINGS (all stated, none defaulted) ────

% antijam_clear's tuning and the study's scenario, unchanged.
FORGETTING_LAMBDA        = 0.90;
LOADING_FACTOR           = 30;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
SETTLE_STEPS             = 3 * COVARIANCE_HORIZON_STEPS;

CARRIER_HZ         = 2.4e9;
MODULATION_ORDER   = 64;
N_DATA_SYMBOLS     = 20;
SIGNAL_THETA_DEG   = 30;
SIGNAL_PHI_DEG     = 0;
JAMMER_THETA_DEG   = [75, 90];
SIGNAL_TO_NOISE_DB = 20;
PORT_JSR_DB        = [20, 40];
TONE_SUBCARRIERS   = 10.5;
LEAK_POINTS        = 41;      % frequencies across the 20 MHz for the null-leak curves
% array folder, its sweep folder, component (each array in its own polarization)
ARRAYS = {'irregular_array_4',     'Sparse_sweep',                'Copol';
          'patchs_with_monopoles', 'patchs_with_monopoles_sweep', 'Cross'};

ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

EXTRAS = struct('name', {'frequency_aware_null', 'band_null'}, 'weights_fn', ...
    {@(arr, jammer_state, covariance, samples) frequency_aware_null(arr, jammer_state, covariance, samples, ofdm), ...
     @(arr, jammer_state, covariance, samples) band_null(arr, jammer_state, covariance, ofdm)});
NAMES = {'no_nulling', 'detect_and_null', 'max_sinr', 'frequency_aware_null', 'band_null'};

%% ────────────────────── EACH ARRAY, TWO BAND MODELS ──────────────

studies = {};
for i = 1:size(ARRAYS, 1)
    ARRAY_NAME = ARRAYS{i, 1};
    COMPONENT  = ARRAYS{i, 3};

    base = make_array(fullfile(data_dir, ARRAY_NAME), COMPONENT, SIGNAL_THETA_DEG, SIGNAL_PHI_DEG);
    cache = load(fullfile(results_dir, sprintf('phase_centres_%s.mat', base.name)), 'offsets_wavelengths');
    linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);
    [cube, frequencies_hz, theta_deg, phi_deg] = load_ffs_sweep(fullfile(data_dir, ARRAYS{i, 2}), COMPONENT);
    measured = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_deg);

    % How far a null built on the carrier vector leaks across the band, on the
    % measured band and as the linear-phase model predicts it; and the model's
    % own error. Each is 20 log10 sin(angle between two steering vectors).
    leak_offsets_hz = linspace(-ofdm.sample_rate_hz / 2, ofdm.sample_rate_hz / 2, LEAK_POINTS);
    leak = struct('offsets_mhz', leak_offsets_hz / 1e6, 'jammer_theta_deg', JAMMER_THETA_DEG, ...
                  'measured_db', [], 'model_db', [], 'model_error_db', []);
    for t = 1:numel(JAMMER_THETA_DEG)
        at_carrier = wideband_steering(measured, JAMMER_THETA_DEG(t), SIGNAL_PHI_DEG, 0);
        band_measured = wideband_steering(measured, JAMMER_THETA_DEG(t), SIGNAL_PHI_DEG, leak_offsets_hz);
        band_model    = wideband_steering(linear,   JAMMER_THETA_DEG(t), SIGNAL_PHI_DEG, leak_offsets_hz);
        for f = 1:LEAK_POINTS
            leak.measured_db(t, f)    = null_leak_db(at_carrier, band_measured(:, f));
            leak.model_db(t, f)       = null_leak_db(at_carrier, band_model(:, f));
            leak.model_error_db(t, f) = null_leak_db(band_model(:, f), band_measured(:, f));
        end
    end

    signal_port_db = port_gain_db(base, SIGNAL_THETA_DEG, SIGNAL_PHI_DEG);
    fprintf('%s: %d elements, tone %+.4f MHz, SNR %d dB. MER [dB], closed form, last packets\n\n', ...
            base.name, base.n_elements, tone_hz / 1e6, SIGNAL_TO_NOISE_DB);

    cases = {};
    for t = 1:numel(JAMMER_THETA_DEG)
        jammer_theta_deg = JAMMER_THETA_DEG(t);
        separation_deg   = jammer_theta_deg - SIGNAL_THETA_DEG;
        jammer_port_db   = port_gain_db(base, jammer_theta_deg, SIGNAL_PHI_DEG);

        for r = 1:numel(PORT_JSR_DB)
            jammer_to_noise_db = SIGNAL_TO_NOISE_DB + PORT_JSR_DB(r) + (signal_port_db - jammer_port_db);
            scenario = make_ofdm_scenario( ...
                make_scenario(base.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                              separation_deg, SIGNAL_TO_NOISE_DB, jammer_to_noise_db, ...
                              FORGETTING_LAMBDA), 'cw', tone_hz, ofdm);
            scored = SETTLE_STEPS:scenario.n_steps;

            run_linear   = run_ofdm_closed_loop(linear,   scenario, ofdm, FORGETTING_LAMBDA, ...
                                                COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS);
            run_measured = run_ofdm_closed_loop(measured, scenario, ofdm, FORGETTING_LAMBDA, ...
                                                COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS);

            row = struct('jammer_theta_deg', jammer_theta_deg, 'jsr_port_db', PORT_JSR_DB(r));
            fprintf('jammer %d deg, port JSR %+d dB\n  %-22s %14s %18s %18s\n', jammer_theta_deg, ...
                    PORT_JSR_DB(r), 'approach', 'linear/linear', 'linear/MEASURED', 'MEASURED/MEASURED');
            for a = 1:numel(NAMES)
                ll = mer_over(run_linear.weights(:, :, a),   scored, scenario, linear,   ofdm);
                lm = mer_over(run_linear.weights(:, :, a),   scored, scenario, measured, ofdm);
                mm = mer_over(run_measured.weights(:, :, a), scored, scenario, measured, ofdm);
                row.(NAMES{a}) = struct('linear_linear', ll, 'linear_measured', lm, 'measured_measured', mm);
                fprintf('  %-22s %14.1f %18.1f %18.1f\n', NAMES{a}, ll, lm, mm);
            end
            oracle_l = wideband_oracles(scenario, scored(end), linear,   ofdm);
            oracle_m = wideband_oracles(scenario, scored(end), measured, ofdm);
            ol = predict_cw_mer_db(oracle_l, scenario, scored(end), linear,   ofdm);
            om = predict_cw_mer_db(oracle_m, scenario, scored(end), measured, ofdm);
            row.oracle = struct('linear_linear', ol, 'measured_measured', om);
            fprintf('  %-22s %14.1f %18s %18.1f\n\n', 'oracle (one weight)', ol, '-', om);
            cases{end + 1} = row; %#ok<SAGROW>
        end
    end

    studies{end + 1} = struct('array', base.name, 'component', COMPONENT, ...
        'n_elements', base.n_elements, 'sweep_mhz', frequencies_hz.' / 1e6, ...
        'leak', leak, 'cases', {cases}); %#ok<SAGROW>
end

%% ────────────────────── SAVE ─────────────────────────────────────

study = struct('tone_mhz', tone_hz / 1e6, 'snr_db', SIGNAL_TO_NOISE_DB, ...
               'arrays', {studies});
save(fullfile(results_dir, 'sweep_ab_study.mat'), 'study');
handle = fopen(fullfile(results_dir, 'sweep_ab_study.json'), 'w');
fwrite(handle, jsonencode(study));
fclose(handle);
fprintf('wrote results/sweep_ab_study.json\n');


% ────────────────────────── HELPERS ───────────────────────────────

function mer_db = mer_over(weights, scored, scenario, array, ofdm)
% Closed-form MER of one approach's weights on one truth, error power averaged
% over the scored steps and the data subcarriers (as run_cw_vs_ofdm_study).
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

function leak_db = null_leak_db(null_vector, steering)
% Deepest null on null_vector that steering still sees, relative to one
% element: 20 log10 of the sine of the angle between the two vectors.
cosine_sq = abs(null_vector' * steering)^2 / (norm(null_vector)^2 * norm(steering)^2);
leak_db = 10 * log10(max(1 - cosine_sq, eps));
end
