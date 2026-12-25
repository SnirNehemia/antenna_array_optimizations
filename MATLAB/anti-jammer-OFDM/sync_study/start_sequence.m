function segments = start_sequence(samples, design, model, params, late_samples)
% ══════════════════════════════════════════════════════════════════
% START_SEQUENCE
% [SYNC] Start with no packet timing: max SINR until a packet end shows in
% its output, then gap MVDR from one packet end to the next, and back to
% max SINR when no end comes. The two shipped methods, unchanged.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   segments = START_SEQUENCE(samples, design, model, params, late_samples)
%
%   A study's prototype, not a delivered feature.
%
%   SEARCH. Max SINR on detect_chunk chunks, from no memory. After each one the
%   detector looks at the output of the last detect_window_chunks chunks (fewer
%   at first). The latest end it finds starts TRACK.
%   TRACK. Gap MVDR from no memory. The samples after the last end go through
%   the last weights; the detector looks for the next end track_first after
%   the last one, then track_step further at a time. An end found closes the
%   buffer: gap MVDR gets the samples from end to end. None within
%   track_timeout: sync is lost, back to SEARCH from there.
%   LATE START. Each buffer starts late_samples after the end found, so that an
%   end found a little early leaves no packet in the buffer's head; the
%   configured minimum idle time must be shorter than the link's by as much.
%
%   INFORMATION: the samples, the array model, configured settings.
%
%   Inputs:
%       samples : (n_el x n) from the moment the receiver starts.
%       design  : struct from sync_design.
%       model, params : as the methods (params from bench_params).
%       late_samples : 0 or more.
%
%   Outputs:
%       segments : struct array: first, last (the samples received with these
%                  weights), weights, tracking (false: max SINR), known_at (the
%                  sample at which the weights could be computed).

n = size(samples, 2);
segments = struct('first', {}, 'last', {}, 'weights', {}, 'tracking', {}, 'known_at', {});
at = 1;                                            % the first sample not yet received
shortest = late_samples + params.gap_mvdr.min_idle_samples + params.gap_mvdr.block_samples;
while true
    % ── SEARCH ──
    state = max_sinr_init(model, params.max_sinr);
    history = zeros(1, 0);
    last_end = [];
    while isempty(last_end)
        columns = at:at + design.detect_chunk - 1;
        if columns(end) > n
            return
        end
        [weights, state] = max_sinr_step(state, samples(:, columns), model, params.max_sinr);
        segments(end + 1) = struct('first', at, 'last', columns(end), 'weights', weights, ...
                                   'tracking', false, 'known_at', columns(end)); %#ok<AGROW>
        history = [history, abs(weights' * samples(:, columns)) .^ 2]; %#ok<AGROW>
        history = history(max(1, end - design.detect_window_chunks * design.detect_chunk + 1):end);
        at = columns(end) + 1;
        ends = detect_packet_ends(history, design.detector);
        if ~isempty(ends)
            last_end = columns(end) - numel(history) + ends(end);
        end
    end
    % ── TRACK ──
    state = gap_mvdr_init(model, params.gap_mvdr);
    look = design.track_first;
    while look <= design.track_timeout
        to = last_end + look;
        if to > n
            return
        end
        if to < at                                 % received during the search: look at once
            look = look + design.track_step;
            continue
        end
        ends = detect_packet_ends(abs(weights' * samples(:, last_end + 1:to)) .^ 2, design.detector);
        ends = ends(ends > shortest);
        if isempty(ends)
            look = look + design.track_step;
            continue
        end
        next_end = last_end + ends(1);
        [weights, state] = gap_mvdr_step(state, samples(:, last_end + late_samples + 1:next_end), model, params.gap_mvdr);
        segments(end + 1) = struct('first', last_end + 1, 'last', next_end, 'weights', weights, ...
                                   'tracking', true, 'known_at', to); %#ok<AGROW>
        last_end = next_end;
        at = to + 1;
        look = design.track_first;
    end
    % ── LOST: what came meanwhile was received with the last weights ──
    covered = segments(end).last;
    at = max(at, last_end + design.track_timeout + 1);
    if at - 1 > covered
        segments(end + 1) = struct('first', covered + 1, 'last', at - 1, 'weights', weights, ...
                                   'tracking', false, 'known_at', at - 1); %#ok<AGROW>
    end
end
end
