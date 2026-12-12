function pattern = parse_cst_file(filepath)
% PARSE_CST_FILE  Parse a single CST Studio far-field ASCII export .txt file.
%
%   pattern = PARSE_CST_FILE(filepath)
%
%   Reads an 8-column whitespace-separated CST export, auto-detects the angular
%   grid resolution, and returns all field components reshaped into
%   (N_theta x N_phi) grids. Polarization components are detected generically
%   from the header's Abs(<name>)/Phase(<name>) column pairs (e.g.
%   Copol/Cross, or Theta/Phi), so this function supports any CST far-field
%   export basis without code changes.
%
%   For each detected component <name>, the complex field is built as:
%       complex(theta, phi) = A(<name>) * exp(1i * Phase(<name>) [rad])
%
%   TWO EXPORT KINDS, told apart by the total column's name:
%     - field export, total column Abs(E) [V/m]: A = Abs(<name>), a field
%       amplitude. CST's Abs(E) is the polarization-ellipse major axis.
%     - gain export, total column Abs(Grlz) / Abs(Gain) / Abs(Dir.): CST writes
%       the components as PARTIAL GAINS (power), Abs(total) = sum of Abs(<name>).
%       A = sqrt(Abs(<name>)), so the result is a field in sqrt(gain) units, and
%       E_abs = sqrt(Abs(total)). Before 2026-12-12 these were used unrooted,
%       which squared every pattern (notes.md, Known Issues #6).
%   Either way the total column is checked against the components (power sum
%   for gain, RMS or ellipse major axis for field) and a mismatch is an error,
%   so a dB-scaled or unknown export is refused rather than misread.
%
%   Inputs:
%       filepath : path to the CST far-field export .txt file.
%
%   Outputs:
%       pattern : struct with fields
%           theta_deg   (N_theta x 1)        elevation grid [deg]
%           phi_deg     (N_phi   x 1)        azimuth grid   [deg]
%           E_abs       (N_theta x N_phi)    magnitude-only total field
%                                             (Abs(E) or Abs(Grlz))
%           axial_ratio (N_theta x N_phi)    axial ratio [dimensionless]
%           field_units char: 'V/m' (field export) or 'sqrt_gain' (gain
%                       export, amplitudes rooted as above)
%           components  struct, one field per detected Abs(<name>)/
%                       Phase(<name>) pair, keyed by <name> exactly as
%                       written in the header (e.g. Copol, Cross, Theta,
%                       Phi). Each value is a struct with:
%                           abs     (N_theta x N_phi)  field magnitude A
%                           phase   (N_theta x N_phi)  phase [deg]
%                           complex (N_theta x N_phi)  abs .* exp(1i*phase_rad)
%
%   Ported from src/io/cst_parser.py:parse_cst_file.
%   Part of: Antenna Array Pattern Optimization Tool.

N_HEADER_LINES = 2;   % line 1: column labels, line 2: dash separator
% Total-column names (after makeValidName) of CST's gain-unit exports.
GAIN_TOTAL_NAMES  = {'Grlz', 'Gain', 'Dir_', 'Dir'};
FIELD_TOTAL_NAMES = {'E'};
% Total column vs components: worst allowed mismatch [dB] over the region within
% 20 dB of the peak. The exports print 4 significant digits (~0.002 dB); the
% repo's files agree to <= 0.009 dB.
CONSISTENCY_TOL_DB = 0.05;
N_DATA_COLUMNS = 8;
COL_THETA      = 1;
COL_PHI        = 2;

if ~isfile(filepath)
    error('parse_cst_file:FileNotFound', 'CST export file not found: %s', filepath);
end

% Read the header line (column labels) to identify column roles generically.
fid = fopen(filepath, 'r');
header_line = fgetl(fid);
fclose(fid);
header_info = parse_header_columns(header_line, COL_PHI);

% Load all numeric data, skipping the 2-line header.
% [PORT] Python np.loadtxt(skiprows=2) -> readmatrix(..., 'NumHeaderLines', 2).
raw_data = readmatrix(filepath, 'NumHeaderLines', N_HEADER_LINES);

if ndims(raw_data) ~= 2 || size(raw_data, 2) ~= N_DATA_COLUMNS %#ok<ISMAT>
    error('parse_cst_file:BadColumns', ...
        'Expected %d columns in ''%s'', got %d.', ...
        N_DATA_COLUMNS, filepath, size(raw_data, 2));
end

theta_deg_flat = raw_data(:, COL_THETA);
phi_deg_flat   = raw_data(:, COL_PHI);

[n_theta, n_phi] = detect_grid_shape(theta_deg_flat, phi_deg_flat);

% Sorted 1-D angle vectors from the unique values.
theta_deg = unique(theta_deg_flat);   % (N_theta x 1) ascending
phi_deg   = unique(phi_deg_flat);     % (N_phi   x 1) ascending

% Reshape flat columns into (N_theta x N_phi) grids.
% Theta is the fast (inner) axis in the file, so column-major reshape with
% N_theta first reproduces grid(theta, phi) directly.
% [PORT] Python flat.reshape(n_phi, n_theta).T == MATLAB reshape(flat, n_theta, n_phi).
e_abs_grid       = reshape(raw_data(:, header_info.e_abs_col),       n_theta, n_phi);
if any(strcmp(header_info.e_abs_name, GAIN_TOTAL_NAMES))
    field_units = 'sqrt_gain';
elseif any(strcmp(header_info.e_abs_name, FIELD_TOTAL_NAMES))
    field_units = 'V/m';
else
    error('parse_cst_file:UnknownTotal', ...
        ['Unknown total column ''Abs(%s)'' in ''%s''. Known: field Abs(E); gain ' ...
         'Abs(Grlz)/Abs(Gain)/Abs(Dir.). Its units decide whether the component ' ...
         'columns are fields or partial gains, so it cannot be guessed.'], ...
        header_info.e_abs_name, filepath);
end
axial_ratio_grid = reshape(raw_data(:, header_info.axial_ratio_col), n_theta, n_phi);

% Build the complex field for every detected polarization component.
% [PORT] phase_rad_grid = phase_deg_grid .* (pi / 180);
% [PORT] complex_grid   = abs_grid .* exp(1i .* phase_rad_grid);
components = struct();
comp_names = fieldnames(header_info.components);
raw_abs   = cell(numel(comp_names), 1);
raw_phase = cell(numel(comp_names), 1);
for i = 1:numel(comp_names)
    raw_abs{i}   = reshape(raw_data(:, header_info.components.(comp_names{i}).abs_col),   n_theta, n_phi);
    raw_phase{i} = reshape(raw_data(:, header_info.components.(comp_names{i}).phase_col), n_theta, n_phi);
end
check_total_consistency(e_abs_grid, raw_abs, raw_phase, field_units, CONSISTENCY_TOL_DB, filepath);
if strcmp(field_units, 'sqrt_gain')
    e_abs_grid = sqrt(e_abs_grid);
end
for i = 1:numel(comp_names)
    name = comp_names{i};
    abs_grid = raw_abs{i};
    if strcmp(field_units, 'sqrt_gain')
        abs_grid = sqrt(abs_grid);          % partial gain -> field amplitude
    end
    phase_deg_grid = raw_phase{i};
    phase_rad_grid = phase_deg_grid .* (pi / 180);
    complex_grid   = abs_grid .* exp(1i .* phase_rad_grid);
    components.(name) = struct( ...
        'abs',     abs_grid, ...
        'phase',   phase_deg_grid, ...
        'complex', complex_grid);
end

pattern = struct( ...
    'theta_deg',   theta_deg, ...
    'phi_deg',     phi_deg, ...
    'E_abs',       e_abs_grid, ...
    'axial_ratio', axial_ratio_grid, ...
    'field_units', field_units, ...
    'components',  components);
end


function check_total_consistency(total, comp_abs, comp_phase_deg, field_units, tol_db, filepath)
% Refuse a file whose total column does not follow from its components under
% the reading its header implies. Gain: total = sum of partial gains. Field:
% total = RMS sum, or the polarization-ellipse major axis (what CST writes for
% Abs(E)); either is accepted. Compared where total is within 20 dB of its peak.
if numel(comp_abs) ~= 2
    error('parse_cst_file:BadHeader', ...
        'Expected 2 polarization components in ''%s'', found %d.', filepath, numel(comp_abs));
end
if any(total(:) < 0) || any(comp_abs{1}(:) < 0) || any(comp_abs{2}(:) < 0)
    error('parse_cst_file:NegativeMagnitude', ...
        ['Negative magnitudes in ''%s'': the export looks dB-scaled. Export ' ...
         'linear values.'], filepath);
end
if strcmp(field_units, 'sqrt_gain')
    region = total >= 1e-2 * max(total(:));          % -20 dB in power
    mismatch_db = max(abs(10 * log10((comp_abs{1}(region) + comp_abs{2}(region)) ./ total(region))));
    reading = 'Abs(total) = sum of partial gains';
else
    region = total >= 1e-1 * max(total(:));          % -20 dB in field
    a = comp_abs{1} .* exp(1i * deg2rad(comp_phase_deg{1}));
    b = comp_abs{2} .* exp(1i * deg2rad(comp_phase_deg{2}));
    rms_total = sqrt(abs(a) .^ 2 + abs(b) .^ 2);
    major     = sqrt((abs(a) .^ 2 + abs(b) .^ 2 + abs(a .^ 2 + b .^ 2)) / 2);
    mismatch_db = min(max(abs(20 * log10(rms_total(region) ./ total(region)))), ...
                      max(abs(20 * log10(major(region)     ./ total(region)))));
    reading = 'Abs(E) = RMS sum or ellipse major axis of the components';
end
if mismatch_db > tol_db
    error('parse_cst_file:InconsistentTotal', ...
        ['''%s'': the total column does not match its components (%s): worst ' ...
         'mismatch %.3f dB > %.3f dB. The export units are not what the header ' ...
         'implies; check the CST export settings.'], filepath, reading, mismatch_db, tol_db);
end
end


function header_info = parse_header_columns(header_line, col_phi)
% Identify the role of each data column from the CST header line.
%
% Searches the header for Abs(<name>)/Phase(<name>) pairs (e.g.
% Abs(Copol)/Phase(Copol), or Abs(Theta)/Phase(Theta)) and the Ax.Ratio
% column. Columns 1 and 2 are always Theta and Phi. The first Abs(<name>)
% column with no matching Phase(<name>) is treated as the magnitude-only
% total-field column (Abs(E) or Abs(Grlz)).
%
% Returns a struct with fields:
%   e_abs_col       : 1-based column index of the magnitude-only total field.
%   axial_ratio_col : 1-based column index of Ax.Ratio.
%   components      : struct, one field per detected component name, each
%                      holding a struct with abs_col / phase_col indices.
%
% Ported from src/io/cst_parser.py:_parse_header_columns.
field_pattern = 'Abs\(([^)]*)\)|Phase\(([^)]*)\)|Ax\.Ratio';
matches = regexp(header_line, field_pattern, 'match');
tokens  = regexp(header_line, field_pattern, 'tokens');

abs_cols   = struct();   % name -> column index
phase_cols = struct();   % name -> column index
axial_ratio_col = [];

col_idx = col_phi + 1;  % field columns start right after Theta, Phi
for i = 1:numel(matches)
    if strcmp(matches{i}, 'Ax.Ratio')
        axial_ratio_col = col_idx;
    elseif startsWith(matches{i}, 'Abs(')
        name = matlab.lang.makeValidName(strtrim(tokens{i}{1}));
        if isfield(abs_cols, name)
            error('parse_cst_file:DuplicateColumn', ...
                'Duplicate ''Abs(%s)'' column in header: %s', name, header_line);
        end
        abs_cols.(name) = col_idx;
    else
        name = matlab.lang.makeValidName(strtrim(tokens{i}{1}));
        if isfield(phase_cols, name)
            error('parse_cst_file:DuplicateColumn', ...
                'Duplicate ''Phase(%s)'' column in header: %s', name, header_line);
        end
        phase_cols.(name) = col_idx;
    end
    col_idx = col_idx + 1;
end

% The magnitude-only total-field column is the Abs(...) entry with no
% matching Phase(...) entry (e.g. Abs(E), Abs(Grlz)).
abs_names   = fieldnames(abs_cols);
phase_names = fieldnames(phase_cols);
e_abs_names = setdiff(abs_names, phase_names);
if numel(e_abs_names) ~= 1
    error('parse_cst_file:BadHeader', ...
        ['Expected exactly one magnitude-only Abs(...) column (e.g. ''Abs(E)'' ' ...
         'or ''Abs(Grlz)''), found %d in header: %s'], numel(e_abs_names), header_line);
end
e_abs_col  = abs_cols.(e_abs_names{1});
e_abs_name = e_abs_names{1};
abs_cols  = rmfield(abs_cols, e_abs_names{1});

if isempty(axial_ratio_col)
    error('parse_cst_file:BadHeader', 'No ''Ax.Ratio'' column found in header: %s', header_line);
end

components = struct();
remaining_abs_names = fieldnames(abs_cols);
for i = 1:numel(remaining_abs_names)
    name = remaining_abs_names{i};
    if ~isfield(phase_cols, name)
        error('parse_cst_file:BadHeader', ...
            '''Abs(%s)'' column has no matching ''Phase(%s)'' column in header: %s', ...
            name, name, header_line);
    end
    components.(name) = struct('abs_col', abs_cols.(name), 'phase_col', phase_cols.(name));
end

if isempty(fieldnames(components))
    error('parse_cst_file:BadHeader', ...
        'No Abs(<name>)/Phase(<name>) component pairs found in header: %s', header_line);
end

header_info = struct( ...
    'e_abs_col',       e_abs_col, ...
    'e_abs_name',      e_abs_name, ...
    'axial_ratio_col', axial_ratio_col, ...
    'components',      components);
end


function [n_theta, n_phi] = detect_grid_shape(theta_deg_flat, phi_deg_flat)
% Infer (N_theta, N_phi) from flat angle arrays; error on incomplete grids.
% Ported from src/io/cst_parser.py:_detect_grid_shape.
n_theta = numel(unique(theta_deg_flat));
n_phi   = numel(unique(phi_deg_flat));
n_rows  = numel(theta_deg_flat);
if n_theta * n_phi ~= n_rows
    error('parse_cst_file:GridMismatch', ...
        ['Grid shape mismatch: %d unique Theta x %d unique Phi = %d, ' ...
         'but file has %d data rows. Expected a complete rectangular grid.'], ...
        n_theta, n_phi, n_theta * n_phi, n_rows);
end
end
