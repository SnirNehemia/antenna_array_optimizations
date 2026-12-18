function weights_fn = max_sinr_buffer(loading_factor, forgetting_lambda, gap_fn)
% ══════════════════════════════════════════════════════════════════
% MAX_SINR_BUFFER
% Max SINR whose covariance is taken from the whole buffer (gap + packet),
% as run_ofdm_closed_loop extra approach. [M8-PRE W2]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   weights_fn = MAX_SINR_BUFFER(loading_factor, forgetting_lambda, gap_fn)
%
%   The max SINR that agnostic_beamformer's fallback uses, run on its own:
%       R = lambda R + (1 - lambda) cov([gap, packet])   every packet
%       w = max_sinr_weights(R, model, loading_factor)
%   The buffer runs from the end of the previous packet to the end of this
%   one (plan section 3), so the receiver needs no packet start. With no gap
%   (gap_fn returns n_el x 0) it is E2's max SINR at this loading. The
%   buffer is cut exactly as agnostic_beamformer cuts it (whole 80-sample
%   blocks of the packet), so a fallback that fires on every packet gives
%   these weights to the last bit.
%
%   Inputs:
%       loading_factor    : the rule's L. Positive. Units: noise floor.
%       forgetting_lambda : covariance memory. In [0, 1).
%       gap_fn            : handle, gap_fn() -> (n_el x n_gap) samples.
%
%   Outputs:
%       weights_fn : handle, [weights, diagnostic] = weights_fn(array, ~, ~, samples);
%                    diagnostic = [n_gap samples, 0].

BLOCK = 80;               % as agnostic_beamformer
if ~(loading_factor > 0)
    error('max_sinr_buffer:BadLoading', 'loading_factor must be positive; got %g.', loading_factor);
end
if ~(forgetting_lambda >= 0 && forgetting_lambda < 1)
    error('max_sinr_buffer:BadLambda', 'forgetting_lambda must be in [0, 1); got %g.', forgetting_lambda);
end
if ~isa(gap_fn, 'function_handle')
    error('max_sinr_buffer:NoGap', 'gap_fn must be a function handle.');
end
covariance = [];
weights_fn = @step;       % [MATLAB] nested-function handle keeps the state

    function [weights, diagnostic] = step(array, ~, ~, samples)
        gap = gap_fn();
        if size(gap, 1) ~= size(samples, 1)
            error('max_sinr_buffer:GapShape', 'The gap must have %d rows.', size(samples, 1));
        end
        n_packet_blocks = floor(size(samples, 2) / BLOCK);
        stream = [gap, samples(:, 1:n_packet_blocks * BLOCK)];
        covariance = sample_covariance(covariance, stream, forgetting_lambda);
        weights = max_sinr_weights(covariance, array, loading_factor);
        if ~all(isfinite(weights))
            error('max_sinr_buffer:NonFiniteWeights', 'Max SINR gave non-finite weights.');
        end
        diagnostic = [size(gap, 2), 0];
    end
end
