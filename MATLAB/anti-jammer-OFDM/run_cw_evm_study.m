% ══════════════════════════════════════════════════════════════════
% RUN_CW_EVM_STUDY
% What a strong CW jammer does to a Wi-Fi constellation, with and without
% adaptive nulling: EVM / MER, read straight off the IQ plane.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% THE CUSTOMER'S QUESTION. How does jammer-avoiding beamforming affect an OFDM
% signal? Test a CW jammer 20 dB above the signal and measure EVM / MER: the
% RMS distance, in the IQ (in-phase / quadrature) plane, between each received
% constellation point and the point that was sent. No decoding and no BER --
% the constellation says it all.
%
% WHAT IS COMPARED, per array and geometry
%   no jammer       conventional beam (quiescent), jammer absent: the ceiling
%                   the link itself allows.
%   no nulling      conventional beam, jammer present: "without our solution".
%   detect & null   antijam_clear Approach 1.   } "with our solution",
%   max SINR        antijam_clear Approach 2.   } algorithms unmodified.
%
% THREE MER NUMBERS, each a check on the next:
%   predicted  closed form from the beam pattern + FFT leakage
%              (predict_cw_mer_db) -- no simulation at all;
%   ideal      simulated, equalised with the TRUE channel: must equal predicted;
%   measured   simulated, equalised with the LTF estimate, as a real Wi-Fi
%              receiver (and an 802.11 EVM test) does. The headline number.
%
% CHOICES (user, 2026-10-08)
%   SNR 20 dB per element (isotropic), JSR +20 dB -> JNR 40 dB.
%   Tone between subcarriers: +3.28125 MHz = subcarrier 10.5 (worst case: its
%   FFT leakage reaches every subcarrier).
%   Signal at theta 30 deg, phi 0; jammer 15 / 30 / 60 deg further out in
%   elevation (45, 60, 90 deg): close / medium / far.
%   JSR referenced BOTH ways:
%     'port'      : jammer scaled so the mean JSR AT THE ELEMENT PORTS is +20
%                   dB in every geometry -- equal stress on the receiver;
%     'isotropic' : incident power density +20 dB, as antijam_clear. The
%                   element pattern then attenuates a low jammer before any
%                   beamforming (about 20 dB at the horizon on these patches).
%   Arrays: spacing0.6, irregular_array_2, irregular_array_3.
%
% OUTPUT: results/cw_evm_study.json (read by the HTML report) and .mat.

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));      % the algorithms, unmodified
addpath(fullfile(this_folder, '..', 'matlab_utils'));
results_dir = fullfile(this_folder, 'results');
if ~exist(results_dir, 'dir'), mkdir(results_dir); end
data_dir = fullfile(this_folder, '..', '..', 'data');

warning('off', 'load_array:AssumedInputPower');   % .txt array; stated in load_array

%% ────────────────────── SETTINGS (all stated, none defaulted) ────

% antijam_clear's tuning, unchanged.
FORGETTING_LAMBDA        = 0.90;
LOADING_FACTOR           = 30;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
SETTLE_STEPS             = 3 * COVARIANCE_HORIZON_STEPS;

CARRIER_HZ       = 2.4e9;       % the CST export frequency
MODULATION_ORDER = 64;          % 802.11g top rate; EVM vs known symbols does not depend on it
N_DATA_SYMBOLS   = 20;

SIGNAL_THETA_DEG    = 30;
SIGNAL_PHI_DEG      = 0;
SEPARATIONS_DEG     = [15, 30, 60];
SEPARATION_NAMES    = {'close', 'medium', 'far'};
SIGNAL_TO_NOISE_DB  = 20;
JAMMER_TO_SIGNAL_DB = 20;
TONE_SUBCARRIERS    = 10.5;      % between subcarriers 10 and 11
JSR_REFERENCES      = {'port', 'isotropic'};

ARRAYS = {'spacing0.6',        'Cross';
          'irregular_array_2', 'Copol';
          'irregular_array_3', 'Copol'};

% IQ points kept per condition for the constellation plots (random subset of
% the settled packets; the MER uses all of them).
CONSTELLATION_POINTS = 800;
SAMPLE_SEED          = 7;

ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;
sampler = RandStream('mt19937ar', 'Seed', SAMPLE_SEED);

fprintf('CW EVM study: 802.11g 20 MHz, %d-QAM; SNR %d dB, JSR %+d dB; tone %+.5f MHz (subcarrier %.1f)\n\n', ...
    MODULATION_ORDER, SIGNAL_TO_NOISE_DB, JAMMER_TO_SIGNAL_DB, tone_hz / 1e6, TONE_SUBCARRIERS);

cases = {};

for i = 1:size(ARRAYS, 1)

    %% ── the array and its fitted geometry ──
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
    array  = add_wideband_geometry(base_array, offsets_wavelengths, CARRIER_HZ, ofdm);
    extent = max(offsets_wavelengths) - min(offsets_wavelengths);
    fprintf('ARRAY %s: %d elements, aperture %.1f x %.1f wavelengths, guard %.1f deg\n', ...
        array.name, array.n_elements, extent(1), extent(2), array.profile.guard_deg);

    signal_port_db = port_gain_db(array, SIGNAL_THETA_DEG, SIGNAL_PHI_DEG);

    for s = 1:numel(SEPARATIONS_DEG)
        jammer_theta_deg = SIGNAL_THETA_DEG + SEPARATIONS_DEG(s);
        jammer_port_db   = port_gain_db(array, jammer_theta_deg, SIGNAL_PHI_DEG);

        %% ── no jammer: the link's own ceiling ──
        clean = make_ofdm_scenario( ...
            make_scenario(array.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                          SEPARATIONS_DEG(s), SIGNAL_TO_NOISE_DB, ...
                          SIGNAL_TO_NOISE_DB + JAMMER_TO_SIGNAL_DB, FORGETTING_LAMBDA), ...
            'cw', tone_hz, ofdm);
        clean.jammer_on(:) = false;
        clean_results = run_ofdm_closed_loop(array, clean, ofdm, FORGETTING_LAMBDA, ...
                                             COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
        clean_numbers = condition_numbers(clean_results, clean, array, ofdm, ...
                                          SETTLE_STEPS, CONSTELLATION_POINTS, sampler);

        %% ── jammed, both JSR references ──
        for r = 1:numel(JSR_REFERENCES)
            jammer_to_noise_db = SIGNAL_TO_NOISE_DB + JAMMER_TO_SIGNAL_DB;
            if strcmp(JSR_REFERENCES{r}, 'port')
                jammer_to_noise_db = jammer_to_noise_db + (signal_port_db - jammer_port_db);
            end
            scenario = make_ofdm_scenario( ...
                make_scenario(array.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                              SEPARATIONS_DEG(s), SIGNAL_TO_NOISE_DB, jammer_to_noise_db, ...
                              FORGETTING_LAMBDA), ...
                'cw', tone_hz, ofdm);
            results = run_ofdm_closed_loop(array, scenario, ofdm, FORGETTING_LAMBDA, ...
                                           COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
            numbers = condition_numbers(results, scenario, array, ofdm, ...
                                        SETTLE_STEPS, CONSTELLATION_POINTS, sampler);

            one_case = struct( ...
                'array',              array.name, ...
                'n_elements',         array.n_elements, ...
                'aperture_wl',        round(extent(1:2) * 10) / 10, ...
                'geometry',           SEPARATION_NAMES{s}, ...
                'signal_theta_deg',   SIGNAL_THETA_DEG, ...
                'jammer_theta_deg',   jammer_theta_deg, ...
                'jsr_reference',      JSR_REFERENCES{r}, ...
                'jsr_isotropic_db',   round2(jammer_to_noise_db - SIGNAL_TO_NOISE_DB), ...
                'jsr_port_db',        round2(jammer_to_noise_db - SIGNAL_TO_NOISE_DB ...
                                             + jammer_port_db - signal_port_db), ...
                'detected_theta_deg', round2(median(results.music_theta_deg(SETTLE_STEPS:end), 'omitnan')), ...
                'no_jammer',          clean_numbers(1), ...
                'no_nulling',         numbers(1), ...
                'detect_and_null',    numbers(2), ...
                'max_sinr',           numbers(3));
            cases{end + 1} = one_case; %#ok<SAGROW>

            fprintf(['  %-6s jammer %2d deg, JSR %-9s (port %+5.1f dB): MER [dB] no jammer %5.1f | ' ...
                     'no nulling %5.1f | detect&null %5.1f | max SINR %5.1f   (pred/ideal max SINR %.1f/%.1f)\n'], ...
                SEPARATION_NAMES{s}, jammer_theta_deg, JSR_REFERENCES{r}, one_case.jsr_port_db, ...
                one_case.no_jammer.mer_db, one_case.no_nulling.mer_db, ...
                one_case.detect_and_null.mer_db, one_case.max_sinr.mer_db, ...
                one_case.max_sinr.mer_predicted_db, one_case.max_sinr.mer_ideal_db);
        end
    end
    fprintf('\n');
end

%% ────────────────────── SAVE ─────────────────────────────────────

study = struct( ...
    'created',              datestr(now, 'yyyy-mm-dd HH:MM'), ...
    'modulation_order',     MODULATION_ORDER, ...
    'n_data_symbols',       N_DATA_SYMBOLS, ...
    'settled_packets',      clean.n_steps - SETTLE_STEPS + 1, ...
    'snr_db',               SIGNAL_TO_NOISE_DB, ...
    'jsr_db',               JAMMER_TO_SIGNAL_DB, ...
    'tone_mhz',             tone_hz / 1e6, ...
    'tone_subcarrier',      TONE_SUBCARRIERS, ...
    'loading_factor',       LOADING_FACTOR, ...
    'data_subcarriers',     ofdm.data_bins(:).', ...
    'cases',                {cases});

save(fullfile(results_dir, 'cw_evm_study.mat'), 'study');
file_id = fopen(fullfile(results_dir, 'cw_evm_study.json'), 'w');
fprintf(file_id, '%s', jsonencode(study));      % [MATLAB] no PrettyPrint on R2020a
fclose(file_id);
fprintf('Done. %d cases -> %s\n', numel(cases), fullfile(results_dir, 'cw_evm_study.json'));


%% ────────────────────── HELPERS ──────────────────────────────────

function gain_db = port_gain_db(array, theta_deg, phi_deg)
% Mean realized gain of the elements toward one direction: what each port
% receives relative to an isotropic antenna. Units: dBi.
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                           theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end

function numbers = condition_numbers(results, scenario, array, ofdm, settle_steps, ...
                                     n_points, sampler)
% Per approach: the three MERs, EVM %, the jammer's level after the beam, the
% per-subcarrier MER curves and a sample of the LTF-equalised IQ points.
scored = settle_steps:scenario.n_steps;
tone_hz = scenario.jammer_spec_hz;
numbers = [];

for a = 1:numel(results.names)
    measured = results.error_power(scored, :, a);
    ideal    = results.error_power_ideal(scored, :, a);

    predicted_error = zeros(numel(scored), numel(ofdm.data_bins));
    output_jsr = zeros(numel(scored), 1);
    for i = 1:numel(scored)
        w = results.weights(:, scored(i), a);
        [~, subcarrier_db] = predict_cw_mer_db(w, scenario, scored(i), array, ofdm);
        predicted_error(i, :) = 10 .^ (-subcarrier_db / 10);

        % The jammer's power after the beam, relative to the signal's (at the
        % carrier): 20 dB in at the element level, this much out.
        signal_out = scenario.signal_power * abs(w' * wideband_steering(array, ...
            scenario.signal_theta_deg, scenario.signal_phi_deg, 0)) ^ 2;
        jammer_out = 0;
        if scenario.jammer_on(scored(i))
            jammer_out = scenario.jammer_power * abs(w' * wideband_steering(array, ...
                scenario.jammer_theta_deg(scored(i)), scenario.jammer_phi_deg(scored(i)), tone_hz)) ^ 2;
        end
        output_jsr(i) = 10 * log10(jammer_out / signal_out);
    end

    mer_db = -10 * log10(mean(measured(:)));

    % IQ sample: random settled packets, subcarriers and symbols.
    received = results.received_symbols(scored, :, :, a);
    pick = randperm(sampler, numel(received), min(n_points, numel(received)));
    iq = received(pick);

    entry = struct( ...
        'mer_db',              round2(mer_db), ...
        'evm_percent',         round2(100 * 10 ^ (-mer_db / 20)), ...
        'mer_ideal_db',        round2(-10 * log10(mean(ideal(:)))), ...
        'mer_predicted_db',    round2(-10 * log10(mean(predicted_error(:)))), ...
        'output_jsr_db',       round2(mean(output_jsr)), ...
        'subcarrier_mer_db',   round2(-10 * log10(mean(measured, 1))), ...
        'subcarrier_ideal_db', round2(-10 * log10(mean(ideal, 1))), ...
        'subcarrier_predicted_db', round2(-10 * log10(mean(predicted_error, 1))), ...
        'iq',                  round(100 * [real(iq(:)), imag(iq(:))].') / 100);
    numbers = [numbers, entry]; %#ok<AGROW>
end
end

function value = round2(value)
value = round(value * 100) / 100;
end
