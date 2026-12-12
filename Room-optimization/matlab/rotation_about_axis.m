function rotation = rotation_about_axis(axis_unit, angle_rad)
% ══════════════════════════════════════════════════════════════════
% ROTATION_ABOUT_AXIS
% Rotation by an angle about a unit axis (right-hand rule).
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   rotation = ROTATION_ABOUT_AXIS(axis_unit, angle_rad)
%
%   Rodrigues: R = cos(a) I + sin(a) [k]x + (1 - cos(a)) k k'.
%
%   Inputs:
%       axis_unit : (3 x 1) unit rotation axis. Units: none.
%       angle_rad : rotation angle. Units: radians.
%
%   Outputs:
%       rotation : (3 x 3) proper rotation matrix.

axis_unit = axis_unit(:) / norm(axis_unit);
cross_matrix = [0, -axis_unit(3), axis_unit(2);
                axis_unit(3), 0, -axis_unit(1);
                -axis_unit(2), axis_unit(1), 0];
rotation = cos(angle_rad) * eye(3) + sin(angle_rad) * cross_matrix ...
         + (1 - cos(angle_rad)) * (axis_unit * axis_unit.');
end
