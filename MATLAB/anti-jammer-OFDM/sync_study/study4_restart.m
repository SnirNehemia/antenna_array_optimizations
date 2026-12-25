function out = study4_restart(design, context, job)
% ══════════════════════════════════════════════════════════════════
% STUDY4_RESTART
% [SYNC] Why the return after an interruption loses more: gap MVDR with
% PERFECT timing but no memory, started at the first packet back.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out = STUDY4_RESTART(design, context, job)
%
%   Pulsed jammers only (others return at once). The same samples as
%   study4_sequence. If this run loses as much, the timing is not the cause.
%
%   Outputs:
%       out : job plus loss_kept_db, loss_restart_db (memory kept through the
%             interruption, or not; packets 3 to 60 after the return).

out = job;
out.loss_kept_db = nan;
out.loss_restart_db = nan;
if ~strcmp(design.jammers{job.jammer}, 'pulsed')
    return
end
random = RandStream('mt19937ar', 'Seed', design.start_seed_offset + job.index);
crop = floor(rand(random) * 2080);
slip = floor(rand(random) * 2080);
half = design.sequence_packets;
n = 2 * half + design.pause_packets;
stream = sync_stream(design, context, job, n + 3, struct('crop', crop, 'pause', [half + 1, design.pause_packets, slip]));
kept = gap_mvdr_init(stream.model, stream.params.gap_mvdr);
restart = kept;
back = half + design.pause_packets + 1;
mer = nan(n, 2);
oracle = nan(n, 1);
previous = max(0, stream.packet_first(find(~isnan(stream.packet_first), 1)) - stream.gap_samples - 1);
for k = find(~isnan(stream.packet_last(1:n)))
    last = stream.packet_last(k);
    [w1, kept] = gap_mvdr_step(kept, stream.samples(:, previous + 1:last), stream.model, stream.params.gap_mvdr);
    w2 = w1;
    if k >= back
        own = stream.packet_first(k) - stream.gap_samples:last;
        [w2, restart] = gap_mvdr_step(restart, stream.samples(:, own), stream.model, stream.params.gap_mvdr);
    end
    previous = last;
    [mer(k, :), oracle(k)] = sync_score(stream, k, [w1, w2]);
end
rows = back + 2:n;
loss = sync_mean_loss(mer(rows, :), oracle(rows));
out.loss_kept_db = loss(1);
out.loss_restart_db = loss(2);
end
