function test_chirp(array_index)
% ══════════════════════════════════════════════════════════════════
% TEST_CHIRP
% [CHIRP] Checks of the chirp jammer and its scorer against the shipped
% bench, before any number of the study is believed.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   TEST_CHIRP(array_index): 1 or 2, the array T3 and T4 use (T1, T2 are the same for both).
%
%   T1  the waveform's phase steps follow the stated frequency, through the
%       restarts too, and it is in the channel for the expected share of time
%   T2  chirp_score equals the shipped score_packet on a CW tone
%   T3  a chirp of (nearly) zero width behaves as the shipped CW jammer: the
%       oracle and the plain beam exactly, gap MVDR within 0.03 dB, max SINR
%       on average (it reacts to the tone's random phase, which differs)
%   T4  the analytic MER is what a receiver demodulating the packets measures,
%       as well as it is for a tone. The simulator itself is up to 0.25 dB
%       optimistic on patchs_with_monopoles, with no jammer too.

T3_SEEDS = [7, 101, 20260912, 11, 12, 13];

design = chirp_design();
context = chirp_context(design);
rate_hz = 20e6;
options = struct('clock_seed_offset', design.clock_seed_offset, 'on_packet', 1, 'keep_samples', false, 'start_sample', []);

% ── T1 ──
worst_hz = 0;
worst_share = 0;
for s = design.settings
    chirp = struct('band_hz', s.band_hz, 'period_samples', s.period_samples, 'shape', s.shape, ...
                   'start_sample', 37.3, 'start_phase_rad', 0.4, 'on_sample', -Inf);
    fine = 64;                                       % 64 points per sample: steps well under a cycle
    index = (0:20 * 2080 * fine - 1) / fine;
    [tone, ~, f] = chirp_waveform(index, chirp, rate_hz);
    inside = abs(f(1:end - 1)) < rate_hz / 2 * 0.98 & abs(f(2:end)) < rate_hz / 2 * 0.98 ...
             & abs(diff(f)) < diff(s.band_hz) / 4;
    measured = angle(tone(2:end) .* conj(tone(1:end - 1))) * rate_hz * fine / (2 * pi);
    middle = (f(1:end - 1) + f(2:end)) / 2;
    worst_hz = max(worst_hz, max(abs(measured(inside) - middle(inside))) / diff(s.band_hz));
    [~, on] = chirp_waveform(0:s.period_samples * 50 - 1, chirp, rate_hz);
    worst_share = max(worst_share, abs(mean(on) - min(1, rate_hz / diff(s.band_hz))));
end
report('T1 frequency follows the sweep; share of time in the channel', worst_hz < 0.02 && worst_share < 0.01, ...
       sprintf('largest error %.2g of the width; share off by %.2g', worst_hz, worst_share));

% ── T2 ──
a = context.arrays(1);
cfg = chirp_config(a.path, 'cw', 20, 20, design);
link = link_timeline(cfg, a.model, a.truths{1}, a.pairs(1, :), 7);
scorer = score_prepare(a.truths{1}, link);
scorer.bin_rows = mod(link.ofdm.data_bins(:), link.ofdm.fft_size) + 1;
tone = exp(1i * 2 * pi * link.scenario.jammer_spec_hz * (0:link.packet_samples - 1) / rate_hz);
J = sqrt(link.scenario.jammer_power) * band_steering(a.truths{1}, a.pairs(1, 3), a.pairs(1, 4), ...
                                                     link.scenario.jammer_spec_hz) * tone;
w = [plain_beam(steering(a.model, 30, 0)), oracle_weights(link.scenario, a.truths{1}, true)];
mine = chirp_score(w, scorer, J);
shipped = score_packet(w, scorer, true(1, link.packet_samples));
difference = max(abs([mine.mer_db - shipped.mer_db, mine.sinr_db - shipped.sinr_db]));
report('T2 the scorer equals the shipped one on a tone', difference < 1e-8, sprintf('%.2g dB', difference));

% ── T3 ──
still = struct('band_hz', 3.28125e6 + [-1, 1], 'period_samples', 180, 'shape', 'sawtooth');
for a = context.arrays(array_index)
    difference = [];
    for seed = T3_SEEDS
        shipped = bench_run(chirp_config(a.path, 'cw', 20, 10, design), a.model, a.truths{1}, a.pairs(1, :), ...
                            seed, a.loading(1));
        mine = chirp_run(chirp_config(a.path, 'chirp', 20, 10, design), a.model, a.truths{1}, ...
                         a.pairs(1, :), seed, a.loading(1), still, options);
        difference(end + 1, :) = run_mer(shipped) - run_mer(mine); %#ok<AGROW>
    end
    report(['T3 a chirp of no width is the shipped CW jammer, ', a.name], ...
           max(max(abs(difference(:, 3:4)))) < 1e-6 && max(abs(difference(:, 1))) < 0.03 ...
           && abs(mean(difference(:, 2))) < 0.1, ...
           sprintf('oracle and plain %.2g dB, gap MVDR %.3f dB, max SINR mean %.3f dB over %d seeds', ...
                   max(max(abs(difference(:, 3:4)))), max(abs(difference(:, 1))), mean(difference(:, 2)), ...
                   numel(T3_SEEDS)));
end

% ── T4 ──
options.keep_samples = true;
for a = context.arrays(array_index)
    offset = zeros(0, 2);
    tone_and_chirps = [struct('name', '', 'family', '', 'band_hz', still.band_hz, 'period_samples', 180, ...
                              'shape', 'sawtooth'), design.settings([1, 5, 8])];
    for s = tone_and_chirps
        run = chirp_run(chirp_config(a.path, 'chirp', 20, 20, design), a.model, a.truths{2}, a.pairs(2, :), ...
                        101, a.loading(2), s, options);
        scored = design.settle_packets + 1:size(run.mer_db, 1);
        analytic = mean(10 .^ (-run.mer_db(scored, 1:2) / 10), 1);
        measured = mean(10 .^ (-run.demodulated_mer_db(scored, :) / 10), 1);
        offset(end + 1, :) = 10 * log10(measured ./ analytic); %#ok<AGROW>
    end
    added = max(max(abs(offset(2:end, :) - offset(1, :))));
    report(['T4 the score is what demodulating measures, as well as for a tone, ', a.name], added < 0.05, ...
           sprintf('a tone is off by up to %.3f dB (the simulator''s own), a chirp adds up to %.3f dB', ...
                   max(abs(offset(1, :))), added));
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function mer = run_mer(run)
mer = -10 * log10(mean(10 .^ (-run.mer_db(31:end, :) / 10), 1));
end

function report(name, ok, detail)
words = {'FAIL', 'PASS'};
fprintf('%s  %s: %s\n', words{ok + 1}, name, detail);
end
