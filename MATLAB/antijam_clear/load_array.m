function [element_patterns, theta_deg, phi_deg] = load_array(array_folder, component_name)
% ══════════════════════════════════════════════════════════════════
% LOAD_ARRAY
% Load one polarization component of a CST element-pattern folder.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
%   [element_patterns, theta_deg, phi_deg] = LOAD_ARRAY(array_folder, component_name)
%
%   Parses every CST .txt export in array_folder (via matlab_utils), or every
%   .ffs far-field source file (via load_ffs_array), and stacks
%   ONE polarization component into a single complex cube. That cube is the only
%   description of the antenna the rest of this folder ever uses: every question
%   any function asks -- "what does element n do in direction (theta, phi)?" --
%   is answered by indexing it.
%
%   These are measured CST patterns, not an analytic exp(1i*k*d*sin(theta))
%   model. The elements are neither identical nor isotropic, and that is the
%   whole point: the results are statements about this hardware.
%
%   POLARIZATION. Only one component is loaded. The arrays here use two export
%   conventions -- the patch arrays carry Copol/Cross, the dipole and monopole
%   arrays carry Theta/Phi -- so there is no correct default and none is
%   supplied (CLAUDE.md rule 4). The caller names the component on a visible
%   line.
%
%   UNITS: REALIZED GAIN. CST exports the far field at r = 1 m for the power
%   fed into each port, so the raw numbers depend on that power and on the
%   export. They are converted here, once, to the square root of realized gain:
%
%       |e|^2 = G = 4 pi r^2 |E|^2 / (2 eta0 P_in) = (2 pi / eta0) |E|^2 / P_in
%
%   An isotropic, lossless, matched element then has |e| = 1 in every
%   direction, and a source quoted at "S dB over noise" is S dB over noise AS
%   AN ISOTROPIC ANTENNA WOULD RECEIVE IT; each element's real gain in that
%   direction and polarization raises or lowers it. P_in is the stimulated
%   power: read from each .ffs file; gain-unit .txt exports (Abs(Grlz)) are
%   already sqrt(realized gain) from parse_cst_file and are not rescaled; for
%   the V/m .txt exports, which do not record
%   it, CST's default 0.5 W is assumed and a warning says so.
%
%   [FUTURE] Two-component ("total") operation is a documented extension, not a
%   hidden option: call this twice and carry a second cube. Each source then has
%   TWO steering vectors instead of one, and every downstream formula gains a
%   sum over components -- see steering_vector for the exact shape change.
%
%   Inputs:
%       array_folder   : path to a folder of CST export .txt files, one per
%                        element (e.g. 'data/Monopoles').
%       component_name : polarization component to load, matched
%                        case-insensitively against the components present in
%                        the export. 'Copol' | 'Cross' | 'Theta' | 'Phi'.
%
%   Outputs:
%       element_patterns : (n_elements x n_theta x n_phi) complex far field.
%                          Units: sqrt(realized gain), dimensionless.
%       theta_deg        : (n_theta x 1) elevation grid. Units: degrees.
%       phi_deg          : (n_phi x 1)   azimuth grid.   Units: degrees.

% ────────────────────────── CONSTANTS ─────────────────────────────

% Free-space wave impedance. Units: ohm.
FREE_SPACE_IMPEDANCE_OHM = 376.730313;

% CST's default stimulated power per port, assumed for .txt exports, which
% do not record it. The .ffs files state theirs and agree (0.5 W each).
CST_DEFAULT_INPUT_POWER_W = 0.5;

% ────────────────────────── PARSE ─────────────────────────────────

if nargin < 2 || isempty(component_name)
    error('load_array:MissingComponent', ...
        ['Missing required argument ''component_name''. There is no correct ' ...
         'default: patch arrays export Copol/Cross, dipole and monopole ' ...
         'arrays export Theta/Phi. Name the component explicitly.']);
end
if ~exist(array_folder, 'dir')
    error('load_array:NoSuchFolder', 'Array folder not found: %s', array_folder);
end

% Two export formats. The far-field source files (.ffs) carry only E_theta and
% E_phi and have their own reader; see load_ffs_array. After this block both
% give the same cube, in V/m at 1 m, and each element's stimulated power.
if ~isempty(dir(fullfile(array_folder, '*.ffs')))
    [element_patterns, theta_deg, phi_deg, input_power_w] = ...
        load_ffs_array(array_folder, component_name);
else
    patterns = load_element_patterns(array_folder);

    % stack_component raises a descriptive error naming the available
    % components if component_name is not one of them.
    element_patterns = stack_component(patterns, component_name);
    theta_deg = patterns(1).theta_deg(:);
    phi_deg   = patterns(1).phi_deg(:);

    if strcmp(patterns(1).field_units, 'sqrt_gain')
        % Gain-unit export (Abs(Grlz)): parse_cst_file already returns
        % sqrt(realized gain), the target unit. No power to assume.
        % [2026-12-12, BUG-CST] Before this, these folders were scaled as if
        % V/m, on top of unrooted partial gains: every pattern was squared.
        return;
    end
    input_power_w = CST_DEFAULT_INPUT_POWER_W * ones(size(element_patterns, 1), 1);
    warning('load_array:AssumedInputPower', ...
        ['%s: normalized to realized gain ASSUMING %.1f W stimulated power per ' ...
         'port (CST''s default) -- .txt exports do not record it. Export .ffs ' ...
         'far-field source files instead to use the documented power and ' ...
         'remove this warning.'], array_folder, CST_DEFAULT_INPUT_POWER_W);
end

% ────────────────────────── TO REALIZED-GAIN UNITS ────────────────

% One factor per element, sqrt(2 pi / (eta0 P_in)), broadcast over the grid.
element_patterns = element_patterns .* ...
    sqrt(2 * pi ./ (FREE_SPACE_IMPEDANCE_OHM * input_power_w(:)));
end
