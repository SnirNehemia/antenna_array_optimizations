function [gamma_active, reflected, is_off] = scan_active_reflection(S, weights_complex)
% SCAN_ACTIVE_REFLECTION  Active (scan) reflection coefficient of every port.
%
%   [gamma_active, reflected, is_off] = SCAN_ACTIVE_REFLECTION(S, weights_complex)
%
%   With every port driven at once by incident waves w, the wave coming back
%   out of port n is b_n = sum_m S_nm w_m (mutual coupling included), and
%       Gamma_active,n = b_n / w_n                       (guide section 2.A)
%   Gamma_active,n is undefined for an undriven port (w_n = 0): it is NaN
%   there, and is_off marks it; b_n is still returned for such ports (power
%   coupled into their loads).
%
%   ASSUMPTION A0: w are the incident power waves at the reference plane of S,
%   from sources matched to Z0 (docs/Optimizer/scan_parameters_equations.md).
%
%   Inputs:
%       S               : (N x N) complex S-matrix at one frequency, element order.
%       weights_complex : (N x 1) complex incident waves. Units: sqrt(W) up to a common scale.
%
%   Outputs:
%       gamma_active : (N x 1) complex; NaN where w_n = 0.
%       reflected    : (N x 1) complex b = S w.
%       is_off       : (N x 1) logical, w_n == 0.
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work, WP5).

weights_complex = weights_complex(:);
if size(S, 1) ~= size(S, 2) || size(S, 1) ~= numel(weights_complex)
    error('scan_active_reflection:Size', ...
        'S is %d x %d but there are %d weights.', size(S, 1), size(S, 2), numel(weights_complex));
end
reflected    = S * weights_complex;
is_off       = weights_complex == 0;
gamma_active = NaN(numel(weights_complex), 1, 'like', 1i);
gamma_active(~is_off) = reflected(~is_off) ./ weights_complex(~is_off);
end
