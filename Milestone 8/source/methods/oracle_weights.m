function weights = oracle_weights(scenario, truth, jammer_on)
% ══════════════════════════════════════════════════════════════════
% ORACLE_WEIGHTS
% The best single weight vector there is, computed from the truth: the
% upper bound every method is measured against. The bench's, never a
% method's.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   weights = ORACLE_WEIGHTS(scenario, truth, jammer_on)
%
%       R = sigma^2 I + sum_lines P_line t_j(f_line) t_j(f_line)'   (jammer on)
%       R = sigma^2 I                                               (jammer off)
%       w = R^-1 t_s / (t_s' R^-1 t_s)
%   with t the TRUE (hardware) steering: t_s toward the signal at the
%   carrier, t_j toward the jammer at each of its spectral lines. It knows
%   the jammer's direction, spectrum and power and the hardware's errors
%   exactly, and holds no signal in R: no method can beat it with one weight
%   vector over the band.
%
%   Inputs:
%       scenario  : link.scenario from link_timeline (truth).
%       truth     : the hardware (hardware_build).
%       jammer_on : true for the jammer-on optimum, false for jammer-off.
%
%   Outputs:
%       weights : (n_el x 1) complex, w' t_s = 1.

signal_centre = band_steering(truth, scenario.signal_theta_deg, scenario.signal_phi_deg, 0);
covariance = scenario.noise_power * eye(truth.n_elements);
if jammer_on
    lines = band_steering(truth, scenario.jammer_theta_deg, scenario.jammer_phi_deg, scenario.jammer_line_hz);
    covariance = covariance + (lines .* scenario.jammer_line_power) * lines';
end
weights = covariance \ signal_centre;
weights = weights / conj(signal_centre' * weights);
if ~all(isfinite(weights))
    error('oracle_weights:NonFinite', 'The oracle weights are not finite.');
end
end
