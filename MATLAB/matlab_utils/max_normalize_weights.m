function weights_norm = max_normalize_weights(weights_complex)
% MAX_NORMALIZE_WEIGHTS  Scale complex weights so the largest amplitude is 1.
%
%   weights_norm = MAX_NORMALIZE_WEIGHTS(weights_complex)
%
%   Divides every weight by the largest |w_n|, a positive real number, so the
%   phases are unchanged and the array pattern shape is unchanged. Companion of
%   power_normalize_weights (sum |w_n|^2 = 1).
%
%   Inputs:
%       weights_complex : (N x 1) complex. Units: dimensionless.
%
%   Outputs:
%       weights_norm : (N x 1) complex, max(|weights_norm|) = 1.
%
%   Errors:
%       max_normalize_weights:AllZero when every weight is zero (no scale exists).
%
%   Part of: Antenna Array Pattern Optimization Tool.

max_amplitude = max(abs(weights_complex(:)));
if max_amplitude <= 0
    error('max_normalize_weights:AllZero', ...
        'Cannot normalize: every weight amplitude is zero.');
end
weights_norm = weights_complex(:) / max_amplitude;
end
