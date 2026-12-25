function [weights, first, power] = max_sinr_chunks(samples, chunk_samples, model, params)
% ══════════════════════════════════════════════════════════════════
% MAX_SINR_CHUNKS
% [SYNC] The shipped max SINR on fixed-length chunks, with no idea where
% the packets are.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   [weights, first, power] = MAX_SINR_CHUNKS(samples, chunk_samples, model, params)
%
%   Inputs:
%       samples       : (n_el x n) from the moment the receiver starts.
%       chunk_samples : samples per call.
%       model, params : as max_sinr_step.
%
%   Outputs:
%       weights : (n_el x n_chunks), chunk c's weights.
%       first   : (1 x n_chunks) each chunk's first sample.
%       power   : (1 x n_chunks chunk_samples) |w' x|^2, each chunk at its own weights.

n_chunks = floor(size(samples, 2) / chunk_samples);
weights = complex(zeros(size(samples, 1), n_chunks));
first = (0:n_chunks - 1) * chunk_samples + 1;
power = zeros(1, n_chunks * chunk_samples);
state = max_sinr_init(model, params);
for c = 1:n_chunks
    columns = first(c) + (0:chunk_samples - 1);
    [weights(:, c), state] = max_sinr_step(state, samples(:, columns), model, params);
    power(columns) = abs(weights(:, c)' * samples(:, columns)) .^ 2;
end
end
