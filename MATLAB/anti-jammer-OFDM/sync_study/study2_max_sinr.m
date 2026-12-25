function out = study2_max_sinr(design, context, job)
% ══════════════════════════════════════════════════════════════════
% STUDY2_MAX_SINR
% [SYNC] Max SINR without packet timing: fixed-length chunks from a random
% start time, the jammer on from the first sample.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out = STUDY2_MAX_SINR(design, context, job)
%
%   A chunk's weights are scored on the packet the chunk overlaps most. The
%   run is settled at the first chunk from which the loss stays within
%   settle_margin_db of the run's final loss (the median over its second
%   half) for settle_hold_chunks chunks.
%
%   Outputs:
%       out : job plus, per chunk length (1 x 3), loss_db (second half, mean),
%             first_loss_db (chunk 1), settle_chunks (NaN: never), settle_us;
%             and synced_loss_db (one call per packet, right buffers).

US = 20;
random = RandStream('mt19937ar', 'Seed', design.start_seed_offset + job.index);
n = design.settle_packets + design.scored_packets;
crop = floor(rand(random) * 2080);
stream = sync_stream(design, context, job, n + 1, struct('crop', crop, 'pause', []));
params = stream.params.max_sinr;
n_lengths = numel(design.chunk_us);
out = job;
out.loss_db = nan(1, n_lengths);
out.first_loss_db = nan(1, n_lengths);
out.settle_chunks = nan(1, n_lengths);
for i = 1:n_lengths
    chunk = design.chunk_us(i) * US;
    [weights, first] = max_sinr_chunks(stream.samples, chunk, stream.model, params);
    n_chunks = numel(first);
    mer = zeros(n_chunks, 1);
    oracle = zeros(n_chunks, 1);
    for c = 1:n_chunks
        overlap = min(stream.packet_last, first(c) + chunk - 1) - max(stream.packet_first, first(c)) + 1;
        [~, k] = max(overlap);                            % NaN (a cut packet) is skipped by max
        [mer(c), oracle(c)] = sync_score(stream, k, weights(:, c));
    end
    half = floor(n_chunks / 2) + 1:n_chunks;
    out.loss_db(i) = sync_mean_loss(mer(half), oracle(half));
    loss = oracle - mer;
    out.first_loss_db(i) = loss(1);
    good = loss <= median(loss(half)) + design.settle_margin_db;
    run_length = filter(ones(design.settle_hold_chunks, 1), 1, double(good));
    held = find(run_length == design.settle_hold_chunks, 1);
    if ~isempty(held)
        out.settle_chunks(i) = held - design.settle_hold_chunks + 1;
    end
end
out.settle_us = out.settle_chunks .* design.chunk_us;

state = max_sinr_init(stream.model, params);
known = find(~isnan(stream.packet_last) & stream.packet_last >= stream.step_samples);
mer = zeros(numel(known), 1);
oracle = zeros(numel(known), 1);
for i = 1:numel(known)
    last = stream.packet_last(known(i));
    [w, state] = max_sinr_step(state, stream.samples(:, last - stream.step_samples + 1:last), stream.model, params);
    [mer(i), oracle(i)] = sync_score(stream, known(i), w);
end
half = floor(numel(known) / 2) + 1:numel(known);
out.synced_loss_db = sync_mean_loss(mer(half), oracle(half));
end
