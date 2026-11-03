function results = run_ofdm_closed_loop(array, scenario, ofdm, forgetting_lambda, ...
                                        covariance_horizon_steps, loading_factor, ...
                                        extra_approaches, truth_array)
% ══════════════════════════════════════════════════════════════════
% RUN_OFDM_CLOSED_LOOP
% antijam_clear's closed loop, fed Wi-Fi packets and scored per subcarrier.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   results = RUN_OFDM_CLOSED_LOOP(array, scenario, ofdm, forgetting_lambda, ...
%                                  covariance_horizon_steps, loading_factor)
%   results = RUN_OFDM_CLOSED_LOOP(..., extra_approaches)
%   results = RUN_OFDM_CLOSED_LOOP(..., extra_approaches, truth_array)
%
%   THE ALGORITHMS ARE UNTOUCHED. Each step is the same five calls as
%   antijam_clear/run_closed_loop -- sample_covariance, detect_jammer,
%   detect_and_null, max_sinr_weights, quiescent_weights -- on the same kind of
%   input: a block of complex samples from every element. Only the block is
%   different (one OFDM packet across 20 MHz instead of K narrowband
%   snapshots) and so is the scoring. Nothing here is passed the scenario
%   except the simulator and the scorers.
%
%   TRUTH ARRAY [C2]. By default the hardware is the model: one array for
%   everything. With truth_array (perturb_array_patterns) the packets, the
%   scorers, the oracles and the true channel use the hardware's patterns,
%   while the algorithms, the quiescent beam and the extras keep the clean
%   calibration (array). Rescoring the weights afterwards would not do: max
%   SINR learns from the received data, so that data must come from the
%   hardware while the loop runs.
%
%   PER STEP, PER APPROACH, it records
%     - the per-subcarrier pattern-level SINR (subcarrier_sinr_db);
%     - the antijam_clear centre-frequency SINR (output_sinr_db), for
%       continuity with every number already published;
%     - what a Wi-Fi receiver actually gets: the packet is beamformed with that
%       step's weights, demodulated (LTF channel estimate, equalise), and the
%       error power per data subcarrier and the raw bit errors are kept,
%       along with the equalised IQ points themselves;
%     - the same error power with the TRUE channel in place of the LTF
%       estimate (ideal-channel MER: the beamformer's effect alone);
%     - the effective channel g_k = w' e_s(f_k), so that the jump between
%       consecutive weight sets -- what a receiver would suffer if weights
%       changed after its LTF -- can be reported.
%   plus the same three quantities for the ceilings: antijam_clear's
%   narrowband oracle, and the two wideband oracles (wideband_oracles).
%
%   Inputs:
%       array                    : struct from make_array + add_wideband_geometry.
%       scenario                 : struct from make_ofdm_scenario. TRUTH.
%       ofdm                     : struct from wifi_numerology.
%       forgetting_lambda        : covariance memory factor (as antijam_clear).
%       covariance_horizon_steps : 1/(1 - lambda), for detect_jammer.
%       loading_factor           : diagonal loading, multiple of noise floor.
%       extra_approaches         : OPTIONAL struct array, one per additional
%                                  approach scored alongside the three, with
%           name       : text, appended to results.names.
%           weights_fn : @(array, jammer_state, covariance, samples) returning
%                        [weights, diagnostic] -- observations only, as for
%                        the antijam_clear approaches. diagnostic is a
%                        (1 x 2) row kept per step (e.g. the estimated tone
%                        frequency and the null's direction).
%       truth_array              : OPTIONAL, the hardware the packets come
%                                  from; same struct as array, other patterns.
%                                  Default: array. [] also means array.
%
%   Outputs:
%       results : struct with fields (n_app = 3 + numel(extra_approaches))
%           names              : {'quiescent','detect_and_null','max_sinr', extras}.
%           ceiling_names      : {'oracle_narrowband','oracle_one_weight',
%                                 'oracle_per_subcarrier'}.
%           subcarrier_sinr_db : (n_steps x 52 x 3) approaches.     Units: dB.
%           ceiling_subcarrier_sinr_db : (n_steps x 52 x 3).         Units: dB.
%           centre_sinr_db     : (n_steps x 3) output_sinr_db at f0. Units: dB.
%           error_power        : (n_steps x 48 x 3) mean |eq - sent|^2 per data bin,
%                                LTF-equalised (what a Wi-Fi receiver gets).
%           error_power_ideal  : (n_steps x 48 x 3) the same, true-channel equalised.
%           received_symbols   : (n_steps x 48 x n_data x 3) LTF-equalised IQ points.
%           sent_symbols       : (n_steps x 48 x n_data) what was transmitted.
%           weights            : (n_elements x n_steps x 3) the weights used.
%           bit_errors         : (n_steps x 3) count.
%           bits_per_step      : scalar count.
%           effective_channel  : (n_steps x 52 x 3) complex g_k.
%           music_theta_deg    : (n_steps x 1) detector's angle, for checking.
%           extra_diagnostic   : (n_steps x numel(extra_approaches) x 2).
%   The arrays documented with a last dimension of 3 have n_app there.

if nargin < 7 || isempty(extra_approaches)
    extra_approaches = struct('name', {}, 'weights_fn', {});
end
if nargin < 8 || isempty(truth_array)
    truth_array = array;
end
n_extra   = numel(extra_approaches);
n_app     = 3 + n_extra;

n_steps   = scenario.n_steps;
n_used    = numel(ofdm.used_bins);
n_data    = numel(ofdm.data_bins);
bin_hz    = ofdm.used_bins(:).' * ofdm.subcarrier_spacing_hz;
n_bits    = ofdm.bits_per_symbol * n_data * ofdm.n_data_symbols;

results = struct( ...
    'names',                      {[{'quiescent', 'detect_and_null', 'max_sinr'}, ...
                                    {extra_approaches.name}]}, ...
    'ceiling_names',              {{'oracle_narrowband', 'oracle_one_weight', 'oracle_per_subcarrier'}}, ...
    'subcarrier_sinr_db',         nan(n_steps, n_used, n_app), ...
    'ceiling_subcarrier_sinr_db', nan(n_steps, n_used, 3), ...
    'centre_sinr_db',             nan(n_steps, n_app), ...
    'error_power',                nan(n_steps, n_data, n_app), ...
    'error_power_ideal',          nan(n_steps, n_data, n_app), ...
    'received_symbols',           nan(n_steps, n_data, ofdm.n_data_symbols, n_app), ...
    'sent_symbols',               nan(n_steps, n_data, ofdm.n_data_symbols), ...
    'weights',                    nan(array.n_elements, n_steps, n_app), ...
    'bit_errors',                 nan(n_steps, n_app), ...
    'bits_per_step',              n_bits, ...
    'effective_channel',          nan(n_steps, n_used, n_app), ...
    'music_theta_deg',            nan(n_steps, 1), ...
    'extra_diagnostic',           nan(n_steps, n_extra, 2));

signal_centre  = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                 array.profile.signal_theta_deg, array.profile.signal_phi_deg);
signal_per_bin = wideband_steering(truth_array, array.profile.signal_theta_deg, ...
                                   array.profile.signal_phi_deg, bin_hz);      % the hardware's
quiescent_beam = quiescent_weights(signal_centre);

covariance       = [];
detector_history = [];

for step_index = 1:n_steps

    % ── what the receiver sees, and the unchanged algorithms ──
    packet     = simulate_ofdm_packet(scenario, step_index, truth_array, ofdm);
    covariance = sample_covariance(covariance, packet.samples, forgetting_lambda);
    [jammer_state, detector_history] = detect_jammer(covariance, detector_history, ...
                                                     array, covariance_horizon_steps);
    weights = {quiescent_beam, ...
               detect_and_null(array, jammer_state), ...
               max_sinr_weights(covariance, array, loading_factor)};
    for e = 1:n_extra
        [weights{3 + e}, diagnostic] = ...
            extra_approaches(e).weights_fn(array, jammer_state, covariance, packet.samples);
        results.extra_diagnostic(step_index, e, :) = diagnostic;
    end

    % ── scoring against the truth ──
    for a = 1:n_app
        w = weights{a};
        results.subcarrier_sinr_db(step_index, :, a) = ...
            subcarrier_sinr_db(w, scenario, step_index, truth_array, ofdm);
        results.centre_sinr_db(step_index, a) = output_sinr_db(w, scenario, step_index, truth_array);
        results.effective_channel(step_index, :, a) = w' * signal_per_bin;

        output = w' * packet.samples;
        [received, ~] = ofdm_demodulate(output, ofdm);
        results.error_power(step_index, :, a) = mean(abs(received - packet.data_symbols) .^ 2, 2);
        results.received_symbols(step_index, :, :, a) = received;
        results.weights(:, step_index, a) = w;

        true_channel = sqrt(scenario.signal_power) * (w' * signal_per_bin).';
        received_ideal = ofdm_demodulate(output, ofdm, true_channel);
        results.error_power_ideal(step_index, :, a) = ...
            mean(abs(received_ideal - packet.data_symbols) .^ 2, 2);
        decided = qam_demap(received(:), ofdm.modulation_order);
        results.bit_errors(step_index, a) = sum(decided ~= packet.data_bits);
    end

    [one_weight, per_subcarrier] = wideband_oracles(scenario, step_index, truth_array, ofdm);
    ceilings = {oracle_weights(scenario, step_index, truth_array), one_weight, per_subcarrier};
    for c = 1:3
        results.ceiling_subcarrier_sinr_db(step_index, :, c) = ...
            subcarrier_sinr_db(ceilings{c}, scenario, step_index, truth_array, ofdm);
    end

    results.music_theta_deg(step_index) = jammer_state.measured_theta_deg;
    results.sent_symbols(step_index, :, :) = packet.data_symbols;
end

if ~all(isfinite(results.subcarrier_sinr_db(:))) || ~all(isfinite(results.error_power(:)))
    error('run_ofdm_closed_loop:NonFiniteScores', ...
        'The run produced non-finite scores -- the failure mode that looks like success.');
end
end
