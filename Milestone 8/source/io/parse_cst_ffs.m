function source = parse_cst_ffs(file_path)
% ══════════════════════════════════════════════════════════════════
% PARSE_CST_FFS
% Read one CST far-field source file (.ffs): E_theta and E_phi on the
% (theta x phi) grid, with the powers, frequency and phase reference the
% header states.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   source = PARSE_CST_FFS(file_path)
%
%   THE FILE. A text header, then one row per direction:
%       phi, theta, Re(E_theta), Im(E_theta), Re(E_phi), Im(E_phi)
%   with theta the fast axis, in V/m at r = 1 m. Under "Radiated/Accepted/
%   Stimulated Power , Frequency" the header gives those three powers and the
%   frequency; under "// Position" the phase reference point (one point for
%   the whole array in CST's exports, not the element's own position).
%
%   PHI RUNS 0..360 INCLUSIVE. The 360 column repeats phi = 0; it is checked
%   to be a copy and dropped, so phi is 0..359 as in the .txt exports.
%
%   Inputs:
%       file_path : path to the .ffs file.
%
%   Outputs:
%       source : struct with fields
%           theta_deg      : (n_theta x 1). Units: degrees.
%           phi_deg        : (n_phi x 1), 0..359. Units: degrees.
%           e_theta, e_phi : (n_theta x n_phi) complex. Units: V/m at 1 m.
%           stimulated_w   : the power fed into the port. Units: W.
%           frequency_hz   : Units: Hz.
%           position_m     : (1 x 3) CST phase reference point. Units: metres.

% ────────────────────────── CONSTANTS ─────────────────────────────

DATA_HEADER = 'Im(E_Phi):';           % the last words before the numbers
POWER_HEADER = 'Power , Frequency';   % then: radiated, accepted, stimulated, frequency
POSITION_HEADER = '// Position';      % then: x y z
COLUMN_PHI = 1;
COLUMN_THETA = 2;
SEAM_TOLERANCE = 1e-6;                % phi = 360 must copy phi = 0 to this, relative

% ────────────────────────── READ ──────────────────────────────────

if ~isfile(file_path)
    error('parse_cst_ffs:NoFile', 'CST far-field source not found: %s', file_path);
end
text = fileread(file_path);
data_start = strfind(text, DATA_HEADER);
if isempty(data_start)
    error('parse_cst_ffs:NoData', 'No ''%s'' data header in %s', DATA_HEADER, file_path);
end
rows = sscanf(text(data_start(1) + numel(DATA_HEADER):end), '%f', [6, Inf]).';

at = strfind(text, POWER_HEADER);
if isempty(at)
    error('parse_cst_ffs:NoPower', 'No ''%s'' block in %s', POWER_HEADER, file_path);
end
powers = sscanf(text(at(1) + numel(POWER_HEADER):end), '%f', 4);
if numel(powers) < 4 || powers(3) <= 0
    error('parse_cst_ffs:NoPower', 'Unreadable stimulated power or frequency in %s', file_path);
end
at = strfind(text, POSITION_HEADER);
if isempty(at)
    error('parse_cst_ffs:NoPosition', 'No Position header in %s', file_path);
end
position = sscanf(text(at(1) + numel(POSITION_HEADER):end), '%f', 3);
if numel(position) < 3
    error('parse_cst_ffs:NoPosition', 'Unreadable Position header in %s', file_path);
end

% ────────────────────────── GRID ──────────────────────────────────

theta_deg = unique(rows(:, COLUMN_THETA));
phi_with_seam = unique(rows(:, COLUMN_PHI));
n_theta = numel(theta_deg);
n_phi = numel(phi_with_seam);
if phi_with_seam(1) ~= 0 || phi_with_seam(end) ~= 360
    error('parse_cst_ffs:Grid', 'Expected phi 0..360 in %s, got %g..%g.', ...
          file_path, phi_with_seam(1), phi_with_seam(end));
end
if size(rows, 1) ~= n_theta * n_phi
    error('parse_cst_ffs:Grid', '%s has %d rows, expected %d x %d.', ...
          file_path, size(rows, 1), n_theta, n_phi);
end
% Theta is the fast axis, so a column-major reshape gives (theta x phi).
e_theta = reshape(rows(:, 3) + 1i * rows(:, 4), n_theta, n_phi);
e_phi = reshape(rows(:, 5) + 1i * rows(:, 6), n_theta, n_phi);
seam = max(abs([e_theta(:, end) - e_theta(:, 1); e_phi(:, end) - e_phi(:, 1)]));
if seam > SEAM_TOLERANCE * max(abs([e_theta(:); e_phi(:)]))
    error('parse_cst_ffs:Seam', 'phi = 360 is not a copy of phi = 0 in %s', file_path);
end

source = struct('theta_deg', theta_deg(:), 'phi_deg', reshape(phi_with_seam(1:end - 1), [], 1), ...
                'e_theta', e_theta(:, 1:end - 1), 'e_phi', e_phi(:, 1:end - 1), ...
                'stimulated_w', powers(3), 'frequency_hz', powers(4), ...
                'position_m', position(:).');
end
