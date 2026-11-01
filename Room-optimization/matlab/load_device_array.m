function array = load_device_array(array_folder, component_name)
% ══════════════════════════════════════════════════════════════════
% LOAD_DEVICE_ARRAY
% One device array: its CST element patterns in one polarization.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   array = LOAD_DEVICE_ARRAY(array_folder, component_name)
%
%   A thin wrapper around antijam_clear/load_array (used unmodified), which
%   parses the .txt or .ffs exports and converts them to sqrt(realized gain):
%   an isotropic, lossless, matched element has |e| = 1 everywhere. With the
%   channel normalised so an isotropic antenna receives unit mean power, a
%   "reference SNR" is the SNR an isotropic antenna would see, and each
%   element's real gain raises or lowers it.
%
%   THE COMPONENT is the array's dominant polarization, which the AP is
%   assumed to radiate in (user decision; TR 38.901 Step 11 scalar option).
%   It is measured, not assumed -- checks/inspect_arrays.m:
%       spacing0.6        -> 'Cross' (89% of the power; CST's .txt 'Copol' is the weak one)
%       irregular_array_4 -> 'Copol' (92%)
%   No default is supplied (CLAUDE.md rule 4).
%
%   The patterns share one CST phase origin, so each element's pattern already
%   holds its position phase exp(j 2 pi r.d / lambda): the array response to a
%   plane wave from r is the pattern column itself (TR 38.901 Eq. 7.5-22).
%
%   Inputs:
%       array_folder   : folder of CST exports, one file per element.
%       component_name : 'Copol' | 'Cross' | 'Theta' | 'Phi'. Required.
%
%   Outputs:
%       array : struct with fields
%           name             : folder name.
%           component_name   : the loaded component.
%           element_patterns : (n_elements x n_theta x n_phi) complex. Units: sqrt(realized gain).
%           theta_deg        : (n_theta x 1). Units: degrees.
%           phi_deg          : (n_phi x 1). Units: degrees.
%           n_elements       : number of elements.

if nargin < 2 || isempty(component_name)
    error('load_device_array:MissingComponent', ...
          'component_name is required: the array''s dominant polarization (see checks/inspect_arrays.m).');
end

[element_patterns, theta_deg, phi_deg] = load_array(array_folder, component_name);
% fileparts would read 'spacing0.6' as name 'spacing0' plus extension '.6'.
[~, name, extension] = fileparts(array_folder);
name = [name, extension];

array = struct( ...
    'name',             name, ...
    'component_name',   component_name, ...
    'element_patterns', element_patterns, ...
    'theta_deg',        theta_deg(:), ...
    'phi_deg',          phi_deg(:), ...
    'n_elements',       size(element_patterns, 1));
end
