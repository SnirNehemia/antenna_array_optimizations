function vector = steering(model, theta_deg, phi_deg)
% ══════════════════════════════════════════════════════════════════
% STEERING
% The array's response to one direction at the carrier: every element's
% field there, as one column.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   vector = STEERING(model, theta_deg, phi_deg)
%
%   CONVENTION. The array output is y = w' x, and a source from direction u
%   contributes e(u) s to x. So the gain toward u is w' e(u). Every weight in
%   the bench follows this; a w.' e would mirror every pattern.
%
%   NO NORMALISATION: the vector carries the element patterns' true
%   magnitudes, so a direction the elements barely see gives a short vector.
%
%   NEAREST GRID POINT: the direction is snapped to the CST grid (1 deg in the
%   examples), never interpolated. The error, at most half a grid step, is a
%   real part of the steering mismatch the loading absorbs.
%
%   Inputs:
%       model     : struct from array_load (or a hardware_build truth).
%       theta_deg : elevation. Units: degrees.
%       phi_deg   : azimuth. Units: degrees.
%
%   Outputs:
%       vector : (n_elements x 1) complex. Units: sqrt(realized gain).

theta_index = nearest_index(model.theta_deg, theta_deg);
phi_index = nearest_index(model.phi_deg, phi_deg);
vector = model.element_patterns(:, theta_index, phi_index);
vector = vector(:);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function index = nearest_index(grid_deg, target_deg)
[~, index] = min(abs(grid_deg(:) - target_deg));
end
