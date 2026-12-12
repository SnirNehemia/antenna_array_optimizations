% ══════════════════════════════════════════════════════════════════
% RUN_OFDM_DEMO
% Do the antijam_clear approaches survive a 20 MHz Wi-Fi signal?
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% THE QUESTION. Both antijam_clear approaches form ONE complex weight per
% element. That makes a perfect null at one frequency. A Wi-Fi signal is 20 MHz
% wide (0.8% of 2.4 GHz), and across that band the jammer's steering vector
% rotates -- by an amount set by the aperture and the jammer's angle -- so the
% null can fill in at the band edges. The waveform itself (OFDM vs Gaussian) is
% NOT the issue: spatially, an OFDM signal is just a wideband Gaussian-like
% process. So the test is a BANDWIDTH test, read out with OFDM metrics.
%
% WHAT IS NOT CHANGED. The algorithms (detect_jammer, detect_and_null,
% max_sinr_weights) and their tuning are antijam_clear's, called unmodified.
% This folder only supplies a wideband simulator, a Wi-Fi receiver and
% per-subcarrier scoring.
%
% THE DECISION RULE. Compare the two ceilings in every table:
%   oracle_one_weight     -- the best the current structure can do,
%   oracle_per_subcarrier -- the best any spatial receiver can do.
% If they are close, the algorithm is fine and only the metrics change. If the
% per-subcarrier ceiling is far above, a frequency-domain (per-subband)
% beamformer is worth building -- and the gap is its exact value.
%
% EXPERIMENTS
%   E0  narrowband regression: zero bandwidth must give a flat band at the
%       antijam_clear centre number (+0.9 dB, the 64/52 occupancy).
%   E1  barrage jammer, JNR 20 / 40 / 60 dB, on the 2.4-wavelength spacing0.6
%       array and the 10.8-wavelength irregular_array_1.
%   E2  jammer type at JNR 40: barrage vs partial band vs CW.
%   E3  on/off jammer: how far the effective channel jumps between packets.
%
% Linear-phase approximation: each element's pattern is the 2.4 GHz CST export
% with its geometric delay scaled across the band (wideband_steering). Element
% positions are fitted from the patterns (estimate_phase_centres), cached in
% results/.

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));      % the algorithms, unmodified
addpath(fullfile(this_folder, '..', 'matlab_utils'));
results_dir = fullfile(this_folder, 'results');
if ~exist(results_dir, 'dir'), mkdir(results_dir); end
data_dir = fullfile(this_folder, '..', '..', 'data');

warning('off', 'load_array:AssumedInputPower');   % .txt arrays; stated in load_array

%% ────────────────────── SETTINGS (all stated, none defaulted) ────

% antijam_clear's two tuned numbers, unchanged (see antijam_clear/run_demo.m).
FORGETTING_LAMBDA        = 0.90;
LOADING_FACTOR           = 30;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
SETTLE_STEPS             = 3 * COVARIANCE_HORIZON_STEPS;

% The frequency the CST patterns were exported at (all arrays here: f=2400).
CARRIER_HZ = 2.4e9;

% Wi-Fi 802.11g, 20 MHz. 16-QAM: sensitive enough that a few dB of leakage
% shows in the BER at these SINRs. One packet = one adaptation step.
MODULATION_ORDER = 16;
N_DATA_SYMBOLS   = 20;

% Geometry as antijam_clear/run_demo: signal at (30, 0), jammer 25 deg further
% out in elevation (so at 55 deg, well off broadside -- a large delay spread).
SIGNAL_THETA_DEG = 30;
SIGNAL_PHI_DEG   = 0;
SEPARATION_DEG   = 25;
SIGNAL_TO_NOISE_DB = 0;

ARRAYS = {'spacing0.6', 'Cross'; 'irregular_array_1', 'Copol'};

ofdm = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
fprintf('OFDM: 802.11g 20 MHz, %d-QAM, %d data symbols/packet = %d samples per step\n', ...
    MODULATION_ORDER, N_DATA_SYMBOLS, ofdm.packet_length);

%% ────────────────────── LOAD ARRAYS AND THEIR GEOMETRY ───────────

arrays = cell(size(ARRAYS, 1), 1);
for i = 1:size(ARRAYS, 1)
    base_array = make_array(fullfile(data_dir, ARRAYS{i, 1}), ARRAYS{i, 2}, ...
                            SIGNAL_THETA_DEG, SIGNAL_PHI_DEG);
    cache = fullfile(results_dir, sprintf('phase_centres_%s.mat', base_array.name));
    if exist(cache, 'file')
        loaded = load(cache, 'offsets_wavelengths', 'coherence');
        offsets_wavelengths = loaded.offsets_wavelengths;
        coherence = loaded.coherence;
    else
        fprintf('fitting phase centres for %s (once, ~1 min)...\n', base_array.name);
        [offsets_wavelengths, coherence] = estimate_phase_centres( ...
            base_array.element_patterns, base_array.theta_deg, base_array.phi_deg);
        save(cache, 'offsets_wavelengths', 'coherence');
    end
    extent = max(offsets_wavelengths) - min(offsets_wavelengths);
    fprintf('ARRAY %s: %d elements, aperture %.1f x %.1f wavelengths, phase-centre fit coherence %.2f..%.2f\n', ...
        base_array.name, base_array.n_elements, extent(1), extent(2), min(coherence), max(coherence));
    arrays{i} = add_wideband_geometry(base_array, offsets_wavelengths, CARRIER_HZ, ofdm);
end

all_rows = [];

%% ────────────────────── E0: NARROWBAND REGRESSION ────────────────

narrow = add_wideband_geometry(arrays{1}, zeros(arrays{1}.n_elements, 3), CARRIER_HZ, ofdm);
scenario = make_ofdm_scenario( ...
    make_scenario(narrow.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                  SEPARATION_DEG, SIGNAL_TO_NOISE_DB, 20, FORGETTING_LAMBDA), ...
    'barrage', [], ofdm);
results = run_ofdm_closed_loop(narrow, scenario, ofdm, FORGETTING_LAMBDA, ...
                               COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
rows = summarize_ofdm(results, SETTLE_STEPS, ...
    sprintf('E0 %s, ZERO BANDWIDTH (regression), barrage JNR 20', narrow.name));
all_rows = [all_rows, rows];
fprintf('  check: band - centre should be +0.90 dB and tilt 0: max_sinr %+.2f dB, tilt %.3f dB\n', ...
    rows(3).band_db - rows(3).centre_db, rows(3).edge_loss_db);

%% ────────────────────── E1: JAMMER STRENGTH x APERTURE ───────────

for i = 1:numel(arrays)
    for jammer_db = [20, 40, 60]
        scenario = make_ofdm_scenario( ...
            make_scenario(arrays{i}.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                          SEPARATION_DEG, SIGNAL_TO_NOISE_DB, jammer_db, FORGETTING_LAMBDA), ...
            'barrage', [], ofdm);
        results = run_ofdm_closed_loop(arrays{i}, scenario, ofdm, FORGETTING_LAMBDA, ...
                                       COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
        label = sprintf('E1 %s, barrage JNR %d', arrays{i}.name, jammer_db);
        all_rows = [all_rows, summarize_ofdm(results, SETTLE_STEPS, label)]; %#ok<AGROW>
        plot_subcarrier_sinr(results, SETTLE_STEPS, ofdm, label, ...
            fullfile(results_dir, sprintf('E1_%s_jnr%d.png', arrays{i}.name, jammer_db)));
    end
end

%% ────────────────────── E2: JAMMER TYPE ──────────────────────────

jammer_types = {'partial', [2.5e6, 7.5e6]; 'cw', 3.1e6};
for i = 1:numel(arrays)
    for t = 1:size(jammer_types, 1)
        scenario = make_ofdm_scenario( ...
            make_scenario(arrays{i}.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                          SEPARATION_DEG, SIGNAL_TO_NOISE_DB, 40, FORGETTING_LAMBDA), ...
            jammer_types{t, 1}, jammer_types{t, 2}, ofdm);
        results = run_ofdm_closed_loop(arrays{i}, scenario, ofdm, FORGETTING_LAMBDA, ...
                                       COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
        label = sprintf('E2 %s, %s JNR 40', arrays{i}.name, jammer_types{t, 1});
        all_rows = [all_rows, summarize_ofdm(results, SETTLE_STEPS, label)]; %#ok<AGROW>
        plot_subcarrier_sinr(results, SETTLE_STEPS, ofdm, label, ...
            fullfile(results_dir, sprintf('E2_%s_%s.png', arrays{i}.name, jammer_types{t, 1})));
    end
end

%% ────────────────────── E3: ON/OFF -- THE STALE EQUALISER ────────

for i = 1:numel(arrays)
    scenario = make_ofdm_scenario( ...
        make_scenario(arrays{i}.profile, 'onoff', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                      SEPARATION_DEG, SIGNAL_TO_NOISE_DB, 40, FORGETTING_LAMBDA), ...
        'barrage', [], ofdm);
    results = run_ofdm_closed_loop(arrays{i}, scenario, ofdm, FORGETTING_LAMBDA, ...
                                   COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
    all_rows = [all_rows, summarize_ofdm(results, SETTLE_STEPS, ...
        sprintf('E3 %s, on/off barrage JNR 40', arrays{i}.name))]; %#ok<AGROW>
end

%% ────────────────────── SAVE ─────────────────────────────────────

csv_path = fullfile(results_dir, 'ofdm_summary.csv');
writetable(struct2table(all_rows(:)), csv_path);
fprintf('\nDone. Table: %s\n', csv_path);
