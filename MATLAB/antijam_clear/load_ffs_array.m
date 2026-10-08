function [element_patterns, theta_deg, phi_deg, input_power_w] = load_ffs_array(array_folder, component_name)
% ══════════════════════════════════════════════════════════════════
% LOAD_FFS_ARRAY
% Load one polarization component of a folder of CST far-field source files.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
%   [element_patterns, theta_deg, phi_deg, input_power_w] = ...
%       LOAD_FFS_ARRAY(array_folder, component_name)
%
%   The .ffs twin of the .txt path in load_array: same outputs, same grid
%   convention, so nothing downstream can tell which file format an array came
%   from. load_array calls this when the folder holds .ffs files, and converts
%   the result to realized gain using input_power_w.
%
%   THE HEADER ALSO STATES THE POWER, which the .txt exports do not: under
%   "Radiated/Accepted/Stimulated Power , Frequency" come those three powers
%   and the frequency. The stimulated power -- what the port was fed -- is the
%   reference for realized gain, and is returned per element.
%
%   WHAT AN .ffs FILE HOLDS. A text header, then one row per direction:
%       phi, theta, Re(E_theta), Im(E_theta), Re(E_phi), Im(E_phi)
%   with theta the fast axis. Unlike the .txt exports, it has no Copol/Cross
%   columns -- only the two spherical components -- so the Ludwig-3 components
%   are formed here, referenced to x (the patch arrays' convention):
%
%       Copol = E_theta cos(phi) - E_phi sin(phi)     (the field's x part)
%       Cross = E_theta sin(phi) + E_phi cos(phi)     (the field's y part)
%
%   Unlike E_theta and E_phi, these do not flip meaning as phi goes round, and
%   at the pole they are the same for every phi.
%
%   TWO DIFFERENCES FROM THE .txt GRID, handled here:
%     - phi runs 0..360 inclusive. The 360 column repeats phi = 0; it is
%       checked to be a copy and then dropped, so phi is 0..359 as elsewhere.
%     - every file gives the SAME "Position" header (one phase reference for
%       the whole array, not the element's own position). A shared reference
%       multiplies every element by the same phase in each direction, which
%       cancels in every quantity used here (null, SINR, coherence), so
%       nothing is corrected for it.
%
%   Inputs:
%       array_folder   : folder of .ffs files, one per element, the element
%                        index in brackets in the name (e.g. '..._[12].ffs').
%       component_name : 'Copol' | 'Cross' | 'Theta' | 'Phi', case-insensitive.
%                        Required -- no default (CLAUDE.md rule 4).
%
%   Outputs:
%       element_patterns : (n_elements x n_theta x n_phi) complex far field.
%                          Units: V/m at r = 1 m, as exported.
%       theta_deg        : (n_theta x 1) elevation grid. Units: degrees.
%       phi_deg          : (n_phi x 1)   azimuth grid, 0..359. Units: degrees.
%       input_power_w    : (n_elements x 1) stimulated power per port. Units: W.

% Columns of the data block.
COLUMN_PHI = 1;
COLUMN_THETA = 2;
DATA_HEADER = 'Im(E_Phi):';           % the last words before the numbers
POWER_HEADER = 'Power , Frequency';   % then: radiated, accepted, stimulated, frequency
SEAM_TOLERANCE = 1e-6;                % phi = 360 must copy phi = 0 to this, relative

listing = dir(fullfile(array_folder, '*.ffs'));
if isempty(listing)
    error('load_ffs_array:NoFiles', 'No .ffs files found in: %s', array_folder);
end

% Order by the bracketed element index, not alphabetically ([10] before [2]).
element_index = zeros(numel(listing), 1);
for n = 1:numel(listing)
    token = regexp(listing(n).name, '\[(\d+)\]', 'tokens', 'once');
    if isempty(token)
        error('load_ffs_array:NoIndex', 'No [index] in file name: %s', listing(n).name);
    end
    element_index(n) = str2double(token{1});
end
[~, order] = sort(element_index);
listing = listing(order);

for n = 1:numel(listing)
    file_path = fullfile(listing(n).folder, listing(n).name);
    text = fileread(file_path);
    header_end = strfind(text, DATA_HEADER);
    if isempty(header_end)
        error('load_ffs_array:NoData', 'No ''%s'' data header in %s', DATA_HEADER, file_path);
    end
    rows = sscanf(text(header_end(1) + numel(DATA_HEADER):end), '%f', [6, Inf]).';

    power_start = strfind(text, POWER_HEADER);
    if isempty(power_start)
        error('load_ffs_array:NoPower', 'No ''%s'' block in %s', POWER_HEADER, file_path);
    end
    powers_and_frequency = sscanf(text(power_start(1) + numel(POWER_HEADER):end), '%f', 4);
    if numel(powers_and_frequency) < 4 || powers_and_frequency(3) <= 0
        error('load_ffs_array:NoPower', 'Unreadable stimulated power in %s', file_path);
    end

    if n == 1
        theta_with_seam = unique(rows(:, COLUMN_THETA));
        phi_with_seam   = unique(rows(:, COLUMN_PHI));
        n_theta = numel(theta_with_seam);
        n_phi   = numel(phi_with_seam);
        if phi_with_seam(1) ~= 0 || phi_with_seam(end) ~= 360
            error('load_ffs_array:Grid', 'Expected phi 0..360 in %s, got %g..%g', ...
                  file_path, phi_with_seam(1), phi_with_seam(end));
        end
        element_patterns = zeros(numel(listing), n_theta, n_phi - 1);
        input_power_w    = zeros(numel(listing), 1);
    end
    input_power_w(n) = powers_and_frequency(3);
    if size(rows, 1) ~= n_theta * n_phi
        error('load_ffs_array:Grid', '%s has %d rows, expected %d x %d', ...
              file_path, size(rows, 1), n_theta, n_phi);
    end

    % theta is the fast axis, so a column-major reshape gives (theta x phi).
    e_theta = reshape(rows(:, 3) + 1i * rows(:, 4), n_theta, n_phi);
    e_phi   = reshape(rows(:, 5) + 1i * rows(:, 6), n_theta, n_phi);

    seam = max(abs([e_theta(:, end) - e_theta(:, 1); e_phi(:, end) - e_phi(:, 1)]));
    if seam > SEAM_TOLERANCE * max(abs([e_theta(:); e_phi(:)]))
        error('load_ffs_array:Seam', 'phi = 360 is not a copy of phi = 0 in %s', file_path);
    end
    e_theta = e_theta(:, 1:end - 1);
    e_phi   = e_phi(:, 1:end - 1);
    phi_row = phi_with_seam(1:end - 1).';          % (1 x n_phi), broadcasts over theta

    switch lower(component_name)
        case 'copol'
            component = e_theta .* cosd(phi_row) - e_phi .* sind(phi_row);
        case 'cross'
            component = e_theta .* sind(phi_row) + e_phi .* cosd(phi_row);
        case 'theta'
            component = e_theta;
        case 'phi'
            component = e_phi;
        otherwise
            error('load_ffs_array:UnknownComponent', ...
                  ['Unknown component ''%s''. An .ffs file gives Copol and Cross ' ...
                   '(Ludwig-3, x reference), Theta, Phi.'], component_name);
    end
    element_patterns(n, :, :) = component;
end

theta_deg = theta_with_seam(:);
phi_deg   = phi_with_seam(1:end - 1);
phi_deg   = phi_deg(:);
end
