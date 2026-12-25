function weights = oracle_weights(scenario, truth, jammer_on, jammer_samples)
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
%   weights = ORACLE_WEIGHTS(scenario, truth, true, jammer_samples)     % a chirp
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
%   A CHIRP is somewhere else in the channel in every packet, so its oracle is
%   the packet's own: R = sigma^2 I + J J' / P from the jammer samples J the
%   elements received in that packet. For a sweep much shorter than a packet
%   this is the sum over the lines; for a slower one it follows the sweep, so
%   it still bounds every method.
%
%   Inputs:
%       scenario  : link.scenario from link_timeline (truth).
%       truth     : the hardware (hardware_build).
%       jammer_on : true for the jammer-on optimum, false for jammer-off.
%       jammer_samples : a chirp's (n_el x P) samples in the packet
%                   (link.packet_jammer); [] or absent for the other jammers.
%
%   Outputs:
%       weights : (n_el x 1) complex, w' t_s = 1.

signal_centre = band_steering(truth, scenario.signal_theta_deg, scenario.signal_phi_deg, 0);
covariance = scenario.noise_power * eye(truth.n_elements);
if jammer_on && nargin > 3 && ~isempty(jammer_samples)
    covariance = covariance + jammer_samples * jammer_samples' / size(jammer_samples, 2);
elseif jammer_on
    lines = band_steering(truth, scenario.jammer_theta_deg, scenario.jammer_phi_deg, scenario.jammer_line_hz);
    covariance = covariance + (lines .* scenario.jammer_line_power) * lines';
end
weights = covariance \ signal_centre;
weights = weights / conj(signal_centre' * weights);
if ~all(isfinite(weights))
    error('oracle_weights:NonFinite', 'The oracle weights are not finite.');
end
end
