function test_w4_score()
% ══════════════════════════════════════════════════════════════════
% TEST_W4_SCORE
% [M8-PRE W4] m8_score against the closed forms it generalises (CW) and
% against demodulated MER with ideal equalisation (partial band, barrage).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   On irregular_array_4 (measured band), signal 30 deg, jammer 60 deg, three
%   weight sets: the plain beam, the one-weight oracle, a random beam.
%   T1  one CW line, ungated: MER = predict_cw_mer_db and = cw_mer_batch_db
%       to 1e-6 dB.
%   T2  CW pulses (period 320, duty 0.25, two offsets), 5 packets:
%       MER = predict_gated_cw_mer_db to 1e-6 dB; a jammer-free packet too.
%   T3  the rate table at its edges.
%   T4  partial band (centre 5 MHz, edge 5 MHz) and barrage, ungated: the
%       closed form against the demodulated, ideally equalised MER over 40
%       packets; |difference| <= TOL_DB.
%   T5  the same, partial band gated (period 160 = 8 us, duty 0.5) and CW
%       gated (period 2080, duty 0.5, a pulse edge inside the data).
%   TOL_DB = 0.15 dB: the 40-packet estimate's own spread is ~0.03 dB; the
%   rest is the line model (8 lines per subcarrier) and the gate's edges.
%   Run: cd m8_prework; test_w4_score

this_folder = fileparts(mfilename('fullpath'));
ofdm_folder = fileparts(this_folder);
addpath(this_folder);
addpath(fullfile(ofdm_folder, 'agnostic_pilot'));
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, 'loading_window'));
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');

TOL_DB = 0.15;
N_PACKETS = 40;
lw = loading_ofdm_design();
[~, rt] = reaction_time_design();
ofdm = wifi_numerology(lw.modulation_order, lw.n_data_symbols);
[truth, base] = load_measured_band_array(rt.arrays(1, :), ofdm, 2.4e9, 0);
profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, 30, 0);
truth.profile = profile;
tone_hz = 10.5 * ofdm.subcarrier_spacing_hz;
P = ofdm.packet_length;
failures = 0;

cw = make_ofdm_scenario(make_scenario(profile, 'steady', 30, 0, 30, 20, 30, 0.9), 'cw', tone_hz, ofdm);
weights = weight_sets(cw, truth, ofdm);

% ── T1: ungated CW ──
scorer = m8_score('prepare', truth, cw, ofdm);
out = m8_score('score', weights, scorer, true(1, P));
batch = cw_mer_batch_db('prepare', truth, cw, ofdm);
jammer_response = wideband_steering(truth, cw.jammer_theta_deg(1), cw.jammer_phi_deg(1), tone_hz);
reference_batch = cw_mer_batch_db(weights, batch, cw.jammer_power, jammer_response);
worst = 0;
for m = 1:size(weights, 2)
    worst = max([worst, abs(out.mer_db(m) - predict_cw_mer_db(weights(:, m), cw, 1, truth, ofdm)), ...
                 abs(out.mer_db(m) - reference_batch(m))]);
end
failures = failures + report('T1 one CW line, ungated = predict_cw_mer_db, cw_mer_batch_db', worst < 1e-6, ...
    sprintf('max |diff| %.1e dB; MER %s dB', worst, sprintf('%.1f ', out.mer_db)));

% ── T2: gated CW ──
worst = 0;
for offset = [0, 100]
    spec = struct('kind', 'sample_pulse', 'pre_steps', 30, 'pulse_samples', 80, 'duty', 0.25, ...
                  'n_cycles', 8, 'offset_samples', offset);
    pulsed = make_pulsed_scenario(cw, spec, ofdm, 0.9);
    scorer = m8_score('prepare', truth, pulsed, ofdm);
    for k = 1:5
        out = m8_score('score', weights, scorer, jammer_gate_mask(pulsed, k, ofdm));
        for m = 1:size(weights, 2)
            worst = max(worst, abs(out.mer_db(m) - predict_gated_cw_mer_db(weights(:, m), pulsed, k, truth, ofdm)));
        end
    end
end
off = cw;
off.jammer_on(:) = false;
out = m8_score('score', weights, m8_score('prepare', truth, cw, ofdm), false(1, P));
for m = 1:size(weights, 2)
    worst = max(worst, abs(out.mer_db(m) - predict_gated_cw_mer_db(weights(:, m), off, 1, truth, ofdm)));
end
failures = failures + report('T2 CW pulses and no jammer = predict_gated_cw_mer_db', worst < 1e-6, ...
                             sprintf('max |diff| %.1e dB', worst));

% ── T3: rate table ──
rate = m8_score('rate', [4.99, 5, 7.99, 8, 12.9, 13, 24.99, 25, 40, -3]);
expected = [0, 6, 6, 9, 12, 18, 48, 54, 54, 0];
failures = failures + report('T3 rate table edges', isequal(rate, expected), mat2str(rate));

% ── T4 / T5: noise jammers and gates vs demodulation ──
always = struct('period_samples', Inf, 'duty', 1, 'phase_samples', 0, 'window_samples', [0, Inf]);
cases = {
    'partial centre, ungated', 'partial', [-2.5e6, 2.5e6], always;
    'partial edge, ungated',   'partial', [5.0e6, 10e6],   always;
    'barrage, ungated',        'barrage', [],              always;
    'partial centre, gated 8 us / 0.5', 'partial', [-2.5e6, 2.5e6], ...
        struct('period_samples', 160, 'duty', 0.5, 'phase_samples', 37, 'window_samples', [0, Inf]);
    'CW, gated 104 us / 0.5',  'cw', tone_hz, ...
        struct('period_samples', 2080, 'duty', 0.5, 'phase_samples', 1000, 'window_samples', [0, Inf])};
for c = 1:size(cases, 1)
    scenario = make_ofdm_scenario(make_scenario(profile, 'steady', 30, 0, 30, 20, 20, 0.9), ...
                                  cases{c, 2}, cases{c, 3}, ofdm);
    scenario.random_stream = RandStream('mt19937ar', 'Seed', 1000 + c);
    w = weight_sets(scenario, truth, ofdm);
    scorer = m8_score('prepare', truth, scenario, ofdm);
    tl = link_timeline(scenario, truth, ofdm, 0, cases{c, 4}, 1);
    signal_per_bin = wideband_steering(truth, scenario.signal_theta_deg, scenario.signal_phi_deg, ...
                                       ofdm.used_bins(:).' * ofdm.subcarrier_spacing_hz);
    demod_error = zeros(1, size(w, 2));
    formula_error = zeros(1, size(w, 2));
    for k = 1:N_PACKETS
        step = tl.next();
        out = m8_score('score', w, scorer, step.packet_mask);
        formula_error = formula_error + 10 .^ (-out.mer_db / 10);
        for m = 1:size(w, 2)
            output = w(:, m)' * step.packet;
            true_channel = sqrt(scenario.signal_power) * (w(:, m)' * signal_per_bin).';
            received = ofdm_demodulate(output, ofdm, true_channel);
            demod_error(m) = demod_error(m) + mean(abs(received(:) - step.data_symbols(:)) .^ 2);
        end
    end
    demod_db = -10 * log10(demod_error / N_PACKETS);
    formula_db = -10 * log10(formula_error / N_PACKETS);
    difference = formula_db - demod_db;
    failures = failures + report(sprintf('T%d %s: formula vs demodulated', 4 + (c > 3), cases{c, 1}), ...
        all(abs(difference) <= TOL_DB), sprintf('formula %s dB, diff %s dB', ...
        sprintf('%.2f ', formula_db), sprintf('%+.3f ', difference)));
end

if failures > 0
    error('test_w4_score:Failed', '%d check(s) failed.', failures);
end
fprintf('test_w4_score: all checks PASS\n');
end

% ────────────────────────── HELPERS ───────────────────────────────

function weights = weight_sets(scenario, truth, ofdm)
% The plain beam, the one-weight oracle, a random beam (unit gain to the signal).
signal = wideband_steering(truth, scenario.signal_theta_deg, scenario.signal_phi_deg, 0);
plain = signal / (signal' * signal);
oracle = wideband_oracles(scenario, 1, truth, ofdm);
stream = RandStream('mt19937ar', 'Seed', 7);
random = complex(randn(stream, size(signal)), randn(stream, size(signal)));
random = random / conj(signal' * random);
weights = [plain, oracle, random];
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
