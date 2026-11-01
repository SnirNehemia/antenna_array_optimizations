function [scan_manifold, scan_theta_deg, scan_phi_deg] = steering_scan_grid(array, scan_step_deg)
% ══════════════════════════════════════════════════════════════════
% STEERING_SCAN_GRID
% The beams a steering receiver can choose from: every direction on a grid.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   [scan_manifold, scan_theta_deg, scan_phi_deg] = STEERING_SCAN_GRID(array, scan_step_deg)
%
%   Subsamples the CST grid to scan_step_deg in theta and phi over the whole
%   sphere and returns the array response in each direction, read straight
%   from the patterns (no interpolation). A 2-degree step is finer than any
%   beam these arrays form (the narrowest is tens of degrees wide).
%
%   Inputs:
%       array         : struct from load_device_array.
%       scan_step_deg : scan spacing; a whole multiple of the CST grid step.
%                       Units: degrees.
%
%   Outputs:
%       scan_manifold  : (n_elements x n_directions) complex. Units: sqrt(realized gain).
%       scan_theta_deg : (1 x n_directions). Units: degrees.
%       scan_phi_deg   : (1 x n_directions). Units: degrees.

grid_step_deg = array.theta_deg(2) - array.theta_deg(1);
stride = round(scan_step_deg / grid_step_deg);
if stride < 1 || abs(stride * grid_step_deg - scan_step_deg) > 1e-9
    error('steering_scan_grid:Step', ...
          'scan_step_deg = %g is not a whole multiple of the %g-degree CST grid.', ...
          scan_step_deg, grid_step_deg);
end

theta_index = 1:stride:numel(array.theta_deg);
phi_index = 1:stride:numel(array.phi_deg);
subset = array.element_patterns(:, theta_index, phi_index);
scan_manifold = reshape(subset, array.n_elements, []);

[phi_grid, theta_grid] = meshgrid(array.phi_deg(phi_index), array.theta_deg(theta_index));
scan_theta_deg = theta_grid(:).';
scan_phi_deg = phi_grid(:).';
end
