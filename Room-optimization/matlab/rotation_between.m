function rotation = rotation_between(from_unit, to_unit)
% ══════════════════════════════════════════════════════════════════
% ROTATION_BETWEEN
% The smallest rotation that turns one direction into another.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   rotation = ROTATION_BETWEEN(from_unit, to_unit)
%
%   Rodrigues' formula about the axis from x to: with v = from x to,
%   s = |v|, c = from . to and [v]x the cross-product matrix,
%
%       R = I + [v]x + [v]x^2 * (1 - c) / s^2,      R * from = to.
%
%   Used to carry a CDL model's LOS direction onto the room's true AP
%   direction. A rotation, unlike adding offsets to zenith angles, keeps every
%   angle between paths intact and is well defined at the poles.
%
%   Inputs:
%       from_unit : (3 x 1) unit vector. Units: none.
%       to_unit   : (3 x 1) unit vector. Units: none.
%
%   Outputs:
%       rotation : (3 x 3) proper rotation matrix with rotation * from_unit = to_unit.

% Below this, from and to are treated as parallel or antiparallel.
PARALLEL_TOLERANCE = 1e-12;

from_unit = from_unit(:) / norm(from_unit);
to_unit = to_unit(:) / norm(to_unit);
axis_vector = cross(from_unit, to_unit);
sine = norm(axis_vector);
cosine = dot(from_unit, to_unit);

if sine < PARALLEL_TOLERANCE
    if cosine > 0
        rotation = eye(3);
    else
        % Antiparallel: half a turn about any axis perpendicular to from.
        [~, smallest] = min(abs(from_unit));
        helper = zeros(3, 1);
        helper(smallest) = 1;
        perpendicular = cross(from_unit, helper);
        rotation = rotation_about_axis(perpendicular / norm(perpendicular), pi);
    end
    return
end

cross_matrix = [0, -axis_vector(3), axis_vector(2);
                axis_vector(3), 0, -axis_vector(1);
                -axis_vector(2), axis_vector(1), 0];
rotation = eye(3) + cross_matrix + cross_matrix ^ 2 * (1 - cosine) / sine ^ 2;
end
