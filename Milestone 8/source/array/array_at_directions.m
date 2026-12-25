function model = array_at_directions(model, pairs)
% ══════════════════════════════════════════════════════════════════
% ARRAY_AT_DIRECTIONS
% The array on a small grid: only the directions some pairs use.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   model = ARRAY_AT_DIRECTIONS(model, pairs)
%
%   A run reads its hardware at its pair's signal and jammer directions
%   only, and a hardware build of the whole sphere takes seconds.
%   hardware_build on this smaller array gives the same errors at these
%   directions: they do not depend on the grid's other directions.
%
%   The rows and columns keep the grid's order, so that an angle halfway
%   between two of them goes to the same one as on the whole grid (steering
%   takes the first).
%
%   Inputs:
%       model : struct from array_load.
%       pairs : (P x 4) [theta_s, phi_s, theta_j, phi_j]. Units: degrees.
%
%   Outputs:
%       model : the same with theta_deg, phi_deg and the patterns at the
%               pairs' grid angles only (at least two of each).

rows = used_indices(model.theta_deg, pairs(:, [1, 3]));
columns = used_indices(model.phi_deg, pairs(:, [2, 4]));
model.theta_deg = model.theta_deg(rows);
model.phi_deg = model.phi_deg(columns);
model.element_patterns = model.element_patterns(:, rows, columns);
if strcmp(model.band, 'measured')
    model.sweep_patterns = model.sweep_patterns(:, :, rows, columns);
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function indices = used_indices(grid_deg, angles_deg)
% The grid's nearest index to each angle, sorted, each once.
[~, indices] = min(abs(grid_deg(:) - angles_deg(:).'), [], 1);
indices = unique(indices);
if numel(indices) == 1
    indices = [indices, indices];                % a dimension of one would be dropped from the patterns
end
end
