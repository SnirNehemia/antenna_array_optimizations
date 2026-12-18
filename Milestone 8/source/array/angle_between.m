function angle_deg = angle_between(theta1_deg, phi1_deg, theta2_deg, phi2_deg)
% ══════════════════════════════════════════════════════════════════
% ANGLE_BETWEEN
% The angle on the sky between two directions given in (theta, phi).
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   angle_deg = ANGLE_BETWEEN(theta1_deg, phi1_deg, theta2_deg, phi2_deg)
%
%   The great-circle angle between the unit vectors
%   u = [sin(theta) cos(phi), sin(theta) sin(phi), cos(theta)], computed as
%   atan2(|u1 x u2|, u1 . u2), which stays accurate for small angles (acos of
%   the dot product does not). Compared with the guard sector to tell a
%   jammer inside the signal's main beam (interface #22).
%
%   Inputs:
%       theta1_deg, phi1_deg : first direction. Units: degrees.
%       theta2_deg, phi2_deg : second direction. Units: degrees.
%
%   Outputs:
%       angle_deg : in [0, 180]. Units: degrees.

u1 = [sind(theta1_deg) * cosd(phi1_deg), sind(theta1_deg) * sind(phi1_deg), cosd(theta1_deg)];
u2 = [sind(theta2_deg) * cosd(phi2_deg), sind(theta2_deg) * sind(phi2_deg), cosd(theta2_deg)];
angle_deg = atan2d(norm(cross(u1, u2)), dot(u1, u2));
end
