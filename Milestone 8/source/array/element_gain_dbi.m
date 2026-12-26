function gain_dbi = element_gain_dbi(model, direction_deg)
% ══════════════════════════════════════════════════════════════════
% ELEMENT_GAIN_DBI
% The elements' mean realized gain toward one direction: what separates a
% level per element port from the level an isotropic antenna receives.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   gain_dbi = ELEMENT_GAIN_DBI(model, direction_deg)
%
%       G = 10 log10( mean_n |e_n|^2 ),   level per port = isotropic level + G.
%
%   The gain is that of the polarization component read from the exports, at
%   the carrier, from the clean model (no calibration errors).
%
%   Inputs:
%       model         : struct from array_load.
%       direction_deg : (1 x 2) [theta, phi]. Units: degrees.
%
%   Outputs:
%       gain_dbi : -Inf where no element receives anything. Units: dBi.

element_power = abs(steering(model, direction_deg(1), direction_deg(2))) .^ 2;
gain_dbi = 10 * log10(mean(element_power));
end
