function test_w3_timeline()
% ══════════════════════════════════════════════════════════════════
% TEST_W3_TIMELINE
% [M8-PRE W3] link_timeline reproduces the existing special cases to the
% bit, with paired random streams; gating works for noise jammers.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   T1  steady CW jammer, G = 320: packets = simulate_ofdm_packet (E2),
%       gaps = gap_source. Bit-exact, 6 steps.
%   T2  continuous link, G = 0: the same packets, empty gaps.
%   T3  CW pulses, period 320 = the gap, duty 0.25, offsets 0 and 100:
%       packets = simulate_ofdm_packet on make_pulsed_scenario 'sample_pulse',
%       gaps = scheduled_gap_source. Bit-exact, 6 steps.
%   T4  per-packet on / off (make_pulsed_scenario 'packet_pulse', 2 on 2
%       off after 30): packets and gaps (gap_source) bit-exact over 40 steps,
%       across the off packets that draw no jammer numbers.
%   T5  barrage and partial band, ungated: packets = simulate_ofdm_packet.
%   T6  partial band gated (period 160 = 8 us, duty 0.5): mean power on the
%       gated-off samples within 0.3 dB of the noise, on the gated-on samples
%       within 0.5 dB of jammer + noise.
%   Run: cd m8_prework; test_w3_timeline

this_folder = fileparts(mfilename('fullpath'));
ofdm_folder = fileparts(this_folder);
addpath(this_folder);
addpath(fullfile(ofdm_folder, 'agnostic_pilot'));
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, 'loading_window'));
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');

GAP = 320;
SEED = 4242;
GAP_SEED = SEED + 7919;
lw = loading_ofdm_design();
[~, rt] = reaction_time_design();
ofdm = wifi_numerology(lw.modulation_order, lw.n_data_symbols);
[truth, base] = load_measured_band_array(rt.arrays(1, :), ofdm, 2.4e9, 0);
profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, 30, 0);
truth.profile = profile;
tone_hz = 10.5 * ofdm.subcarrier_spacing_hz;
steady = make_ofdm_scenario(make_scenario(profile, 'steady', 30, 0, 30, 20, 40, 0.9), 'cw', tone_hz, ofdm);
always = struct('period_samples', Inf, 'duty', 1, 'phase_samples', 0, 'window_samples', [0, Inf]);
failures = 0;

% ── T1 / T2: steady ──
for G = [GAP, 0]
    reference = with_stream(steady, SEED);
    if G > 0
        gaps = gap_source(reference, truth, ofdm, G, GAP_SEED);
    end
    tl = link_timeline(with_stream(steady, SEED), truth, ofdm, G, always, GAP_SEED);
    same = true;
    for k = 1:6
        step = tl.next();
        packet = simulate_ofdm_packet(reference, k, truth, ofdm);
        same = same && isequal(step.packet, packet.samples) && isequal(step.data_symbols, packet.data_symbols);
        if G > 0
            same = same && isequal(step.gap, gaps());
        else
            same = same && isempty(step.gap);
        end
    end
    failures = failures + report(sprintf('T%d steady jammer, G = %d: bit-exact', 1 + (G == 0), G), same, '6 steps');
end

% ── T3: pulses, period = gap ──
for offset = [0, 100]
    spec = struct('kind', 'sample_pulse', 'pre_steps', 30, 'pulse_samples', 80, 'duty', 0.25, ...
                  'n_cycles', 8, 'offset_samples', offset);
    pulsed = make_pulsed_scenario(steady, spec, ofdm, 0.9);
    reference = with_stream(pulsed, SEED);
    gaps = scheduled_gap_source(reference, truth, ofdm, GAP, GAP_SEED, true(pulsed.n_steps, 1));
    gate = struct('period_samples', 320, 'duty', 0.25, 'phase_samples', offset, 'window_samples', [0, Inf]);
    tl = link_timeline(with_stream(pulsed, SEED), truth, ofdm, GAP, gate, GAP_SEED);
    same = true;
    for k = 1:6
        step = tl.next();
        packet = simulate_ofdm_packet(reference, k, truth, ofdm);
        same = same && isequal(step.packet, packet.samples) && isequal(step.gap, gaps()) && ...
               isequal(step.packet_mask, jammer_gate_mask(pulsed, k, ofdm));
    end
    failures = failures + report(sprintf('T3 pulse period 320, offset %d: bit-exact', offset), same, '6 steps');
end

% ── T4: per-packet on / off ──
spec = struct('kind', 'packet_pulse', 'pre_steps', 30, 'on_packets', 2, 'duty', 0.5, 'n_cycles', 8);
pulsed = make_pulsed_scenario(steady, spec, ofdm, 0.9);
reference = with_stream(pulsed, SEED);
gaps = gap_source(reference, truth, ofdm, GAP, GAP_SEED);
step_samples = GAP + ofdm.packet_length;
start = spec.pre_steps * step_samples;
gate = struct('period_samples', 4 * step_samples, 'duty', 0.5, 'phase_samples', start, ...
              'window_samples', [start, Inf]);
tl = link_timeline(with_stream(pulsed, SEED), truth, ofdm, GAP, gate, GAP_SEED);
same = true;
on_agrees = true;
for k = 1:40
    step = tl.next();
    packet = simulate_ofdm_packet(reference, k, truth, ofdm);
    same = same && isequal(step.packet, packet.samples) && isequal(step.gap, gaps());
    on_agrees = on_agrees && all(step.packet_mask == pulsed.jammer_on(k)) && all(step.gap_mask == pulsed.jammer_on(k));
end
failures = failures + report('T4 packet_pulse (2 on / 2 off): bit-exact', same && on_agrees, ...
                             sprintf('40 steps, %d jammed', sum(pulsed.jammer_on(1:40))));

% ── T5: noise jammers, ungated ──
for kind = {'barrage', 'partial'}
    if strcmp(kind{1}, 'barrage')
        spec_hz = [];
    else
        spec_hz = [-2.5e6, 2.5e6];
    end
    noise_jammer = make_ofdm_scenario(make_scenario(profile, 'steady', 30, 0, 30, 20, 40, 0.9), ...
                                      kind{1}, spec_hz, ofdm);
    reference = with_stream(noise_jammer, SEED);
    tl = link_timeline(with_stream(noise_jammer, SEED), truth, ofdm, GAP, always, GAP_SEED);
    same = true;
    for k = 1:3
        step = tl.next();
        packet = simulate_ofdm_packet(reference, k, truth, ofdm);
        same = same && isequal(step.packet, packet.samples);
    end
    failures = failures + report(sprintf('T5 %s, ungated: bit-exact', kind{1}), same, '3 steps');
end

% ── T6: partial band, gated ──
partial = make_ofdm_scenario(make_scenario(profile, 'steady', 30, 0, 30, -100, 30, 0.9), ...
                             'partial', [-2.5e6, 2.5e6], ofdm);
gate = struct('period_samples', 160, 'duty', 0.5, 'phase_samples', 37, 'window_samples', [0, Inf]);
tl = link_timeline(with_stream(partial, SEED), truth, ofdm, GAP, gate, GAP_SEED);
on_power = [];
off_power = [];
for k = 1:6
    step = tl.next();
    x = [step.gap, step.packet];
    mask = [step.gap_mask, step.packet_mask];
    inner = mask & [false, mask(1:end - 1)] & [mask(2:end), false];         % away from the edges
    outer = ~mask & ~[false, mask(1:end - 1)] & ~[mask(2:end), false];
    p = sum(abs(x) .^ 2, 1);
    on_power = [on_power, p(inner)];                                        %#ok<AGROW>
    off_power = [off_power, p(outer)];                                      %#ok<AGROW>
end
n_el = truth.n_elements;
jammer_per_element = partial.jammer_power * mean(abs(wideband_steering(truth, partial.jammer_theta_deg(1), ...
                     partial.jammer_phi_deg(1), 0)) .^ 2);
off_db = 10 * log10(mean(off_power) / n_el);
on_db = 10 * log10(mean(on_power) / n_el) - 10 * log10(jammer_per_element + 1);
failures = failures + report('T6 partial band gated: off samples at the noise', abs(off_db) < 0.3, ...
                             sprintf('%+.2f dB re noise', off_db));
failures = failures + report('T6 partial band gated: on samples at jammer + noise', abs(on_db) < 0.5, ...
                             sprintf('%+.2f dB re J + N', on_db));

if failures > 0
    error('test_w3_timeline:Failed', '%d check(s) failed.', failures);
end
fprintf('test_w3_timeline: all checks PASS\n');
end

% ────────────────────────── HELPERS ───────────────────────────────

function scenario = with_stream(scenario, seed)
scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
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
