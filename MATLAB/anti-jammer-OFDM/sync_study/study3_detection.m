function out = study3_detection(design, context, job)
% ══════════════════════════════════════════════════════════════════
% STUDY3_DETECTION
% [SYNC] Packet ends found in max SINR's output, against the true ones.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out = STUDY3_DETECTION(design, context, job)
%
%   Max SINR runs on detect_chunk chunks from a random start time. After each
%   chunk the detector looks at the last detect_window_chunks chunks of
%   output, and its finds in the last chunk but one are kept, so every
%   moment is judged once, with a chunk of look-ahead.
%
%   Outputs:
%       out : job plus found (m x 3: chunk, matched, error in samples; the
%             error is to the nearest true end, > 0: found late) and
%             truth (t x 2: the chunk of each true end, found or not).

random = RandStream('mt19937ar', 'Seed', design.start_seed_offset + job.index);
n = design.settle_packets + design.scored_packets;
crop = floor(rand(random) * 2080);
stream = sync_stream(design, context, job, n + 1, struct('crop', crop, 'pause', []));
chunk = design.detect_chunk;
H = design.detect_window_chunks;
[~, first, power] = max_sinr_chunks(stream.samples, chunk, stream.model, stream.params.max_sinr);
true_ends = stream.true_ends;
found = zeros(0, 3);
truth = zeros(0, 2);
for c = H:numel(first)
    window_first = first(c - H + 1);
    ends = detect_packet_ends(power(window_first:first(c) + chunk - 1), design.detector) + window_first - 1;
    zone = [first(c - 1), first(c) - 1];
    ends = ends(ends >= zone(1) & ends <= zone(2));
    here = true_ends(true_ends >= zone(1) & true_ends <= zone(2));
    taken = false(size(here));
    for e = ends
        [distance, i] = min(abs(true_ends - e));
        found(end + 1, :) = [c - 1, distance <= design.match_samples, e - true_ends(i)]; %#ok<AGROW>
    end
    for i = 1:numel(here)                                 % a find just across the zone's edge counts
        taken(i) = any(abs(ends - here(i)) <= design.match_samples) || near_edge(here(i), power, first, chunk, H, c, design);
    end
    truth = [truth; (c - 1) * ones(numel(here), 1), taken(:)]; %#ok<AGROW>
end
out = job;
out.found = found;
out.truth = truth;
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function yes = near_edge(true_end, power, first, chunk, H, c, design)
% A true end close to the zone's edge whose find fell in the next or the last zone.
yes = false;
for other = [c - 1, c + 1]
    if other < H || other > numel(first)
        continue
    end
    from = first(other - H + 1);
    ends = detect_packet_ends(power(from:first(other) + chunk - 1), design.detector) + from - 1;
    ends = ends(ends >= first(other - 1) & ends <= first(other) - 1);
    yes = yes || any(abs(ends - true_end) <= design.match_samples);
end
end
