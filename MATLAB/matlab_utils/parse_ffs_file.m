function pattern = parse_ffs_file(filepath)
% PARSE_FFS_FILE  Parse one CST far-field source (.ffs) file.
%
%   pattern = PARSE_FFS_FILE(filepath)
%
%   The .ffs twin of parse_cst_file: returns the same pattern struct (grids,
%   E_abs, axial_ratio, components with abs/phase/complex), so code downstream
%   cannot tell which export format an element came from, plus the power and
%   frequency block that only .ffs files carry.
%
%   WHAT AN .ffs FILE HOLDS. A text header, then one row per direction:
%       phi, theta, Re(E_theta), Im(E_theta), Re(E_phi), Im(E_phi)
%   with theta the fast axis. The header block
%       // Radiated/Accepted/Stimulated Power , Frequency
%   gives three powers (W) and the frequency (Hz). The fields are referenced to
%   the stimulated power (what the port was fed).
%
%   COMPONENTS. Only the native spherical pair is returned, as 'Theta' and
%   'Phi'. They are orthogonal, so the tuner's 'total' (sum over components)
%   stays |E_theta|^2 + |E_phi|^2. A Ludwig-3 Copol/Cross pair would need a
%   reference-axis choice, so it is not invented here.
%
%   GRID. phi runs 0..360 inclusive; the 360 column must repeat phi = 0 and is
%   dropped, giving phi = 0..359 as in the .txt exports.
%
%   Inputs:
%       filepath : path to the .ffs file.
%
%   Outputs:
%       pattern : struct with fields
%           theta_deg          (N_theta x 1)      elevation grid [deg]
%           phi_deg            (N_phi   x 1)      azimuth grid   [deg]
%           E_abs              (N_theta x N_phi)  sqrt(|E_theta|^2 + |E_phi|^2) [V/m]
%           axial_ratio        (N_theta x N_phi)  polarization axial ratio [-]
%           components.Theta / components.Phi, each with
%               abs (N_theta x N_phi) [V/m], phase (deg), complex
%           power_radiated_w, power_accepted_w, power_stimulated_w : scalars [W]
%           frequency_hz       : scalar [Hz]
%
%   Ported from MATLAB/antijam_clear/load_ffs_array.m (header/grid handling).
%   Part of: Antenna Array Pattern Optimization Tool.

DATA_HEADER    = 'Im(E_Phi):';           % last words before the numbers
POWER_HEADER   = 'Power , Frequency';    % then: radiated, accepted, stimulated, frequency
SEAM_TOLERANCE = 1e-6;                   % phi = 360 must copy phi = 0 to this, relative
N_COLUMNS      = 6;

text = fileread(filepath);

header_end = strfind(text, DATA_HEADER);
if isempty(header_end)
    error('parse_ffs_file:NoData', 'No ''%s'' data header in %s', DATA_HEADER, filepath);
end
rows = sscanf(text(header_end(1) + numel(DATA_HEADER):end), '%f', [N_COLUMNS, Inf]).';

power_start = strfind(text, POWER_HEADER);
if isempty(power_start)
    error('parse_ffs_file:NoPower', 'No ''%s'' block in %s', POWER_HEADER, filepath);
end
powers_and_frequency = sscanf(text(power_start(1) + numel(POWER_HEADER):end), '%f', 4);
if numel(powers_and_frequency) < 4 || powers_and_frequency(3) <= 0 || powers_and_frequency(4) <= 0
    error('parse_ffs_file:NoPower', ...
        'Unreadable power/frequency block (need radiated, accepted, stimulated > 0, frequency > 0) in %s', ...
        filepath);
end

theta_with_seam = unique(rows(:, 2));
phi_with_seam   = unique(rows(:, 1));
n_theta = numel(theta_with_seam);
n_phi   = numel(phi_with_seam);
if phi_with_seam(1) ~= 0 || phi_with_seam(end) ~= 360
    error('parse_ffs_file:Grid', 'Expected phi 0..360 in %s, got %g..%g', ...
        filepath, phi_with_seam(1), phi_with_seam(end));
end
if size(rows, 1) ~= n_theta * n_phi
    error('parse_ffs_file:Grid', '%s has %d rows, expected %d x %d', ...
        filepath, size(rows, 1), n_theta, n_phi);
end

% theta is the fast axis, so a column-major reshape gives (theta x phi).
e_theta = reshape(rows(:, 3) + 1i * rows(:, 4), n_theta, n_phi);
e_phi   = reshape(rows(:, 5) + 1i * rows(:, 6), n_theta, n_phi);

seam = max(abs([e_theta(:, end) - e_theta(:, 1); e_phi(:, end) - e_phi(:, 1)]));
if seam > SEAM_TOLERANCE * max(abs([e_theta(:); e_phi(:)]))
    error('parse_ffs_file:Seam', 'phi = 360 is not a copy of phi = 0 in %s', filepath);
end
e_theta = e_theta(:, 1:end - 1);
e_phi   = e_phi(:, 1:end - 1);

pattern = struct();
pattern.theta_deg   = theta_with_seam(:);
pattern.phi_deg     = phi_with_seam(1:end - 1);
pattern.phi_deg     = pattern.phi_deg(:);

power_sum   = abs(e_theta) .^ 2 + abs(e_phi) .^ 2;
pattern.E_abs = sqrt(power_sum);
% Axial ratio of the polarization ellipse traced by (E_theta, E_phi):
% major^2, minor^2 = (|a|^2 + |b|^2 +/- |a^2 + b^2|) / 2.
coherent    = abs(e_theta .^ 2 + e_phi .^ 2);
minor_sq    = max(power_sum - coherent, 0);
pattern.axial_ratio = sqrt((power_sum + coherent) ./ max(minor_sq, realmin));

pattern.components = struct();
pattern.components.Theta = make_component(e_theta);
pattern.components.Phi   = make_component(e_phi);

pattern.power_radiated_w   = powers_and_frequency(1);
pattern.power_accepted_w   = powers_and_frequency(2);
pattern.power_stimulated_w = powers_and_frequency(3);
pattern.frequency_hz       = powers_and_frequency(4);
end


function component = make_component(field_complex)
% Same layout as parse_cst_file's components: abs, phase [deg], complex.
component = struct();
component.abs     = abs(field_complex);
component.phase   = rad2deg(angle(field_complex));
component.complex = field_complex;
end
