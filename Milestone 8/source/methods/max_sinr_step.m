function [weights, state, info] = max_sinr_step(state, buffer, model, params) %#ok<INUSL>
% ══════════════════════════════════════════════════════════════════
% MAX_SINR_STEP
% Max SINR (loaded MVDR on everything received): one packet's weights.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [weights, state, info] = MAX_SINR_STEP(state, buffer, model, params)
%
%   THE METHOD. Every received sample, signal included, goes into
%       R <- lambda R + (1 - lambda) X X' / n            (the whole buffer)
%       w  = (R + L sigma^2 I)^-1 e_s / (e_s' (R + L sigma^2 I)^-1 e_s)
%   with sigma^2 the noise floor of R and e_s the model's steering toward
%   the signal at the carrier. w' e_s = 1: distortionless toward e_s.
%
%   WHY THE LOADING. The signal is inside R. Where the true steering differs
%   from e_s (calibration error), the solve treats the signal as
%   interference and cancels part of it, more the stronger the signal. The
%   loading L limits that; too much loading also limits the null on the
%   jammer. loading_rule picks L from the expected calibration error and the
%   highest SNR expected.
%
%   INFORMATION: the buffer and the model only.
%
%   Inputs:
%       state  : from max_sinr_init or the previous step.
%       buffer : (n_el x n) the samples since the end of the previous packet.
%       model  : struct from array_load (unused: e_s is in the state).
%       params : as max_sinr_init.
%
%   Outputs:
%       weights : (n_el x 1) complex, w' e_s = 1.
%       state   : updated.
%       info    : struct with fields loading (L used), noise_floor (sigma^2).

state.covariance = covariance_update(state.covariance, buffer, params.lambda);
[weights, floor_power] = loaded_mvdr(state.covariance, state.steering, params.loading);
info = struct('loading', params.loading, 'noise_floor', floor_power);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function [weights, floor_power] = loaded_mvdr(covariance, steering_vector, loading)
floor_power = noise_floor(covariance);
loaded = covariance + loading * floor_power * eye(size(covariance, 1));
whitened = loaded \ steering_vector;
normalisation = steering_vector' * whitened;
if ~(abs(normalisation) > 0)
    error('max_sinr_step:Degenerate', 'e_s'' R^-1 e_s is zero: the array does not see the signal direction.');
end
weights = whitened / conj(normalisation);
if ~all(isfinite(weights)) || abs(weights' * steering_vector - 1) > 1e-9
    error('max_sinr_step:Weights', 'Max SINR gave non-finite or unnormalised weights.');
end
end
