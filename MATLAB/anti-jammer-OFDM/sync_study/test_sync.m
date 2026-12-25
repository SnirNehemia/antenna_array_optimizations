function test_sync()
% ══════════════════════════════════════════════════════════════════
% TEST_SYNC
% [SYNC] The study's plumbing against the shipped bench.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   T1  the stream with true packet times gives bench_run's own MER, packet by
%       packet, for gap MVDR, max SINR and the oracle (each jammer).
%   T2  a pause leaves the other samples untouched and moves the packets by the slip.
%   T3  detect_packet_ends finds known edges in synthetic power, and none in
%       noise alone.

design = sync_design();
context = sync_context(design);
jobs = sync_jobs(design, context);
for j = 1:3
    job = jobs(find([jobs.jammer] == j & [jobs.snr] == 20 & [jobs.jnr] == 20, 1));
    n = 12;
    stream = sync_stream(design, context, job, n, struct('crop', 0, 'pause', []));
    a = context.arrays(job.array);
    run = bench_run(stream.cfg, a.model, a.truths{job.build}, a.pairs(job.pair, :), ...
                    context.seeds(job.build), a.loading(job.pair));
    gap = gap_mvdr_init(stream.model, stream.params.gap_mvdr);
    ms = max_sinr_init(stream.model, stream.params.max_sinr);
    worst = 0;
    for k = 1:n
        last = stream.packet_last(k);
        buffer = stream.samples(:, last - stream.step_samples + 1:last);
        [w1, gap] = gap_mvdr_step(gap, buffer, stream.model, stream.params.gap_mvdr);
        [w2, ms] = max_sinr_step(ms, buffer, stream.model, stream.params.max_sinr);
        [mer, oracle] = sync_score(stream, k, [w1, w2]);
        worst = max(worst, max(abs([mer, oracle] - run.mer_db(k, 1:3))));
    end
    assert(worst < 1e-9, 'T1 %s: %g dB', design.jammers{j}, worst);
    fprintf('T1 %-8s same as bench_run to %.1e dB\n', design.jammers{j}, worst);
end

plain = sync_stream(design, context, job, 12, struct('crop', 0, 'pause', []));
cut = sync_stream(design, context, job, 12, struct('crop', 500, 'pause', [5, 3, 700]));
assert(isequal(cut.samples(:, 1:4 * 2080 - 500), plain.samples(:, 501:4 * 2080)), 'T2: before the pause');
assert(isequal(cut.samples(:, cut.packet_first(8):cut.packet_last(8)), ...
               plain.samples(:, plain.packet_first(8):plain.packet_last(8))), 'T2: after the pause');
assert(isequal(find(isnan(cut.packet_first)), [1, 5, 6, 7]) || isequal(find(isnan(cut.packet_first)), 5:7), 'T2: packets');
assert(cut.packet_first(8) == plain.packet_first(8) - 1200, 'T2: slip');
assert(isequal(cut.true_ends, [2080:2080:8320, (8:12) * 2080 - 700] - 500), 'T2: ends');
fprintf('T2 pause and slip\n');

if exist('detect_packet_ends', 'file')
    random = RandStream('mt19937ar', 'Seed', 1);
    noise = -log(rand(random, 1, 8320));                         % exponential, mean 1
    level = repmat([ones(1, 320), 20 * ones(1, 1760)], 1, 4);
    ends = detect_packet_ends(noise .* level, design.detector);
    assert(numel(ends) == 3 && all(abs(ends - [2080, 4160, 6240]) <= 3), 'T3: edges');
    assert(isempty(detect_packet_ends(noise, design.detector)), 'T3: noise');
    fprintf('T3 detector\n');
end
end
