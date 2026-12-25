function out = study1_timing(design, context, job)
% ══════════════════════════════════════════════════════════════════
% STUDY1_TIMING
% [SYNC] Gap MVDR with its buffers cut at the wrong time: one case, every
% timing error.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out = STUDY1_TIMING(design, context, job)
%
%   TWO WAYS TO BE WRONG BY d (d > 0: late):
%     both  : the whole cut is shifted, buffer k = step k's samples + d. What a
%             receiver does whose packet ends are all d off: each buffer ends
%             where the next one starts.
%     start : only the start is shifted, the end is right.
%   Random offsets (uniform over the packet step, one per run) are of the
%   first kind: a receiver that knows the step but not where it is.
%   Each packet is received with the weights of its own buffer.
%
%   Outputs:
%       out : job plus variants (n x 3: min_idle_us, shifts the end too, d in us),
%             is_random (n x 1), loss_db (1 x n), suspicious, switched
%             (1 x n shares), max_sinr_loss_db (synced, for comparison).

US = 20;
random = RandStream('mt19937ar', 'Seed', design.start_seed_offset + job.index);
n = design.settle_packets + design.scored_packets;
stream = sync_stream(design, context, job, n + 2, struct('crop', 0, 'pause', []));   % one spare step each side
drawn_us = (floor(rand(random, 1, design.n_random_offsets) * stream.step_samples) - stream.step_samples / 2) / US;
variants = zeros(0, 3);
is_random = false(0, 1);
for idle = design.min_idle_us
    fixed = design.offset_us(:);
    rows = [fixed, ones(size(fixed)); drawn_us(:), ones(numel(drawn_us), 1); fixed, zeros(size(fixed))];
    variants = [variants; idle * ones(size(rows, 1), 1), rows(:, 2), rows(:, 1)]; %#ok<AGROW>
    is_random = [is_random; false(numel(fixed), 1); true(numel(drawn_us), 1); false(numel(fixed), 1)]; %#ok<AGROW>
end
m = size(variants, 1);
states = cell(1, m);
params = cell(1, m);
for v = 1:m
    params{v} = stream.params.gap_mvdr;
    params{v}.min_idle_samples = variants(v, 1) * US;
    states{v} = gap_mvdr_init(stream.model, params{v});
end
reference = max_sinr_init(stream.model, stream.params.max_sinr);
shift = round(variants(:, 3) * US);
mer = zeros(n, m + 1);
oracle = zeros(n, 1);
suspicious = false(n, m);
switched = false(n, m);
weights = complex(zeros(stream.model.n_elements, m + 1));
for k = 1:n
    first = k * stream.step_samples + 1;                  % packet k + 1: the first step is spare
    last = first + stream.step_samples - 1;
    for v = 1:m
        buffer = stream.samples(:, first + shift(v):last + shift(v) * variants(v, 2));
        [weights(:, v), states{v}, info] = gap_mvdr_step(states{v}, buffer, stream.model, params{v});
        suspicious(k, v) = info.suspicious;
        switched(k, v) = info.f1_switched;
    end
    [weights(:, m + 1), reference] = max_sinr_step(reference, stream.samples(:, first:last), stream.model, ...
                                                   stream.params.max_sinr);
    [mer(k, :), oracle(k)] = sync_score(stream, k + 1, weights);
end
scored = design.settle_packets + 1:n;
loss = sync_mean_loss(mer(scored, :), oracle(scored));
out = job;
out.variants = variants;
out.is_random = is_random;
out.loss_db = loss(1:m);
out.suspicious = mean(suspicious(scored, :), 1);
out.switched = mean(switched(scored, :), 1);
out.max_sinr_loss_db = loss(m + 1);
end
