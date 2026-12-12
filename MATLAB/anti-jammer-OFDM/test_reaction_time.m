function test_reaction_time(head_simulator_folder)
% ══════════════════════════════════════════════════════════════════
% TEST_REACTION_TIME
% Checks for the [C3] additions: the jammer gate, the gated MER scorer and
% the pulsed scenarios.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   TEST_REACTION_TIME()
%   TEST_REACTION_TIME(head_simulator_folder)
%
%   1. Without a gate, predict_gated_cw_mer_db equals predict_cw_mer_db.
%   2. Without a gate, simulate_ofdm_packet gives the same packet as the
%      pre-[C3] simulator (only if head_simulator_folder holds that copy).
%   3. A gated run: the closed-form gated MER agrees with the MER measured
%      from the demodulated packets (true-channel equalised), and differs
%      clearly from the ungated prediction.
%   4. A gate with duty 1 reproduces the ungated packet exactly.
%   5. The pulsed scenarios have the duty cycles they were asked for.
%
%   Inputs:
%       head_simulator_folder : OPTIONAL folder holding HEAD's
%                               simulate_ofdm_packet.m.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');

[~, design] = reaction_time_design();
ofdm = wifi_numerology(64, 20);
tone_hz = 10.5 * ofdm.subcarrier_spacing_hz;
[measured, base] = load_measured_band_array(design.arrays(1, :), ofdm, 2.4e9, 0);
profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, 30, 0);
measured.profile = profile;
scenario = make_ofdm_scenario(make_scenario(profile, 'steady', 30, 0, 45, 15, 25, 0.9), ...
                              'cw', tone_hz, ofdm);
n_pass = 0; n_test = 0;

% ── 1 ──
w = quiescent_weights(steering_vector(measured.element_patterns, measured.theta_deg, ...
                                      measured.phi_deg, 30, 0));
w_oracle = wideband_oracles(scenario, 1, measured, ofdm);
difference = [predict_gated_cw_mer_db(w, scenario, 1, measured, ofdm) - predict_cw_mer_db(w, scenario, 1, measured, ofdm), ...
              predict_gated_cw_mer_db(w_oracle, scenario, 1, measured, ofdm) - predict_cw_mer_db(w_oracle, scenario, 1, measured, ofdm)];
[n_pass, n_test] = report(max(abs(difference)) < 1e-9, n_pass, n_test, ...
    sprintf('ungated scorer = predict_cw_mer_db (max diff %.2e dB)', max(abs(difference))));

% ── 2 ──
scenario.random_stream = RandStream('mt19937ar', 'Seed', 7);
packet_new = simulate_ofdm_packet(scenario, 3, measured, ofdm);
if nargin >= 1
    old_path = addpath(head_simulator_folder);      % HEAD's copy shadows the new one
    scenario.random_stream = RandStream('mt19937ar', 'Seed', 7);
    packet_old = simulate_ofdm_packet(scenario, 3, measured, ofdm);
    path(old_path);
    [n_pass, n_test] = report(isequal(packet_new, packet_old), n_pass, n_test, ...
        'ungated packet bit-identical to the pre-[C3] simulator');
end

% ── 3 ── short pulses, 10% duty: closed form vs demodulated packets
gated = make_pulsed_scenario(scenario, struct('kind', 'sample_pulse', 'pre_steps', 30, ...
    'pulse_samples', 100, 'duty', 0.1, 'n_cycles', 8, 'offset_samples', 37), ofdm, 0.9);
signal_per_bin = wideband_steering(measured, 30, 0, ofdm.used_bins(:).' * ofdm.subcarrier_spacing_hz);
predicted = zeros(1, 12); measured_ratio = zeros(1, 12); ungated = zeros(1, 12);
gated.random_stream = RandStream('mt19937ar', 'Seed', 11);
for s = 1:12
    packet = simulate_ofdm_packet(gated, s, measured, ofdm);
    output = w' * packet.samples;
    true_channel = sqrt(gated.signal_power) * (w' * signal_per_bin).';
    received = ofdm_demodulate(output, ofdm, true_channel);
    measured_ratio(s) = mean(abs(received(:) - packet.data_symbols(:)) .^ 2);
    [~, predicted(s)] = predict_gated_cw_mer_db(w, gated, s, measured, ofdm);
    [~, subcarrier_db] = predict_cw_mer_db(w, gated, s, measured, ofdm);
    ungated(s) = mean(10 .^ (-subcarrier_db / 10));
end
mer_measured  = -10 * log10(mean(measured_ratio));
mer_predicted = -10 * log10(mean(predicted));
mer_ungated   = -10 * log10(mean(ungated));
[n_pass, n_test] = report(abs(mer_measured - mer_predicted) < 0.3 && mer_ungated < mer_predicted - 3, ...
    n_pass, n_test, sprintf(['gated closed form %.2f dB vs demodulated %.2f dB ' ...
    '(ungated prediction %.2f dB)'], mer_predicted, mer_measured, mer_ungated));

% ── 4 ── a gate that is always on is no gate
always = gated;
always.jammer_gate.pulse_samples = always.jammer_gate.period_samples;
always.random_stream = RandStream('mt19937ar', 'Seed', 7);
packet_always = simulate_ofdm_packet(always, 3, measured, ofdm);
[n_pass, n_test] = report(isequal(packet_always.samples, packet_new.samples), n_pass, n_test, ...
    'duty-1 gate reproduces the ungated packet');

% ── 5 ── duty cycles
for duty = design.duty
    long = make_pulsed_scenario(scenario, struct('kind', 'packet_pulse', 'pre_steps', 30, ...
        'on_packets', 4, 'duty', duty, 'n_cycles', 8), ofdm, 0.9);
    after = long.jammer_on(31:end);
    short = make_pulsed_scenario(scenario, struct('kind', 'sample_pulse', 'pre_steps', 30, ...
        'pulse_samples', 100, 'duty', duty, 'n_cycles', 8, 'offset_samples', 0), ofdm, 0.9);
    on_samples = 0;
    for s = 31:short.n_steps
        on_samples = on_samples + sum(jammer_gate_mask(short, s, ofdm));
    end
    short_duty = on_samples / ((short.n_steps - 30) * ofdm.packet_length);
    [n_pass, n_test] = report(abs(mean(after) - duty) < 1e-12 && abs(short_duty - duty) < 0.15 * duty, ...
        n_pass, n_test, sprintf('duty %.2f: long %.3f (%d steps), short %.4f (%d steps)', duty, ...
        mean(after), long.n_steps, short_duty, short.n_steps));
end

fprintf('%d/%d PASS\n', n_pass, n_test);
if n_pass < n_test
    error('test_reaction_time:Failed', '%d test(s) failed.', n_test - n_pass);
end
end


function [n_pass, n_test] = report(ok, n_pass, n_test, text)
n_test = n_test + 1;
if ok
    n_pass = n_pass + 1;
    fprintf('PASS  %s\n', text);
else
    fprintf('FAIL  %s\n', text);
end
end
