function checks = test_physics(example_configs)
% ══════════════════════════════════════════════════════════════════
% TEST_PHYSICS
% What must hold whatever the numbers: on the first example array (P5: on
% each of them).
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   checks = TEST_PHYSICS(example_configs)
%
%   P1  The oracle bounds every method (steady CW and barrage jammers,
%       combined hardware): median MER over the scored packets.
%   P2  No jammer, clean hardware: the plain beam is the no-jammer optimum
%       (white noise), and both methods come within 0.3 dB of it.
%   P3  The null: a steady CW jammer at JNR 40, clean hardware, is held below
%       the output noise by gap MVDR on every scored packet.
%   P4  Gap MVDR's estimate holds no signal on a gapped link: its loss to the
%       oracle at SNR 5 and SNR 20 agrees within 0.5 dB (combined hardware,
%       steady CW, JNR 20) and the per-packet check does not switch.
%   P5  The analytic score is what a receiver measures: the packets
%       demodulated (ideal channel) through gap MVDR's weights give the
%       pooled MER the scorer predicts (CW, partial band and chirp), within
%       0.2 dB on the first example array and 0.3 dB on the others.
%   P6  Another link runs: 802.11ac at 80 MHz, a steady barrage at JNR 40
%       and 802.11n at 40 MHz, a pulsed CW tone at 12 MHz (outside a 20 MHz
%       channel), on the linear-phase band (the example sweep covers only
%       +-10 MHz): finite scores, the oracle bounds every method on the
%       steady jammer, gap MVDR within 1 dB of the oracle there, and every
%       packet's rate is its link's rate for its MER.
%   P7  The scorer's closed-form leakage is the sum it replaces: random
%       gates over 64- and 256-sample windows, to 1e-12 of N^2.
%   P8  The jammer map: its weights cover the sphere (4 pi) and its phi
%       range counts 360 once; at three directions it is the sweep's preview
%       to 1e-9 dB (the map builds its hardware on the whole sphere, the
%       sweep at its pairs' directions: array_at_directions gives the same
%       steering, halfway between two grid angles too); the guard flag holds the signal and not its
%       opposite; the weighted summary of theta itself over the sphere has
%       its median at 90 deg and its 90 % point where the cap's area says
%       (cos(theta) = -0.8, the grid's next row: 150 deg).
%   P9  The chirp jammer: its waveform is the same in one piece and in two,
%       turns at its stated frequency, and is on for the share of the sweep
%       inside the channel; the scorer from samples equals the scorer from
%       lines on a CW tone (1e-9 dB); against the typical chirp (20 MHz in
%       9 us, JNR 40) gap MVDR is within 0.5 dB of the oracle; the oracle
%       bounds every method there and for a sweep slower than a packet.
%   P10 The spectrograms: the jammer's part of the buffer has the JNR stated
%       (CW, partial band, pulsed: 0.2 dB), and the buffer without it is the
%       same seed's buffer with the jammer off (chirp: to rounding); white
%       noise averages 0 dB and a tone stands at its frequency and level;
%       Setup's preview of a 20 MHz in 9 us chirp climbs 20/9 MHz per us.
%   P11 The jammer map of an array given 3 dB in front and -10 dB behind: the
%       same per port, moved by those gains at an isotropic antenna.
%   P12 A single run and a sweep cell at isotropic SNR and JNR are those at
%       the per-port levels higher by the mean element gains (1e-6 dB), the
%       rule's loading included.
%   P13 Every element 6 dB weaker: per port nothing changes, at an isotropic
%       antenna the no-jammer SINR falls 6 dB.
%   P14 Both arrays' gains toward theta 30 and their no-jammer output SNR on
%       ideal hardware, against a separate hand calculation (0.1 dB).
%   Every run asserts finite weights and w' e_s = 1 inside the methods.
%
%   Inputs:
%       example_configs : cell of config paths, one per example array.
%
%   Outputs:
%       checks : struct array (name, ok, detail).

path = example_configs{1};
base = validate_config(read_config(path), fileparts(path));
model = array_load(base.arrays(1), base.carrier_hz);
pair = base.geometry.pairs(1, :);
seed = base.run.seeds(1);
combined = hardware_build(model, base.hardware, base.hardware.build_seeds(1));
profile = array_profile(model, pair(1), pair(2));
loading = bench_loading(base, model, profile, base.loading.snr_top_db);
steady_cw = {'jammer.spectrum', 'cw', 'jammer.band_mhz', [], 'jammer.period_us', [], 'jammer.duty', [], ...
             'jammer.phase_us', [], 'jammer.on_us', 0, 'jammer.off_us', []};
checks = struct('name', {}, 'ok', {}, 'detail', {});

% ── P1 ──
barrage = [steady_cw, {'jammer.spectrum', 'barrage', 'jammer.cw_offset_mhz', []}];
details = {};
ok = true;
for c = {steady_cw, barrage}
    cfg = case_config(path, [c{1}, {'power.snr_port_db', 20, 'power.jnr_port_db', 40}]);
    run = bench_run(cfg, model, combined, pair, seed, loading);
    scored = cfg.run.settle_packets + 1:cfg.run.n_steps;
    med = median(run.mer_db(scored, :), 1);
    oracle = med(strcmp(run.methods, 'oracle'));
    ok = ok && all(med <= oracle + 0.05);
    details{end + 1} = sprintf('%s: oracle %.2f, %s', cfg.jammer.spectrum, oracle, ...
        strjoin(cellfun(@(n, v) sprintf('%s %.2f', n, v), run.methods, num2cell(med), 'UniformOutput', false), ', ')); %#ok<AGROW>
end
checks(end + 1) = check('P1 the oracle bounds every method', ok, strjoin(details, '; '));

% ── P2 ──
cfg = case_config(path, [steady_cw, {'power.snr_port_db', 20, 'power.jnr_port_db', -200}]);
run = bench_run(cfg, model, model, pair, seed, loading);
scored = cfg.run.settle_packets + 1:cfg.run.n_steps;
med = median(run.mer_db(scored, :), 1);
plain = med(strcmp(run.methods, 'plain'));
gaps = abs(med(1:end - 2) - plain);
checks(end + 1) = check('P2 no jammer: plain beam = optimum; the methods within 0.3 dB of it', ...
    abs(plain - run.nojam_mer_db) < 0.01 && all(gaps < 0.3), ...
    sprintf('plain %.3f, no-jammer reference %.3f dB; gap MVDR, max SINR off by %s dB', plain, ...
    run.nojam_mer_db, mat2str(gaps, 2)));

% ── P3 ──
cfg = case_config(path, [steady_cw, {'power.snr_port_db', 20, 'power.jnr_port_db', 40}]);
run = bench_run(cfg, model, model, pair, seed, loading);
[~, jammer_power] = link_powers(model, pair, 20, 40, 'port');
jammer_steering = band_steering(model, pair(3), pair(4), cfg.jammer.spec_hz);
residual_db = zeros(numel(scored), 1);
for k = 1:numel(scored)
    w = run.weights(:, scored(k), 1);
    residual_db(k) = 10 * log10(jammer_power * abs(w' * jammer_steering) ^ 2 / norm(w) ^ 2);
end
checks(end + 1) = check('P3 gap MVDR holds a steady CW jammer at JNR 40 below the noise', all(residual_db < 0), ...
    sprintf('residual jammer over output noise: worst %.1f dB, median %.1f dB', max(residual_db), median(residual_db)));

% ── P4 ──
loss = zeros(1, 2);
switches = 0;
snrs = [5, 20];
for s = 1:2
    cfg = case_config(path, [steady_cw, {'power.snr_port_db', snrs(s), 'power.jnr_port_db', 20}]);
    run = bench_run(cfg, model, combined, pair, seed, loading);
    loss(s) = median(run.mer_db(scored, strcmp(run.methods, 'oracle')) - run.mer_db(scored, 1));
    switches = switches + sum(run.info.f1_switched(scored));
end
checks(end + 1) = check('P4 gap MVDR learns no signal: the same loss at SNR 5 and 20', ...
    abs(loss(1) - loss(2)) < 0.5 && switches == 0, ...
    sprintf('loss to the oracle %.2f dB at SNR 5, %.2f dB at SNR 20; %d switches', loss(1), loss(2), switches));

% ── P5 ──
LIMITS_DB = [0.2, 0.3];                                      % the first example array, the others
details = {};
ok = true;
partial = [steady_cw, {'jammer.spectrum', 'partial_band', 'jammer.cw_offset_mhz', [], ...
                      'jammer.band_mhz', [-2.5, 2.5]}];        % later keys override earlier ones
chirp = [steady_cw, {'jammer.spectrum', 'chirp', 'jammer.cw_offset_mhz', [], 'jammer.chirp_width_mhz', 20, ...
                     'jammer.chirp_period_us', 9}];
for a = 1:numel(example_configs)
    for c = {steady_cw, partial, chirp}
        [measured_db, predicted_db, cfg] = demodulated_mer(example_configs{a}, c{1});
        ok = ok && abs(measured_db - predicted_db) < LIMITS_DB(min(a, 2));
        details{end + 1} = sprintf('%s, %s: measured %.2f, predicted %.2f dB', cfg.arrays(1).name, ...
                                   cfg.jammer.spectrum, measured_db, predicted_db); %#ok<AGROW>
    end
end
checks(end + 1) = check('P5 the analytic MER is what a receiver measures', ok, strjoin(details, '; '));

% ── P6 ──
presets = link_presets();
link_keys = @(p) {'link.name', p.name, 'link.sample_rate_mhz', p.sample_rate_mhz, 'link.fft_size', p.fft_size, ...
    'link.cp_samples', p.cp_samples, 'link.subcarriers', p.subcarriers, 'link.pilots', p.pilots, ...
    'link.rate_table', p.rate_table};
cases = {presets(3), [steady_cw, {'jammer.spectrum', 'barrage', 'jammer.cw_offset_mhz', []}], true; ...
         presets(2), [steady_cw, {'jammer.cw_offset_mhz', 12, 'jammer.period_us', 40, 'jammer.duty', 0.5, ...
                                  'jammer.phase_us', 'random'}], false};
linear_array = base.arrays(1);
linear_array.sweep_folder = '';                     % the CST sweep covers +-10 MHz only
linear = array_load(linear_array, base.carrier_hz);
details = {};
ok = true;
for c = 1:size(cases, 1)
    p = cases{c, 1};
    cfg = case_config(path, [link_keys(p), cases{c, 2}, {'power.snr_port_db', 20, 'power.jnr_port_db', 40, ...
                                                         'run.settle_packets', 30, 'run.scored_packets_min', 20}]);
    clock_start = tic;
    run = bench_run(cfg, linear, linear, pair, seed, loading);
    scored = cfg.run.settle_packets + 1:cfg.run.n_steps;
    med = median(run.mer_db(scored, :), 1);
    oracle = med(strcmp(run.methods, 'oracle'));
    gap_loss = oracle - med(strcmp(run.methods, 'gap_mvdr'));
    rates_ok = isequal(run.rate_mbps, rate_table(run.mer_db, cfg.link.rate_table));
    ok = ok && all(isfinite(run.mer_db(:))) && rates_ok;
    if cases{c, 3}
        ok = ok && all(med <= oracle + 0.05) && gap_loss < 1;
    end
    details{end + 1} = sprintf('%s, %s: oracle %.2f dB, gap MVDR %.2f dB below, rates %g..%g Mb/s, %.0f s', ...
        p.name, cfg.jammer.spectrum, oracle, gap_loss, min(run.rate_mbps(:)), max(run.rate_mbps(:)), ...
        toc(clock_start)); %#ok<AGROW>
end
checks(end + 1) = check('P6 another link runs: 802.11ac 80 MHz and 802.11n 40 MHz', ok, strjoin(details, '; '));

% ── P7 ──
worst = 0;
stream = RandStream('mt19937ar', 'Seed', 7);
for N = [64, 256]
    delta = (rand(stream, 1, 2000) - 0.5) * 0.98 * N;
    delta(1:20) = round(delta(1:20));                  % lines on bins, the jammer's own bin included
    delta(21) = 0;
    phasor = exp(1i * 2 * pi * (0:N - 1).' * delta / N);
    for trial = 1:50
        on = rand(stream, N, 1) < 0.5;
        direct = abs(double(on).' * phasor) .^ 2;
        edges = diff([false; on; false]);
        first = find(edges == 1) - 1;
        last = find(edges == -1) - 2;
        closed = zeros(size(delta));
        for r = 1:numel(first)
            closed = closed + window_leakage(delta, first(r), last(r), N);
        end
        worst = max(worst, max(abs(abs(closed) .^ 2 - direct)) / N ^ 2);
    end
end
p7 = check('P7 the closed-form leakage is the sum it replaces', worst < 1e-12, ...
    sprintf('largest difference %.1e of N^2 over 100 random gates', worst));
checks(end + 1) = p7;

% ── P8 ──
cfg = base;
cfg.jammer_map = struct('theta_deg', [0, 180], 'phi_deg', [0, 360], 'step_deg', 15, ...
                        'snr_db', 20, 'jnr_db', 30);
cfg.power.reference = 'port';
map = bench_jammer_map(cfg, {}, {model}, []);
A = map.arrays(1);
covered = abs(sum(map.weights_sr(:)) - 4 * pi) < 1e-9 && numel(map.theta_deg) == 13 && numel(map.phi_deg) == 24;
probes = [60, 45; 120, 210; 165, 300];          % on the 15 deg grid
same = true;
for k = 1:size(probes, 1)
    swept = cfg;
    swept.sweep.snr_port_db = cfg.jammer_map.snr_db;
    swept.sweep.jnr_port_db = cfg.jammer_map.jnr_db;
    swept.sweep.loading = 'fixed';
    swept.geometry.pairs = [cfg.geometry.signal, probes(k, :)];
    s = bench_sweep(swept, {}, {model}, 'preview', 0, []);
    i = find(map.theta_deg == probes(k, 1));
    j = find(map.phi_deg == probes(k, 2));
    same = same && max(abs(A.gap_nojam_mer(i, j, :) - s.arrays(1).gap_nojam_mer(1, 1, :))) < 1e-9 && ...
           max(abs(A.mer_db(i, j, :) - s.arrays(1).mer_db(1, 1, :))) < 1e-9;
end
halfway = mean(model.theta_deg(11:12));          % with its upper neighbour used too: steering takes the lower
cuts = {[model.theta_deg(12), 0, halfway, 90], [90, 10, 90, 10], [halfway, 40, 60, 200; model.theta_deg(12), 40, 60, 0]};
for k = 1:numel(cuts)
    small = array_at_directions(combined, cuts{k});
    for direction = [cuts{k}(:, 1:2); cuts{k}(:, 3:4)].'
        same = same && isequal(steering(small, direction(1), direction(2)), steering(combined, direction(1), direction(2)));
    end
end
signal = cfg.geometry.signal;
[~, i_s] = min(abs(map.theta_deg - signal(1)));
[~, j_s] = min(abs(map.phi_deg - signal(2)));
[~, i_o] = min(abs(map.theta_deg - (180 - signal(1))));
[~, j_o] = min(abs(map.phi_deg - mod(signal(2) + 180, 360)));
flags = A.in_guard(i_s, j_s) && ~A.in_guard(i_o, j_o) && ...
        isequal(A.in_guard, map.angle_to_signal_deg <= A.guard_deg);
theta_map = repmat(map.theta_deg(:), 1, numel(map.phi_deg));
summary = bench_map_summary(theta_map, map.weights_sr, true(size(theta_map)), 'loss');
weighted = abs(summary.median - 90) < 1e-9 && summary.p90 == 150;
checks(end + 1) = check('P8 the jammer map: the sphere covered, the sweep''s preview, the guard flag, the weighting', ...
    covered && same && flags && weighted, sprintf(['%d x %d directions, %.6f sr; equal to the sweep at %d ' ...
    'directions: %d; guard %.1f deg, flags %d; theta''s weighted median %g, 90 %% point %g deg; %.1f s'], ...
    numel(map.theta_deg), numel(map.phi_deg), sum(map.weights_sr(:)), size(probes, 1), same, A.guard_deg, flags, ...
    summary.median, summary.p90, map.seconds));

% ── P11 ── the same array with 3 dB more gain in front and 10 dB less behind
GAIN_FRONT_DB = 3;
GAIN_BEHIND_DB = -10;
gain_db = GAIN_FRONT_DB * ones(1, numel(model.theta_deg));
gain_db(model.theta_deg > 90) = GAIN_BEHIND_DB;
changed = model;
changed.name = 'changed';
amplitude = 10 .^ (gain_db / 20);
changed.element_patterns = model.element_patterns .* reshape(amplitude, 1, []);
changed.sweep_patterns = model.sweep_patterns .* reshape(amplitude, 1, 1, []);
pair_cfg = cfg;
pair_cfg.arrays = [cfg.arrays(1), cfg.arrays(1)];
pair_cfg.jammer_map.step_deg = 30;
pair_cfg.loading.source = 'rule';
divided = bench_jammer_map(pair_cfg, {}, {model, changed}, []);
pair_cfg.power.reference = 'isotropic';
real_map = bench_jammer_map(pair_cfg, {}, {model, changed}, []);
blind = max(max(max(abs(divided.arrays(1).mer_db - divided.arrays(2).mer_db)))) < 1e-6;
[A, B] = deal(real_map.arrays(1), real_map.arrays(2));
behind = real_map.theta_deg(:) > 90;
levels = abs(B.snr_port_db - A.snr_port_db - GAIN_FRONT_DB) < 1e-9 && ...
         max(max(abs(B.jnr_port_db(behind, :) - A.jnr_port_db(behind, :) - GAIN_BEHIND_DB))) < 1e-9 && ...
         max(max(abs(B.jnr_port_db(~behind, :) - A.jnr_port_db(~behind, :) - GAIN_FRONT_DB))) < 1e-9;
seen = max(max(abs(B.nojam_mer_db - A.nojam_mer_db - GAIN_FRONT_DB))) < 1e-6 && ...
       abs(10 * log10(B.loading / A.loading) - GAIN_FRONT_DB) < 1e-9;
probe = [120, 210];
[i, j] = deal(find(real_map.theta_deg == probe(1)), find(real_map.phi_deg == probe(2)));
gain = @(d) 10 * log10(mean(abs(steering(changed, d(1), d(2))) .^ 2));
swept = pair_cfg;
swept.power.reference = 'port';                 % by hand: the levels at the ports
swept.arrays = cfg.arrays(1);
swept.sweep.snr_port_db = pair_cfg.jammer_map.snr_db + gain(signal);
swept.sweep.jnr_port_db = pair_cfg.jammer_map.jnr_db + gain(probe);
swept.sweep.loading = 'fixed';
swept.loading.source = 'value';
swept.loading.value = B.loading;
swept.geometry.pairs = [signal, probe];
s = bench_sweep(swept, {}, {changed}, 'preview', 0, []);
by_hand = max(abs(B.mer_db(i, j, :) - s.arrays(1).mer_db(1, 1, :)));
plain_gain = B.mer_db(i, j, end) - A.mer_db(i, j, end);
checks(end + 1) = check('P11 the jammer map: element gain counts at an isotropic antenna, is divided out per port', ...
    blind && levels && seen && by_hand < 1e-9, sprintf(['+3 dB in front, -10 dB behind: per-port maps equal %d; ' ...
    'isotropic: levels %d, no-jammer MER and loading +3 dB %d, the sweep at the levels by hand within %.1e dB, plain ' ...
    'beam %+.1f dB with the jammer behind'], blind, levels, seen, by_hand, plain_gain));

% ── P12 ── single run and sweep: the two references, and an array 6 dB weaker
WEAKER_DB = 6;
SNR_DB = 12;                                     % at the isotropic antenna; the ports get the gains on top
JNR_DB = 25;
short_run = [steady_cw, {'run.seeds', base.run.seeds(1), 'hardware.build_seeds', base.hardware.build_seeds(1), ...
             'methods.max_sinr_loading.source', 'rule', 'methods.max_sinr_loading.value', [], 'sweep.loading', 'rule'}];
gain = [element_gain_dbi(model, pair(1:2)), element_gain_dbi(model, pair(3:4))];
at_isotropic = case_config(path, [short_run, {'power.reference', 'isotropic', 'power.snr_port_db', SNR_DB, ...
    'power.jnr_port_db', JNR_DB, 'methods.max_sinr_loading.snr_top_db', SNR_DB, 'sweep.snr_port_db', SNR_DB, ...
    'sweep.jnr_port_db', JNR_DB}]);
at_port = case_config(path, [short_run, {'power.reference', 'port', 'power.snr_port_db', SNR_DB + gain(1), ...
    'power.jnr_port_db', JNR_DB + gain(2), 'methods.max_sinr_loading.snr_top_db', SNR_DB + gain(1), ...
    'sweep.snr_port_db', SNR_DB + gain(1), 'sweep.jnr_port_db', JNR_DB + gain(2)}]);
largest = @(a, b) max(abs(a(:) - b(:)));
runs = {bench_single(at_isotropic, {}, model, 0, []), bench_single(at_port, {}, model, 0, [])};
sweeps = {bench_sweep(at_isotropic, {}, {model}, 'preview', 0, []), bench_sweep(at_port, {}, {model}, 'preview', 0, [])};
run_apart = max([largest(runs{1}.mer_db, runs{2}.mer_db), largest(runs{1}.sinr_db, runs{2}.sinr_db), ...
                 largest(sweeps{1}.arrays.mer_db, sweeps{2}.arrays.mer_db)]);
loading_apart = max(abs([runs{1}.loading / runs{2}.loading, ...
                         sweeps{1}.arrays.loading / sweeps{2}.arrays.loading, ...
                         runs{1}.loading / sweeps{1}.arrays.loading] - 1));
checks(end + 1) = check('P12 isotropic levels = per-port levels higher by the mean element gains, loading included', ...
    run_apart < 1e-6 && loading_apart < 1e-9 && abs(gain(1)) > 1, sprintf(['SNR %g, JNR %g dB isotropic against ' ...
    '%.2f, %.2f per port: every packet and the sweep within %.1e dB; L = %.4g, within %.1e'], SNR_DB, JNR_DB, ...
    [SNR_DB, JNR_DB] + gain, run_apart, runs{1}.loading, loading_apart));

weaker = model;
weaker.element_patterns = model.element_patterns * 10 ^ (-WEAKER_DB / 20);
weaker.sweep_patterns = model.sweep_patterns * 10 ^ (-WEAKER_DB / 20);
weak_runs = {bench_single(at_isotropic, {}, weaker, 0, []), bench_single(at_port, {}, weaker, 0, [])};
port_apart = max([largest(weak_runs{2}.mer_db, runs{2}.mer_db), largest(weak_runs{2}.sinr_db, runs{2}.sinr_db), ...
                  largest(weak_runs{2}.nojam_sinr_db, runs{2}.nojam_sinr_db)]);
fall_db = runs{1}.nojam_sinr_db - weak_runs{1}.nojam_sinr_db;
checks(end + 1) = check('P13 every element 6 dB weaker: nothing per port, 6 dB of no-jammer SINR at an isotropic antenna', ...
    port_apart < 1e-6 && abs(fall_db - WEAKER_DB) < 1e-6, sprintf(['per port: within %.1e dB at every packet; ' ...
    'isotropic: the no-jammer SINR falls %.6f dB'], port_apart, fall_db));

% ── P14 ── the output SNR by hand, on ideal hardware: port SNR + 10 log10 N, or incoming SNR + array gain.
% By hand it is over the whole channel; the score is per used subcarrier, where the signal's power sits:
% higher by 10 log10(FFT size / used subcarriers), 0.90 dB for Wi-Fi 20.
EXPECTED = struct('irregular_array_4', [6.9, 15.9, 29.0, 29.0], 'patchs_with_monopoles', [-0.3, 7.5, 27.8, 20.6]);
TOLERANCE_DB = 0.1;                              % the expected values are rounded to 0.1
ideal = {'hardware.phase_rms_deg', 0, 'hardware.gain_rms_db', 0, 'hardware.pattern_noise_db', [], ...
         'hardware.build_seeds', [], 'geometry.signal.theta_deg', 30, 'geometry.signal.phi_deg', 0, ...
         'geometry.pairs', [], 'sweep.jnr_port_db', 20};
LEVELS = {'port', 20; 'isotropic', 13.1};
found = {};
worst = 0;
for k = 1:numel(example_configs)
    measured = zeros(1, 4);
    for r = 1:size(LEVELS, 1)
        cfg = case_config(example_configs{k}, [steady_cw, ideal, {'power.reference', LEVELS{r, 1}, ...
            'sweep.snr_port_db', LEVELS{r, 2}}]);
        array = array_load(cfg.arrays(1), cfg.carrier_hz);
        s = bench_sweep(cfg, {}, {array}, 'preview', 0, []);
        ofdm = ofdm_numerology(cfg.link);
        measured(2 + r) = s.arrays.nojam_sinr_db - 10 * log10(ofdm.fft_size / numel(ofdm.used_bins));
    end
    profile = array_profile(array, 30, 0);
    measured(1:2) = [profile.element_gain_dbi, profile.array_gain_dbi];
    worst = max(worst, max(abs(measured - EXPECTED.(array.name))));
    found{end + 1} = sprintf('%s: element %.2f, array %.2f dBi, output SNR over the channel %.2f (port 20), %.2f (isotropic 13.1) dB', ...
        array.name, measured); %#ok<AGROW>
end
checks(end + 1) = check('P14 the gains and the no-jammer output SNR of both arrays are the hand calculation''s', ...
    worst < TOLERANCE_DB, sprintf('%s; at most %.2f dB off', strjoin(found, '; '), worst));

% ── P9 ──
settings = struct('band_hz', [-30e6, 30e6], 'period_samples', 540, 'start_sample', 123.4, 'start_phase_rad', 1);
fs = base.link.sample_rate_hz;
index = -700:4999;
[whole, inside, frequency] = chirp_waveform(index, settings, fs);
parts = [chirp_waveform(index(1:2345), settings, fs), chirp_waveform(index(2346:end), settings, fs)];
steady = inside(1:end - 1) & inside(2:end);
turned = angle(whole(2:end) .* conj(whole(1:end - 1))) * fs / (2 * pi);          % between two samples
middle = (frequency(1:end - 1) + frequency(2:end)) / 2;
waveform_ok = isequal(whole, parts) && max(abs(turned(steady) - middle(steady))) < 1 && ...
              all(abs(abs(whole(inside)) - 1) < 1e-12) && ~any(whole(~inside)) && abs(mean(inside) - 1 / 3) < 0.01;
% The scorer from samples against the scorer from lines: the same CW tone.
cfg = case_config(path, [steady_cw, {'power.snr_port_db', 20, 'power.jnr_port_db', 40}]);
link = link_timeline(cfg, model, combined, pair, seed);
scorer = score_prepare(combined, link);
weights = [plain_beam(steering(model, pair(1), pair(2))), oracle_weights(link.scenario, combined, true)];
tone_hz = cfg.jammer.spec_hz;
tone = sqrt(link.scenario.jammer_power) * band_steering(combined, pair(3), pair(4), tone_hz) ...
       .* exp(1i * (2 * pi * tone_hz / fs * (0:link.packet_samples - 1) + 0.7));
all_on = true(1, link.packet_samples);
from_lines = score_packet(weights, scorer, all_on);
from_samples = score_packet(weights, scorer, all_on, tone);
scorer_gap = max(abs(from_lines.mer_db - from_samples.mer_db));
% The methods against the typical chirp, and the oracle against a slow one.
cfg = case_config(path, [chirp, {'power.snr_port_db', 20, 'power.jnr_port_db', 40}]);
run = bench_run(cfg, model, combined, pair, seed, loading);
scored = cfg.run.settle_packets + 1:cfg.run.n_steps;
loss = median(run.mer_db(scored, 3) - run.mer_db(scored, 1:2), 1);
cfg = case_config(path, [chirp, {'power.snr_port_db', 20, 'power.jnr_port_db', 40, 'jammer.chirp_period_us', 1000}]);
run = bench_run(cfg, model, combined, pair, seed, loading);
slow = min(min(median(run.mer_db(scored, 3) - run.mer_db(scored, [1, 2, 4]), 1)));
checks(end + 1) = check('P9 the chirp jammer: its waveform, its score, gap MVDR within 0.5 dB of the oracle', ...
    waveform_ok && scorer_gap < 1e-9 && loss(1) < 0.5 && all(loss > -0.05) && slow > -0.05, sprintf(...
    ['waveform %d; scorers differ by %.1e dB; 20 MHz in 9 us at JNR 40: loss gap MVDR %.2f, max SINR %.2f dB; ' ...
     'in 1 ms: every method at least %.2f dB below the oracle'], waveform_ok, scorer_gap, loss, slow));

% ── P10 ──
kinds = {steady_cw, {'jammer.spectrum', 'partial_band', 'jammer.cw_offset_mhz', [], 'jammer.band_mhz', [-2.5, 2.5]}, ...
         [steady_cw, {'jammer.period_us', 8, 'jammer.duty', 0.5, 'jammer.phase_us', 0}]};
level_error = zeros(1, numel(kinds));
for k = 1:numel(kinds)
    cfg = case_config(path, [kinds{k}, {'power.snr_port_db', 20, 'power.jnr_port_db', 20}]);
    link = link_timeline(cfg, model, model, pair, seed);       % ideal hardware: the port JNR is exact at the carrier
    energy = 0;
    n_on = 0;
    for n = 1:20
        step = link.next();
        energy = energy + sum(mean(abs(step.jammer) .^ 2, 1));
        n_on = n_on + nnz([step.gap_mask, step.packet_mask]);
    end
    level_error(k) = abs(10 * log10(energy / n_on) - 20);
end
cfg = case_config(path, [chirp, {'power.snr_port_db', 20, 'power.jnr_port_db', 20}]);
off = cfg;
off.jammer.window_samples = [1e9, Inf];
with_jammer = link_timeline(cfg, model, combined, pair, seed);
without = link_timeline(off, model, combined, pair, seed);
left_over = 0;
for n = 1:3
    step = with_jammer.next();
    clean = without.next();
    left_over = max(left_over, max(max(abs(step.buffer - step.jammer - clean.buffer))));
end
stream = RandStream('mt19937ar', 'Seed', 1);
noise = (randn(stream, 1, 2e5) + 1i * randn(stream, 1, 2e5)) / sqrt(2);
picture = spectrogram_db(noise, fs, 'coarse');
noise_db = 10 * log10(mean(10 .^ (picture.db(:) / 10)));
picture = spectrogram_db(10 * exp(1i * 2 * pi * 5e6 / fs * (0:4999)), fs, 'fine');
[tone_db, row] = max(picture.db(:, 600));
tone_ok = picture.frequency_mhz(row) == 5 && abs(tone_db - 20 - 10 * log10(32 / 1.5)) < 0.1;
[picture, span] = jammer_preview(cfg);
[~, ridge] = max(picture.db, [], 1);
rise = diff(picture.frequency_mhz(ridge));
climbing = rise > -5;                                           % not where a sweep starts again
slope = sum(rise(climbing)) / (sum(climbing) * diff(picture.time_us(1:2)));
checks(end + 1) = check('P10 the spectrograms: the jammer''s part at its JNR, its frequency and its sweep', ...
    all(level_error < 0.2) && left_over < 1e-10 && abs(noise_db) < 0.1 && tone_ok && ...
    abs(slope / (20 / 9) - 1) < 0.05 && span.n_steps == 1, sprintf(['JNR off by at most %.2f dB; without the jammer ' ...
    '%.0e off; noise at %.2f dB; tone %d; the preview climbs %.2f MHz per us'], max(level_error), left_over, noise_db, ...
    tone_ok, slope));
end

function [measured_db, predicted_db, cfg] = demodulated_mer(config_path, jammer_keys)
% The pooled MER of the scored packets through gap MVDR's weights: from the
% demodulated packets, and as the scorer predicts it. SNR 20, JNR 20.
cfg = case_config(config_path, [jammer_keys, {'power.snr_port_db', 20, 'power.jnr_port_db', 20}]);
model = array_load(cfg.arrays(1), cfg.carrier_hz);
pair = cfg.geometry.pairs(1, :);
seed = cfg.run.seeds(1);
truth = hardware_build(model, cfg.hardware, cfg.hardware.build_seeds(1));
loading = bench_loading(cfg, model, array_profile(model, pair(1), pair(2)), cfg.loading.snr_top_db);
run = bench_run(cfg, model, truth, pair, seed, loading);
scored = cfg.run.settle_packets + 1:cfg.run.n_steps;
link = link_timeline(cfg, model, truth, pair, seed);           % the same seed: the same samples
ofdm = link.ofdm;
signal_response = band_steering(truth, pair(1), pair(2), ofdm.used_bins(:).' * ofdm.subcarrier_spacing_hz);
measured = zeros(numel(scored), 1);
for k = 1:cfg.run.n_steps
    step = link.next();
    if k <= cfg.run.settle_packets
        continue
    end
    w = run.weights(:, k, 1);
    output = w' * step.buffer(:, link.gap_samples + 1:end);
    known = sqrt(link.scenario.signal_power) * (w' * signal_response);
    equalised = ofdm_demodulate(output, ofdm, known);
    measured(k - cfg.run.settle_packets) = mean(abs(equalised(:) - step.data_symbols(:)) .^ 2);
end
measured_db = -10 * log10(mean(measured));
predicted_db = -10 * log10(mean(10 .^ (-run.mer_db(scored, 1) / 10)));
end

function c = check(name, ok, detail)
c = struct('name', name, 'ok', logical(ok), 'detail', detail);
end
