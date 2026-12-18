function pattern = parse_cst_txt(file_path)
% ══════════════════════════════════════════════════════════════════
% PARSE_CST_TXT
% Read one CST far-field ASCII export (.txt): every polarization component
% as a complex (theta x phi) grid.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   pattern = PARSE_CST_TXT(file_path)
%
%   THE FILE. Two header lines (column labels, then dashes), then 8
%   whitespace-separated columns: theta, phi, the total magnitude, and an
%   Abs(<name>) / Phase(<name>) pair for each of two components, plus
%   Ax.Ratio. Theta is the fast axis. The components are found by name in
%   the header (Copol/Cross or Theta/Phi), so either export basis is read.
%
%   TWO EXPORT KINDS, told apart by the total column's name:
%     - field export, total Abs(E) in V/m: a component's amplitude is
%       Abs(<name>) itself;
%     - gain export, total Abs(Grlz) / Abs(Gain) / Abs(Dir.): CST writes the
%       components as partial gains (power), Abs(total) = their sum, so the
%       amplitude is sqrt(Abs(<name>)), in sqrt(gain) units.
%   The total column is checked against the components under the reading
%   the header implies, and a mismatch is an error: a dB-scaled or unknown
%   export is refused rather than misread.
%
%   Inputs:
%       file_path : path to the .txt export.
%
%   Outputs:
%       pattern : struct with fields
%           theta_deg   : (n_theta x 1) elevation grid, ascending. Units: degrees.
%           phi_deg     : (n_phi x 1)   azimuth grid, ascending.   Units: degrees.
%           field_units : 'V/m' (field export) or 'sqrt_gain' (gain export).
%           components  : struct, one field per component, named as in the
%                         header (e.g. Copol), each (n_theta x n_phi) complex:
%                         amplitude .* exp(1i * phase).

% ────────────────────────── CONSTANTS ─────────────────────────────

N_HEADER_LINES = 2;
N_DATA_COLUMNS = 8;
COLUMN_THETA = 1;
COLUMN_PHI = 2;
GAIN_TOTAL_NAMES = {'Grlz', 'Gain', 'Dir_', 'Dir'};    % after makeValidName
FIELD_TOTAL_NAMES = {'E'};
% Total column against the components: the worst mismatch allowed within
% 20 dB of the peak. The exports print 4 significant digits (~0.002 dB).
CONSISTENCY_TOLERANCE_DB = 0.05;

% ────────────────────────── READ ──────────────────────────────────

if ~isfile(file_path)
    error('parse_cst_txt:NoFile', 'CST export not found: %s', file_path);
end
handle = fopen(file_path, 'r');
header_line = fgetl(handle);
fclose(handle);
columns = header_columns(header_line, COLUMN_PHI, file_path);

raw = readmatrix(file_path, 'NumHeaderLines', N_HEADER_LINES);
if ndims(raw) ~= 2 || size(raw, 2) ~= N_DATA_COLUMNS %#ok<ISMAT>
    error('parse_cst_txt:Columns', 'Expected %d columns in %s, got %d.', ...
          N_DATA_COLUMNS, file_path, size(raw, 2));
end
theta_flat = raw(:, COLUMN_THETA);
phi_flat = raw(:, COLUMN_PHI);
theta_deg = unique(theta_flat);
phi_deg = unique(phi_flat);
n_theta = numel(theta_deg);
n_phi = numel(phi_deg);
if n_theta * n_phi ~= size(raw, 1)
    error('parse_cst_txt:Grid', ['%s: %d theta x %d phi values but %d rows; expected a ' ...
          'complete rectangular grid.'], file_path, n_theta, n_phi, size(raw, 1));
end

% Theta is the fast axis in the file, so a column-major reshape with n_theta
% first gives grid(theta, phi) directly.
total = reshape(raw(:, columns.total_column), n_theta, n_phi);
if any(strcmp(columns.total_name, GAIN_TOTAL_NAMES))
    field_units = 'sqrt_gain';
elseif any(strcmp(columns.total_name, FIELD_TOTAL_NAMES))
    field_units = 'V/m';
else
    error('parse_cst_txt:UnknownTotal', ['Unknown total column ''Abs(%s)'' in %s. Known: ' ...
          'field Abs(E); gain Abs(Grlz) / Abs(Gain) / Abs(Dir.). Its units decide whether ' ...
          'the components are fields or partial gains, so it cannot be guessed.'], ...
          columns.total_name, file_path);
end

names = fieldnames(columns.components);
amplitude = cell(numel(names), 1);
phase_deg = cell(numel(names), 1);
for i = 1:numel(names)
    amplitude{i} = reshape(raw(:, columns.components.(names{i}).abs_column), n_theta, n_phi);
    phase_deg{i} = reshape(raw(:, columns.components.(names{i}).phase_column), n_theta, n_phi);
end
check_total(total, amplitude, phase_deg, field_units, CONSISTENCY_TOLERANCE_DB, file_path);

% ────────────────────────── BUILD THE COMPONENTS ──────────────────

components = struct();
for i = 1:numel(names)
    magnitude = amplitude{i};
    if strcmp(field_units, 'sqrt_gain')
        magnitude = sqrt(magnitude);                  % partial gain -> amplitude
    end
    % CST exports phase in degrees; internal math is in radians.
    components.(names{i}) = magnitude .* exp(1i .* (phase_deg{i} .* (pi / 180)));
end

pattern = struct('theta_deg', theta_deg, 'phi_deg', phi_deg, ...
                 'field_units', field_units, 'components', components);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function check_total(total, amplitude, phase_deg, field_units, tolerance_db, file_path)
% Refuse a file whose total column does not follow from its components.
% Gain: total = sum of partial gains. Field: total = RMS sum, or the
% polarization-ellipse major axis (what CST writes for Abs(E)).
if numel(amplitude) ~= 2
    error('parse_cst_txt:Header', 'Expected 2 polarization components in %s, found %d.', ...
          file_path, numel(amplitude));
end
if any(total(:) < 0) || any(amplitude{1}(:) < 0) || any(amplitude{2}(:) < 0)
    error('parse_cst_txt:Negative', ['Negative magnitudes in %s: the export looks ' ...
          'dB-scaled. Export linear values.'], file_path);
end
if strcmp(field_units, 'sqrt_gain')
    region = total >= 1e-2 * max(total(:));                  % within 20 dB (power)
    mismatch_db = max(abs(10 * log10((amplitude{1}(region) + amplitude{2}(region)) ./ total(region))));
    reading = 'Abs(total) = sum of partial gains';
else
    region = total >= 1e-1 * max(total(:));                  % within 20 dB (field)
    a = amplitude{1} .* exp(1i * deg2rad(phase_deg{1}));
    b = amplitude{2} .* exp(1i * deg2rad(phase_deg{2}));
    rms_total = sqrt(abs(a) .^ 2 + abs(b) .^ 2);
    major = sqrt((abs(a) .^ 2 + abs(b) .^ 2 + abs(a .^ 2 + b .^ 2)) / 2);
    mismatch_db = min(max(abs(20 * log10(rms_total(region) ./ total(region)))), ...
                      max(abs(20 * log10(major(region) ./ total(region)))));
    reading = 'Abs(E) = RMS sum or ellipse major axis of the components';
end
if mismatch_db > tolerance_db
    error('parse_cst_txt:Inconsistent', ['%s: the total column does not match its ' ...
          'components (%s): worst mismatch %.3f dB > %.3f dB. Check the CST export ' ...
          'settings.'], file_path, reading, mismatch_db, tolerance_db);
end
end

function columns = header_columns(header_line, column_phi, file_path)
% The role of each data column, from the header's Abs(<name>) / Phase(<name>)
% pairs. The one Abs(...) with no Phase(...) is the total column.
token_pattern = 'Abs\(([^)]*)\)|Phase\(([^)]*)\)|Ax\.Ratio';
matches = regexp(header_line, token_pattern, 'match');
tokens = regexp(header_line, token_pattern, 'tokens');
abs_columns = struct();
phase_columns = struct();
column = column_phi + 1;                   % field columns start after theta, phi
for i = 1:numel(matches)
    if ~strcmp(matches{i}, 'Ax.Ratio')
        name = matlab.lang.makeValidName(strtrim(tokens{i}{1}));
        if startsWith(matches{i}, 'Abs(')
            if isfield(abs_columns, name)
                error('parse_cst_txt:Header', 'Duplicate Abs(%s) in %s.', name, file_path);
            end
            abs_columns.(name) = column;
        else
            if isfield(phase_columns, name)
                error('parse_cst_txt:Header', 'Duplicate Phase(%s) in %s.', name, file_path);
            end
            phase_columns.(name) = column;
        end
    end
    column = column + 1;
end
total_names = setdiff(fieldnames(abs_columns), fieldnames(phase_columns));
if numel(total_names) ~= 1
    error('parse_cst_txt:Header', ['Expected exactly one magnitude-only Abs(...) column ' ...
          '(e.g. Abs(E) or Abs(Grlz)) in %s, found %d.'], file_path, numel(total_names));
end
components = struct();
for name = setdiff(fieldnames(abs_columns), total_names).'
    if ~isfield(phase_columns, name{1})
        error('parse_cst_txt:Header', 'Abs(%s) has no Phase(%s) in %s.', name{1}, name{1}, file_path);
    end
    components.(name{1}) = struct('abs_column', abs_columns.(name{1}), ...
                                  'phase_column', phase_columns.(name{1}));
end
if isempty(fieldnames(components))
    error('parse_cst_txt:Header', 'No Abs(<name>) / Phase(<name>) pairs in %s.', file_path);
end
columns = struct('total_column', abs_columns.(total_names{1}), 'total_name', total_names{1}, ...
                 'components', components);
end
