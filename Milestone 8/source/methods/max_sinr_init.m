function state = max_sinr_init(model, params)
% ══════════════════════════════════════════════════════════════════
% MAX_SINR_INIT
% A max SINR beamformer with no memory yet.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   state = MAX_SINR_INIT(model, params)
%
%   See max_sinr_step for the method.
%
%   Inputs:
%       model  : struct from array_load (what the receiver knows).
%       params : struct with fields
%           signal  : [theta, phi], the direction listened to. Units: degrees.
%           lambda  : forgetting factor in [0, 1).
%           loading : diagonal loading L > 0. Units: noise floor.
%
%   Outputs:
%       state : struct with fields steering (n_el x 1, toward the signal),
%               covariance ([] until the first buffer).

if ~(isnumeric(params.signal) && numel(params.signal) == 2)
    error('max_sinr_init:Signal', 'params.signal must be [theta, phi] in degrees.');
end
if ~(params.lambda >= 0 && params.lambda < 1)
    error('max_sinr_init:Lambda', 'params.lambda must be in [0, 1); got %g.', params.lambda);
end
if ~(isscalar(params.loading) && isfinite(params.loading) && params.loading > 0)
    error('max_sinr_init:Loading', ['params.loading must be positive. Zero loading is no option: ' ...
          'the signal is inside the covariance, so an unloaded solve cancels it whenever the ' ...
          'steering is imperfect.']);
end
state = struct('steering', steering(model, params.signal(1), params.signal(2)), 'covariance', []);
end
