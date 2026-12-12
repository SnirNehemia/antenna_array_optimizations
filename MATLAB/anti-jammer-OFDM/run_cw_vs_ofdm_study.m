% ══════════════════════════════════════════════════════════════════
% RUN_CW_VS_OFDM_STUDY
% The two antijam_clear approaches and the oracle, scored by one metric
% (MER), on a narrowband signal and on a 20 MHz Wi-Fi signal, with the same
% CW jammer.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% THE QUESTION. Both approaches were developed and tuned on a narrowband
% model: one frequency for the signal and the jammer. Does their ranking, and
% their margin to the oracle, survive when the signal is a 20 MHz Wi-Fi
% packet? Everything except the signal's bandwidth is held fixed.
%
% THE TWO EVALUATIONS
%   narrowband ("CW evaluation")  : antijam_clear's own model. Signal and CW
%       jammer at the same single frequency (a tone off the signal's
%       frequency would simply be filtered out by a narrowband receiver).
%       For a single-carrier signal with ideal equalisation MER = output SINR,
%       so MER is read off the pattern-level SINR.
%   OFDM  : 802.11g 20 MHz packet; the same CW jammer (direction, power) at
%       +3.28125 MHz, between subcarriers 10 and 11. (Exactly on the carrier
%       it would land on Wi-Fi's empty DC subcarrier and do nothing.) MER from
%       the simulated constellation, ideal-channel equalisation -- the
%       headline metric of the earlier CW report -- with the Wi-Fi receiver's
%       own (LTF) MER kept alongside.
%   Both use the SAME number of samples per weight update (one packet, 1760),
%   so estimation quality is equal and bandwidth is the only difference.
%
% CONTESTANTS (antijam_clear, unmodified)
%   no nulling       conventional beam at the signal (quiescent).
%   detect & null    Approach 1: locate the jammer, null it.
%   max SINR         Approach 2: closed-form beamformer from the covariance.
%   oracle           told the true jammer direction AND frequency: MVDR on the
%                    true interference covariance. The best a single weight
%                    set per element can do. Its OFDM MER uses the closed form
%                    (predict_cw_mer_db), validated to 0.16 dB on 54 cases.
%   oracle at carrier (OFDM only)  told the true direction but nulls it at
%                    the CARRIER frequency, as the narrowband model assumes:
%                    isolates what ignoring the tone's frequency costs.
%
% IMPROVEMENTS (this folder, 2026-10-30; antijam_clear still unmodified)
%   frequency-aware null  (improvement 1) detect & null with the null at the
%                    tone's frequency, estimated from the packet's spectrum.
%   band null        (improvement 2) detect & null with the null spread over
%                    the whole 20 MHz band, depth set from the measured JNR.
%   In the narrowband evaluation both reduce to detect & null exactly (the
%   jammer is at the carrier and the band has zero width), so their narrowband
%   MER is detect & null's by construction and is not re-simulated.
%   A second OFDM run per case replaces the tone by a BARRAGE jammer (white
%   over the 20 MHz, same total power): the case improvement 2 is for. Its MER
%   is the pattern-level per-subcarrier SINR (subcarrier_sinr_db, data
%   subcarriers, error powers averaged), the same for every contestant.
%
% CHOICES (user, 2026-10-30)
%   Arrays: patchs_with_monopoles (6 elements, Cross) and irregular_array_3
%   (11 elements, Copol). Signal at theta 30, phi 0; jammer at 75 and 90 deg
%   (outside the small array's 32 deg guard). SNR 20 dB per element
%   (isotropic); JSR +20 and +40 dB AT THE ELEMENT PORTS.
%
% OUTPUT: results/cw_vs_ofdm_study.json (read by the HTML report) and .mat.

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

CARRIER_HZ       = 2.4e9;
MODULATION_ORDER = 64;
N_DATA_SYMBOLS   = 20;

SIGNAL_THETA_DEG  = 30;
SIGNAL_PHI_DEG    = 0;
JAMMER_THETA_DEG  = [75, 90];
SIGNAL_TO_NOISE_DB = 20;
PORT_JSR_DB        = [20, 40];
TONE_SUBCARRIERS   = 10.5;

ARRAYS = {'patchs_with_monopoles', 'Cross';
          'irregular_array_3',     'Copol'};

% Frequencies at which the final beams' response to the jammer direction is
% sampled for the "where is the null" chart. Units: MHz from the carrier.
SWEEP_MHZ = -10:0.2:10;

ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;
SWEEP_MHZ = unique([SWEEP_MHZ, tone_hz / 1e6]);   % the tone itself is always a sample

% The two improvements, as extra contestants of run_ofdm_closed_loop. They see
% exactly what the antijam_clear approaches see: detector output, covariance,
% the packet's samples.
EXTRAS = struct('name', {'frequency_aware_null', 'band_null'}, 'weights_fn', ...
    {@(arr, jammer_state, covariance, samples) frequency_aware_null(arr, jammer_state, covariance, samples, ofdm), ...
     @(arr, jammer_state, covariance, samples) band_null(arr, jammer_state, covariance, ofdm)});
NAMES = {'no_nulling', 'detect_and_null', 'max_sinr', 'frequency_aware_null', 'band_null'};

fprintf(['CW vs OFDM study: SNR %d dB, port JSR %s dB, jammer %s deg, tone %+.5f MHz (OFDM)\n' ...
         '%d samples per weight update in both evaluations\n\n'], SIGNAL_TO_NOISE_DB, ...
         mat2str(PORT_JSR_DB), mat2str(JAMMER_THETA_DEG), tone_hz / 1e6, ofdm.packet_length);

cases = {};
arrays_info = {};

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
    % One packet of samples per update in BOTH evaluations (sets K).
    array  = add_wideband_geometry(base_array, offsets_wavelengths, CARRIER_HZ, ofdm);
    extent = max(offsets_wavelengths) - min(offsets_wavelengths);
    fprintf('ARRAY %s: %d elements, aperture %.1f x %.1f x %.1f wavelengths, guard %.1f deg, fit coherence %.2f..%.2f\n', ...
        array.name, array.n_elements, extent, array.profile.guard_deg, min(coherence), max(coherence));

    signal_port_db = port_gain_db(array, SIGNAL_THETA_DEG, SIGNAL_PHI_DEG);
    signal_centre  = wideband_steering(array, SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, 0);
    quiescent      = quiescent_weights(signal_centre);

    %% ── no jammer: each evaluation's own ceiling ──
    clean = make_ofdm_scenario( ...
        make_scenario(array.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                      JAMMER_THETA_DEG(1) - SIGNAL_THETA_DEG, SIGNAL_TO_NOISE_DB, ...
                      SIGNAL_TO_NOISE_DB, FORGETTING_LAMBDA), 'cw', tone_hz, ofdm);
    clean.jammer_on(:) = false;
    clean_ofdm = run_ofdm_closed_loop(array, clean, ofdm, FORGETTING_LAMBDA, ...
                                      COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
    scored = SETTLE_STEPS:clean.n_steps;
    no_jammer_ofdm_db = mer_from_error(clean_ofdm.error_power_ideal(scored, :, 1));
    no_jammer_narrowband_db = output_sinr_db(quiescent, clean, 1, array);

    arrays_info{end + 1} = struct( ...
        'name', array.name, 'n_elements', array.n_elements, ...
        'aperture_wl', round(extent * 10) / 10, 'guard_deg', round2(array.profile.guard_deg), ...
        'quiescent_dbi', round2(array.profile.quiescent_dbi), ...
        'fit_coherence', round2([min(coherence), max(coherence)]), ...
        'no_jammer_narrowband_db', round2(no_jammer_narrowband_db), ...
        'no_jammer_ofdm_db', round2(no_jammer_ofdm_db)); %#ok<SAGROW>
    fprintf('  no jammer: MER narrowband %.1f dB, OFDM %.1f dB\n', no_jammer_narrowband_db, no_jammer_ofdm_db);

    for t = 1:numel(JAMMER_THETA_DEG)
        jammer_theta_deg = JAMMER_THETA_DEG(t);
        separation_deg   = jammer_theta_deg - SIGNAL_THETA_DEG;
        jammer_port_db   = port_gain_db(array, jammer_theta_deg, SIGNAL_PHI_DEG);

        for r = 1:numel(PORT_JSR_DB)
            jammer_to_noise_db = SIGNAL_TO_NOISE_DB + PORT_JSR_DB(r) + (signal_port_db - jammer_port_db);

            %% ── narrowband: antijam_clear's own loop ──
            narrow = make_scenario(array.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                                   separation_deg, SIGNAL_TO_NOISE_DB, jammer_to_noise_db, ...
                                   FORGETTING_LAMBDA);
            narrow_results = run_closed_loop(array, narrow, FORGETTING_LAMBDA, ...
                                             COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
            nb = struct( ...
                'no_nulling',      mer_from_sinr(narrow_results.sinr_db(scored, 1)), ...
                'detect_and_null', mer_from_sinr(narrow_results.sinr_db(scored, 2)), ...
                'max_sinr',        mer_from_sinr(narrow_results.sinr_db(scored, 3)), ...
                'oracle',          mer_from_sinr(narrow_results.oracle_sinr_db(scored)));

            %% ── OFDM: the same jammer as a tone between subcarriers ──
            scenario = make_ofdm_scenario( ...
                make_scenario(array.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                              separation_deg, SIGNAL_TO_NOISE_DB, jammer_to_noise_db, ...
                              FORGETTING_LAMBDA), 'cw', tone_hz, ofdm);
            ofdm_results = run_ofdm_closed_loop(array, scenario, ofdm, FORGETTING_LAMBDA, ...
                                                COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS);

            oracle_w  = wideband_oracles(scenario, scored(end), array, ofdm);
            carrier_w = oracle_weights(scenario, scored(end), array);
            [oracle_mer, oracle_sub]   = predict_cw_mer_db(oracle_w,  scenario, scored(end), array, ofdm);
            [carrier_mer, carrier_sub] = predict_cw_mer_db(carrier_w, scenario, scored(end), array, ofdm);

            of = struct();
            names = NAMES;
            for a = 1:numel(names)
                predicted = zeros(numel(scored), numel(ofdm.data_bins));
                for k = 1:numel(scored)
                    [~, sub_db] = predict_cw_mer_db(ofdm_results.weights(:, scored(k), a), ...
                                                    scenario, scored(k), array, ofdm);
                    predicted(k, :) = 10 .^ (-sub_db / 10);
                end
                ideal = ofdm_results.error_power_ideal(scored, :, a);
                of.(names{a}) = struct( ...
                    'mer_db',            round2(mer_from_error(ideal)), ...
                    'mer_receiver_db',   round2(mer_from_error(ofdm_results.error_power(scored, :, a))), ...
                    'mer_predicted_db',  round2(mer_from_error(predicted)), ...
                    'subcarrier_mer_db', round2(-10 * log10(mean(ideal, 1))), ...
                    'null_db',           round2(null_response_db(ofdm_results.weights(:, end, a), ...
                                                                 array, jammer_theta_deg, SIGNAL_PHI_DEG, ...
                                                                 signal_centre, SWEEP_MHZ)));
            end
            of.oracle = struct('mer_db', round2(oracle_mer), 'mer_receiver_db', NaN, ...
                'mer_predicted_db', round2(oracle_mer), 'subcarrier_mer_db', round2(oracle_sub(:).'), ...
                'null_db', round2(null_response_db(oracle_w, array, jammer_theta_deg, SIGNAL_PHI_DEG, ...
                                                   signal_centre, SWEEP_MHZ)));
            of.oracle_at_carrier = struct('mer_db', round2(carrier_mer), 'mer_receiver_db', NaN, ...
                'mer_predicted_db', round2(carrier_mer), 'subcarrier_mer_db', round2(carrier_sub(:).'), ...
                'null_db', round2(null_response_db(carrier_w, array, jammer_theta_deg, SIGNAL_PHI_DEG, ...
                                                   signal_centre, SWEEP_MHZ)));

            %% ── OFDM, barrage jammer of the same total power ──
            barrage = make_ofdm_scenario( ...
                make_scenario(array.profile, 'steady', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG, ...
                              separation_deg, SIGNAL_TO_NOISE_DB, jammer_to_noise_db, ...
                              FORGETTING_LAMBDA), 'barrage', [], ofdm);
            barrage_results = run_ofdm_closed_loop(array, barrage, ofdm, FORGETTING_LAMBDA, ...
                                                   COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS);
            data_index = ismember(ofdm.used_bins, ofdm.data_bins);
            bw = struct();
            for a = 1:numel(names)
                bw.(names{a}) = round2(mer_from_sinr( ...
                    barrage_results.subcarrier_sinr_db(scored, data_index, a)));
            end
            bw.oracle = round2(mer_from_sinr(barrage_results.ceiling_subcarrier_sinr_db( ...
                scored, data_index, strcmp(barrage_results.ceiling_names, 'oracle_one_weight'))));
            bw.band_null_constraints = median(barrage_results.extra_diagnostic(scored, 2, 1));
            bw.band_null_theta_deg    = median(barrage_results.extra_diagnostic(scored, 2, 2));

            one_case = struct( ...
                'array', array.name, 'jammer_theta_deg', jammer_theta_deg, ...
                'jsr_port_db', PORT_JSR_DB(r), ...
                'jsr_isotropic_db', round2(jammer_to_noise_db - SIGNAL_TO_NOISE_DB), ...
                'detected_theta_deg', round2(median(ofdm_results.music_theta_deg(scored), 'omitnan')), ...
                'narrowband', struct('no_nulling', round2(nb.no_nulling), ...
                                     'detect_and_null', round2(nb.detect_and_null), ...
                                     'max_sinr', round2(nb.max_sinr), 'oracle', round2(nb.oracle), ...
                                     'frequency_aware_null', round2(nb.detect_and_null), ...
                                     'band_null', round2(nb.detect_and_null)), ...
                'tone_estimate_mhz', round(median(ofdm_results.extra_diagnostic(scored, 1, 1)) / 1e3) / 1e3, ...
                'frequency_aware_theta_deg', median(ofdm_results.extra_diagnostic(scored, 1, 2)), ...
                'band_null_constraints', median(ofdm_results.extra_diagnostic(scored, 2, 1)), ...
                'band_null_theta_deg', median(ofdm_results.extra_diagnostic(scored, 2, 2)), ...
                'ofdm', of, 'barrage', bw);
            cases{end + 1} = one_case; %#ok<SAGROW>

            fprintf(['  jammer %2d deg, port JSR %+d: MER narrowband / OFDM [dB]  no nulling %5.1f / %5.1f | ' ...
                     'detect&null %5.1f / %5.1f | max SINR %5.1f / %5.1f | oracle %5.1f / %5.1f ' ...
                     '(at carrier %5.1f)\n' ...
                     '      improvements, OFDM tone: freq-aware null %5.1f (tone est %+.4f MHz, aim %g deg) | band null %5.1f (r=%g, aim %g deg)\n' ...
                     '      barrage [dB]: no nulling %5.1f | detect&null %5.1f | max SINR %5.1f | ' ...
                     'freq-aware %5.1f | band null %5.1f (r=%g, aim %g deg) | oracle %5.1f\n'], ...
                jammer_theta_deg, PORT_JSR_DB(r), ...
                nb.no_nulling, of.no_nulling.mer_db, nb.detect_and_null, of.detect_and_null.mer_db, ...
                nb.max_sinr, of.max_sinr.mer_db, nb.oracle, of.oracle.mer_db, of.oracle_at_carrier.mer_db, ...
                of.frequency_aware_null.mer_db, one_case.tone_estimate_mhz, ...
                one_case.frequency_aware_theta_deg, of.band_null.mer_db, ...
                one_case.band_null_constraints, one_case.band_null_theta_deg, ...
                bw.no_nulling, bw.detect_and_null, bw.max_sinr, ...
                bw.frequency_aware_null, bw.band_null, bw.band_null_constraints, ...
                bw.band_null_theta_deg, bw.oracle);
        end
    end
    fprintf('\n');
end

%% ────────────────────── SAVE ─────────────────────────────────────

study = struct( ...
    'created',          datestr(now, 'yyyy-mm-dd HH:MM'), ...
    'modulation_order', MODULATION_ORDER, ...
    'samples_per_update', ofdm.packet_length, ...
    'settled_packets',  numel(scored), ...
    'snr_db',           SIGNAL_TO_NOISE_DB, ...
    'tone_mhz',         tone_hz / 1e6, ...
    'tone_subcarrier',  TONE_SUBCARRIERS, ...
    'loading_factor',   LOADING_FACTOR, ...
    'data_subcarriers', ofdm.data_bins(:).', ...
    'sweep_mhz',        SWEEP_MHZ, ...
    'arrays',           {arrays_info}, ...
    'cases',            {cases});

save(fullfile(results_dir, 'cw_vs_ofdm_study.mat'), 'study');
file_id = fopen(fullfile(results_dir, 'cw_vs_ofdm_study.json'), 'w');
fprintf(file_id, '%s', jsonencode(study));      % [MATLAB] no PrettyPrint on R2020a
fclose(file_id);
fprintf('Done. %d cases -> %s\n', numel(cases), fullfile(results_dir, 'cw_vs_ofdm_study.json'));


%% ────────────────────── HELPERS ──────────────────────────────────

function gain_db = port_gain_db(array, theta_deg, phi_deg)
% Mean realized gain of the elements toward one direction. Units: dBi.
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                           theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end

function mer_db = mer_from_sinr(sinr_db)
% Narrowband MER over steps: error powers averaged (as RMS EVM averages them).
mer_db = -10 * log10(mean(10 .^ (-sinr_db(:) / 10)));
end

function mer_db = mer_from_error(error_power)
% OFDM MER: mean error power over packets and subcarriers, unit-power symbols.
mer_db = -10 * log10(mean(error_power(:)));
end

function response_db = null_response_db(weights, array, theta_deg, phi_deg, signal_centre, sweep_mhz)
% The beam's gain toward the jammer direction across the band, relative to its
% gain toward the signal at the carrier: where in frequency the null sits.
jammer = wideband_steering(array, theta_deg, phi_deg, sweep_mhz * 1e6);
response_db = 20 * log10(abs(weights' * jammer) / abs(weights' * signal_centre));
end

function value = round2(value)
value = round(value * 100) / 100;
end
