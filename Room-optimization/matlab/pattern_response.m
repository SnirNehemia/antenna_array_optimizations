function response = pattern_response(array, local_direction)
% ══════════════════════════════════════════════════════════════════
% PATTERN_RESPONSE
% Every element's complex response to plane waves from arbitrary directions.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   response = PATTERN_RESPONSE(array, local_direction)
%
%   CDL rays arrive from anywhere, not on the 1-degree CST grid, so the pattern
%   is interpolated bilinearly in (theta, phi), with phi wrapping at 360 deg.
%   Snapping to the nearest grid point instead would cost up to ~9 deg of phase
%   at the edge of a 35 cm aperture; interpolating between neighbours whose
%   phases differ by that much is accurate to a fraction of a degree.
%
%   On a grid direction this returns the grid value (gate G3), i.e. the same
%   vector antijam_clear/steering_vector returns there.
%
%   Inputs:
%       array           : struct from load_device_array.
%       local_direction : (n_directions x 3) unit vectors in the ARRAY's local
%                         frame (see device_orientation). Units: none.
%
%   Outputs:
%       response : (n_elements x n_directions) complex. Units: sqrt(realized gain).

% Grid steps must be uniform within this. Units: degrees.
GRID_TOLERANCE_DEG = 1e-6;

theta_grid = array.theta_deg;
phi_grid = array.phi_deg;
theta_step = theta_grid(2) - theta_grid(1);
phi_step = phi_grid(2) - phi_grid(1);
n_theta = numel(theta_grid);
n_phi = numel(phi_grid);
if any(abs(diff(theta_grid) - theta_step) > GRID_TOLERANCE_DEG) || ...
   any(abs(diff(phi_grid) - phi_step) > GRID_TOLERANCE_DEG) || ...
   abs(theta_grid(1)) > GRID_TOLERANCE_DEG || abs(theta_grid(end) - 180) > GRID_TOLERANCE_DEG || ...
   abs(phi_grid(1)) > GRID_TOLERANCE_DEG || abs(n_phi * phi_step - 360) > GRID_TOLERANCE_DEG
    error('pattern_response:Grid', ...
          'Expected a uniform grid with theta 0..180 and phi 0..360-step; %s does not have one.', ...
          array.name);
end

% ────────────────────────── DIRECTION TO GRID COORDINATES ─────────

z_component = max(-1, min(1, local_direction(:, 3)));
theta_deg = acosd(z_component);
phi_deg = mod(atan2d(local_direction(:, 2), local_direction(:, 1)), 360);

theta_position = theta_deg / theta_step;                    % 0-based, fractional
theta_low = min(floor(theta_position), n_theta - 2);
theta_fraction = theta_position - theta_low;

phi_position = phi_deg / phi_step;
phi_low = mod(floor(phi_position), n_phi);
phi_fraction = phi_position - floor(phi_position);
phi_high = mod(phi_low + 1, n_phi);

% ────────────────────────── BILINEAR INTERPOLATION ────────────────

patterns = reshape(array.element_patterns, array.n_elements, n_theta * n_phi);
% Column-major (theta fastest): grid point (i, j), 0-based -> column i + j * n_theta + 1.
corner_00 = patterns(:, theta_low     + phi_low  * n_theta + 1);
corner_10 = patterns(:, theta_low + 1 + phi_low  * n_theta + 1);
corner_01 = patterns(:, theta_low     + phi_high * n_theta + 1);
corner_11 = patterns(:, theta_low + 1 + phi_high * n_theta + 1);

weight_theta = theta_fraction.';
weight_phi = phi_fraction.';
response = (1 - weight_theta) .* (1 - weight_phi) .* corner_00 ...
         + weight_theta       .* (1 - weight_phi) .* corner_10 ...
         + (1 - weight_theta) .* weight_phi       .* corner_01 ...
         + weight_theta       .* weight_phi       .* corner_11;
end
