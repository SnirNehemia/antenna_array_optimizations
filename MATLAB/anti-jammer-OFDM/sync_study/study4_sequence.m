function out = study4_sequence(design, context, job)
% ══════════════════════════════════════════════════════════════════
% STUDY4_SEQUENCE
% [SYNC] The start-up sequence from a random start time, an interruption
% that destroys the timing, and gap MVDR with perfect timing beside it.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out = STUDY4_SEQUENCE(design, context, job)
%
%   Both of design.settings run on the same samples: the shipped minimum idle
%   time with buffers cut at the ends found, and a shorter one with a late start.
%
%   TWO PARTS: the start, and the return after the transmitter fell silent
%   for pause_packets packet steps and came back at a random time. In each:
%     RIGHT BUFFER: a gap MVDR buffer that starts where study 1 found no harm
%         (start_ok_us after a true packet end) and ends within match_samples of one.
%     LOCKED at the first packet of lock_hold_packets in a row with right buffers.
%     TIME TO LOCK: from the receiver's start (or the first packet back, less
%         its gap) until that packet's weights are known, in packet steps.
%     LOSS AFTER LOCK: every packet from there to the part's end, right buffer
%         or not, against gap MVDR as shipped with the true packet ends.
%   A packet is scored with the weights that received most of it.
%
%   Outputs:
%       out : job plus result (1 x 2 struct array, one per setting) with fields
%             (1 x 2, the start and the return) locked, lock_packets, loss_db,
%             synced_loss_db, search_loss_db (before lock), wrong_after_lock
%             (share of packets not on a right buffer), any_track_packets (time
%             to the first gap MVDR buffer, right or not), whole_loss_db and
%             whole_synced_loss_db (from packet pass.lock_packets on, locked or
%             not); and end_error (samples, every buffer end after lock),
%             fallbacks (returns to max SINR other than the interruption's).

US = 20;
random = RandStream('mt19937ar', 'Seed', design.start_seed_offset + job.index);
crop = floor(rand(random) * 2080);
slip = floor(rand(random) * 2080);
half = design.sequence_packets;
n = 2 * half + design.pause_packets;
stream = sync_stream(design, context, job, n + 3, struct('crop', crop, 'pause', [half + 1, design.pause_packets, slip]));
true_ends = stream.true_ends;

% ── the synced run ──
state = gap_mvdr_init(stream.model, stream.params.gap_mvdr);
synced = nan(n, 1);
oracle = nan(n, 1);
previous = max(0, stream.packet_first(find(~isnan(stream.packet_first), 1)) - stream.gap_samples - 1);
for k = find(~isnan(stream.packet_last(1:n)))
    last = stream.packet_last(k);
    [w, state] = gap_mvdr_step(state, stream.samples(:, previous + 1:last), stream.model, stream.params.gap_mvdr);
    previous = last;
    [synced(k), oracle(k)] = sync_score(stream, k, w);
end

% ── the sequence, both ways ──
back = stream.packet_first(half + design.pause_packets + 1) - stream.gap_samples;
parts = {1:half, half + design.pause_packets + 1:n};
clock_zero = [1, back];
out = job;
out.result = [];
for setting = design.settings
    params = stream.params;
    params.gap_mvdr.min_idle_samples = setting.min_idle_us * US;
    segments = start_sequence(stream.samples, design, stream.model, params, setting.late_us * US);
    out.result = [out.result, evaluate(segments, setting, design, stream, parts, clock_zero, true_ends, synced, oracle)];
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function result = evaluate(segments, setting, design, stream, parts, clock_zero, true_ends, synced, oracle)
US = 20;
n = numel(synced);
first = [segments.first];
last = [segments.last];
tracking = [segments.tracking];
known_at = [segments.known_at];
start_error = nearest_error(first - 1, true_ends) + setting.late_us * US;       % first is the end found + 1
end_error = nearest_error(last, true_ends);
right = tracking & start_error >= setting.start_ok_us(1) * US & start_error <= setting.start_ok_us(2) * US ...
        & abs(end_error) <= design.match_samples;
mine = nan(n, 1);
is_right = false(n, 1);
ready = nan(n, 1);
for k = find(~isnan(stream.packet_last(1:n)))
    overlap = min(last, stream.packet_last(k)) - max(first, stream.packet_first(k)) + 1;
    [covered, s] = max(overlap);
    if covered <= 0
        error('study4_sequence:Uncovered', 'Packet %d has no weights.', k);
    end
    mine(k) = sync_score(stream, k, segments(s).weights);
    is_right(k) = right(s);
    ready(k) = known_at(s);
end
result = struct();
for name = {'locked', 'lock_packets', 'loss_db', 'synced_loss_db', 'search_loss_db', 'wrong_after_lock', ...
            'any_track_packets', 'whole_loss_db', 'whole_synced_loss_db'}
    result.(name{1}) = nan(1, 2);
end
result.end_error = [];
for part = 1:2
    packets = parts{part}(~isnan(stream.packet_last(parts{part})));
    part_end = stream.packet_last(packets(end)) + design.match_samples;
    step = (known_at - clock_zero(part) + 1) / stream.step_samples;
    begun = tracking & last >= clock_zero(part) & last <= part_end;
    if any(begun)
        result.any_track_packets(part) = min(step(begun));
    end
    whole = packets(design.pass.lock_packets + 1:end);
    result.whole_loss_db(part) = sync_mean_loss(mine(whole), oracle(whole));
    result.whole_synced_loss_db(part) = sync_mean_loss(synced(whole), oracle(whole));
    run_length = filter(ones(1, design.lock_hold_packets), 1, double(is_right(packets).'));
    held = find(run_length == design.lock_hold_packets, 1);
    result.locked(part) = ~isempty(held);
    if isempty(held)
        continue
    end
    lock = held - design.lock_hold_packets + 1;
    result.lock_packets(part) = (ready(packets(lock)) - clock_zero(part) + 1) / stream.step_samples;
    after = packets(lock:end);
    before = packets(1:lock - 1);
    result.loss_db(part) = sync_mean_loss(mine(after), oracle(after));
    result.synced_loss_db(part) = sync_mean_loss(synced(after), oracle(after));
    if ~isempty(before)
        result.search_loss_db(part) = sync_mean_loss(mine(before), oracle(before));
    end
    result.wrong_after_lock(part) = mean(~is_right(after));
    in_part = tracking & last >= stream.packet_last(packets(lock)) - design.match_samples & last <= part_end;
    result.end_error = [result.end_error, end_error(in_part)];
end
before_pause = last <= stream.packet_last(parts{1}(end));
result.fallbacks = nnz(diff(tracking(before_pause)) == -1) + nnz(diff(tracking(first >= clock_zero(2) + design.track_timeout)) == -1);
end

function errors = nearest_error(times, true_ends)
% Each time minus the nearest true packet end. Units: samples.
[~, i] = min(abs(true_ends(:) - times(:).'), [], 1);
errors = times(:).' - true_ends(i);
end
