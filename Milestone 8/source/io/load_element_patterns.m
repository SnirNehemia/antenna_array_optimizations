function [patterns, theta_deg, phi_deg, info] = load_element_patterns(files, component_name)
% ══════════════════════════════════════════════════════════════════
% LOAD_ELEMENT_PATTERNS
% One polarization component of a set of CST element exports, stacked into
% one complex cube in sqrt(realized gain) units.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [patterns, theta_deg, phi_deg, info] = LOAD_ELEMENT_PATTERNS(folder, component_name)
%   [patterns, theta_deg, phi_deg, info] = LOAD_ELEMENT_PATTERNS(listing, component_name)
%
%   ONE FILE PER ELEMENT, either all .txt (CST far-field export) or all .ffs
%   (far-field source), ordered by the element index in brackets in the
%   name ('..._[12].ffs'), not alphabetically.
%
%   POLARIZATION. Only the named component is loaded; there is no default
%   (patch arrays export Copol / Cross, dipoles Theta / Phi). An .ffs file
%   holds E_theta and E_phi only, so Copol and Cross are formed here as
%   Ludwig-3 components referenced to x:
%       Copol = E_theta cos(phi) - E_phi sin(phi)
%       Cross = E_theta sin(phi) + E_phi cos(phi)
%
%   UNITS: SQRT(REALIZED GAIN). An isotropic, lossless, matched element has
%   |e| = 1 in every direction:
%       |e|^2 = G = 4 pi r^2 |E|^2 / (2 eta0 P_in) = (2 pi / eta0) |E|^2 / P_in
%   P_in is the stimulated power: read from each .ffs header; for V/m .txt
%   exports, which do not record it, CST's default 0.5 W is assumed and
%   info.warnings says so. Gain-unit .txt exports are already sqrt(gain)
%   (parse_cst_txt) and are not rescaled.
%
%   Inputs:
%       folder / listing : a folder path, or a dir() listing of the files
%                          (the sweep loader passes one frequency's files).
%       component_name   : 'Copol' | 'Cross' | 'Theta' | 'Phi' (case-insensitive).
%
%   Outputs:
%       patterns  : (n_elements x n_theta x n_phi) complex. Units: sqrt(realized gain).
%       theta_deg : (n_theta x 1). Units: degrees.
%       phi_deg   : (n_phi x 1).   Units: degrees.
%       info      : struct with fields
%           format        : 'txt' | 'ffs'.
%           element_index : (n_elements x 1) the bracketed indices, ascending.
%           frequency_hz  : the .ffs header frequency, NaN for .txt.
%           position_m    : (n_elements x 3) each .ffs file's phase reference,
%                           (1 x 3) NaN for .txt.
%           warnings      : {cell} of text (the assumed input power).

% ────────────────────────── CONSTANTS ─────────────────────────────

FREE_SPACE_IMPEDANCE_OHM = 376.730313;
CST_DEFAULT_INPUT_POWER_W = 0.5;      % assumed for V/m .txt exports

% ────────────────────────── LIST THE FILES ────────────────────────

if nargin < 2 || isempty(component_name)
    error('load_element_patterns:Component', ['The polarization component is required ' ...
          '(Copol / Cross for patch arrays, Theta / Phi for dipoles); there is no default.']);
end
if ischar(files) || isstring(files)
    folder = char(files);
    if ~exist(folder, 'dir')
        error('load_element_patterns:NoFolder', 'Array folder not found: %s', folder);
    end
    ffs = dir(fullfile(folder, '*.ffs'));
    txt = dir(fullfile(folder, '*.txt'));
    if ~isempty(ffs) && ~isempty(txt)
        error('load_element_patterns:Mixed', ['%s holds both .txt and .ffs files. Keep one ' ...
              'format per folder.'], folder);
    end
    files = [ffs; txt];
    if isempty(files)
        error('load_element_patterns:NoFiles', 'No .txt or .ffs element files in %s', folder);
    end
end
[~, ~, extension] = fileparts(files(1).name);
format = lower(extension(2:end));
element_index = zeros(numel(files), 1);
for n = 1:numel(files)
    [~, ~, this_extension] = fileparts(files(n).name);
    if ~strcmpi(this_extension, extension)
        error('load_element_patterns:Mixed', 'Mixed file formats: %s and %s.', ...
              files(1).name, files(n).name);
    end
    token = regexp(files(n).name, '\[(\d+)\]', 'tokens', 'once');
    if isempty(token)
        error('load_element_patterns:NoIndex', ['No [index] in the file name %s; CST names ' ...
              'each element''s export with its port number in brackets.'], files(n).name);
    end
    element_index(n) = str2double(token{1});
end
[element_index, order] = sort(element_index);
files = files(order);
if any(diff(element_index) == 0)
    error('load_element_patterns:Duplicate', ['Two files for one element index in %s ' ...
          '(a frequency sweep?). Put one frequency per folder, or load it as a sweep.'], ...
          files(1).folder);
end

% ────────────────────────── READ AND STACK ────────────────────────

info = struct('format', format, 'element_index', element_index, 'frequency_hz', NaN, ...
              'position_m', NaN(1, 3), 'power_is_assumed', false, 'warnings', {{}});
switch format
    case 'ffs'
        input_power_w = zeros(numel(files), 1);
        for n = 1:numel(files)
            source = parse_cst_ffs(fullfile(files(n).folder, files(n).name));
            if n == 1
                theta_deg = source.theta_deg;
                phi_deg = source.phi_deg;
                patterns = zeros(numel(files), numel(theta_deg), numel(phi_deg));
                info.frequency_hz = source.frequency_hz;
                info.position_m = zeros(numel(files), 3);
            else
                require_same_grid(source.theta_deg, source.phi_deg, theta_deg, phi_deg, files(n).name);
                if abs(source.frequency_hz - info.frequency_hz) > 1e-9 * info.frequency_hz
                    error('load_element_patterns:Frequency', ['The .ffs files in %s are at ' ...
                          'different frequencies.'], files(1).folder);
                end
            end
            phi_row = phi_deg.';                       % (1 x n_phi), broadcasts over theta
            switch lower(component_name)
                case 'copol'
                    component = source.e_theta .* cosd(phi_row) - source.e_phi .* sind(phi_row);
                case 'cross'
                    component = source.e_theta .* sind(phi_row) + source.e_phi .* cosd(phi_row);
                case 'theta'
                    component = source.e_theta;
                case 'phi'
                    component = source.e_phi;
                otherwise
                    error('load_element_patterns:Component', ['Unknown component ''%s''. An ' ...
                          '.ffs file gives Copol and Cross (Ludwig-3, x reference), Theta, Phi.'], ...
                          component_name);
            end
            patterns(n, :, :) = component;
            input_power_w(n) = source.stimulated_w;
            info.position_m(n, :) = source.position_m;
        end
    case 'txt'
        for n = 1:numel(files)
            pattern = parse_cst_txt(fullfile(files(n).folder, files(n).name));
            component = pick_component(pattern.components, component_name, files(n).name);
            if n == 1
                theta_deg = pattern.theta_deg;
                phi_deg = pattern.phi_deg;
                field_units = pattern.field_units;
                patterns = zeros(numel(files), numel(theta_deg), numel(phi_deg));
            else
                require_same_grid(pattern.theta_deg, pattern.phi_deg, theta_deg, phi_deg, files(n).name);
                if ~strcmp(pattern.field_units, field_units)
                    error('load_element_patterns:Units', ['%s mixes field (V/m) and gain ' ...
                          'exports.'], files(1).folder);
                end
            end
            patterns(n, :, :) = component;
        end
        if strcmp(field_units, 'sqrt_gain')
            return;                                    % already sqrt(realized gain)
        end
        input_power_w = CST_DEFAULT_INPUT_POWER_W * ones(numel(files), 1);
        info.power_is_assumed = true;
        info.warnings{end + 1} = sprintf(['%s: converted to realized gain assuming %.1f W ' ...
            'stimulated power per port (CST''s default); .txt field exports do not record it. ' ...
            'Export .ffs files to use the documented power.'], files(1).folder, ...
            CST_DEFAULT_INPUT_POWER_W);
    otherwise
        error('load_element_patterns:Format', 'Unknown export format .%s', format);
end

% One factor per element, sqrt(2 pi / (eta0 P_in)), broadcast over the grid.
patterns = patterns .* sqrt(2 * pi ./ (FREE_SPACE_IMPEDANCE_OHM * input_power_w(:)));
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function component = pick_component(components, component_name, file_name)
names = fieldnames(components);
for i = 1:numel(names)
    if strcmpi(names{i}, component_name)
        component = components.(names{i});
        return;
    end
end
error('load_element_patterns:Component', 'Component ''%s'' is not in %s. Available: %s.', ...
      component_name, file_name, strjoin(names, ', '));
end

function require_same_grid(theta, phi, theta_reference, phi_reference, file_name)
if ~isequal(theta(:), theta_reference(:)) || ~isequal(phi(:), phi_reference(:))
    error('load_element_patterns:Grid', '%s is on a different angle grid from the first file.', ...
          file_name);
end
end
