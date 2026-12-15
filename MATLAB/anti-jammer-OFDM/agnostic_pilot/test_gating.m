function test_gating()
% ══════════════════════════════════════════════════════════════════
% TEST_GATING
% Checks of the gating study's simulator side (scheduled_gap_source).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   T1  ONE TIME LINE. A pulsed jammer (period 320 = the gap) at JNR 60, no
%       signal: the samples of gap k on which the jammer is present are
%       exactly packet-clock samples (k-1) P + m - G, for two offsets.
%   T2  SCHEDULE. gap_on false: no jammer in that gap; true: jammer throughout.

this_folder = fileparts(mfilename('fullpath'));
ofdm_folder = fileparts(this_folder);
addpath(this_folder); addpath(ofdm_folder); addpath(fullfile(ofdm_folder, 'loading_window'));
addpath(fullfile(ofdm_folder, '..', 'antijam_clear')); addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');

GAP = 320;
lw = loading_ofdm_design();
[~, rt] = reaction_time_design();
ofdm = wifi_numerology(lw.modulation_order, lw.n_data_symbols);
[measured, base] = load_measured_band_array(rt.arrays(1, :), ofdm, 2.4e9, 0);
profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, 30, 0);
measured.profile = profile;
steady = make_ofdm_scenario(make_scenario(profile, 'steady', 30, 0, 30, 20, 60, 0.9), ...
                            'cw', 10.5 * ofdm.subcarrier_spacing_hz, ofdm);
failures = 0;

% T1
for offset = [0, 100]
    spec = struct('kind', 'sample_pulse', 'pre_steps', 30, 'pulse_samples', 80, 'duty', 0.25, ...
                  'n_cycles', 8, 'offset_samples', offset);
    scenario = make_pulsed_scenario(steady, spec, ofdm, 0.9);
    gate = scenario.jammer_gate;
    gaps = scheduled_gap_source(scenario, measured, ofdm, GAP, 1, true(scenario.n_steps, 1));
    worst = 0;
    for k = 1:5
        x = gaps();
        present = mean(abs(x) .^ 2, 1) > 100;                 % JNR 60 vs noise 1
        clock = (k - 1) * ofdm.packet_length + (0:GAP - 1) - GAP;
        expected = mod(clock - gate.offset_samples, gate.period_samples) < gate.pulse_samples;
        worst = max(worst, nnz(present ~= expected));
    end
    failures = failures + report(sprintf('T1 gap pulses on the packet clock, offset %d', offset), ...
                                 worst == 0, sprintf('%d samples differ', worst));
end

% T2
scenario = make_pulsed_scenario(steady, struct('kind', 'steady', 'pre_steps', 30), ofdm, 0.9);
gap_on = mod((1:scenario.n_steps).' - 1, 4) == 0;
gaps = scheduled_gap_source(scenario, measured, ofdm, GAP, 2, gap_on);
ok = true;
for k = 1:8
    share = mean(mean(abs(gaps()) .^ 2, 1) > 100);
    ok = ok && share == double(gap_on(k));
end
failures = failures + report('T2 gap_on schedule followed', ok, '8 gaps');

if failures > 0
    error('test_gating:Failed', '%d check(s) FAILED.', failures);
end
fprintf('test_gating: all checks PASS\n');
end

function failed = report(name, ok, detail)
if ok
    fprintf('  PASS  %s  %s\n', name, detail);
    failed = 0;
else
    fprintf('  FAIL  %s  %s\n', name, detail);
    failed = 1;
end
end
