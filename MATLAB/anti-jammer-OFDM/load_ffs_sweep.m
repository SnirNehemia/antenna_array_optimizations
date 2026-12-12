function [element_patterns, frequencies_hz, theta_deg, phi_deg, reference_position_m] = load_ffs_sweep(sweep_folder, component_name)
% ══════════════════════════════════════════════════════════════════
% LOAD_FFS_SWEEP
% One polarization component of an array, at every frequency of a CST sweep.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [element_patterns, frequencies_hz, theta_deg, phi_deg, ...
%    reference_position_m] = LOAD_FFS_SWEEP(sweep_folder, component_name)
%
%   The multi-frequency twin of antijam_clear/load_array. One folder holds the
%   .ffs far-field source files of ONE array at several frequencies, named
%
%       farfield_source_(f=2390)_[3].ffs      f in MHz, [3] = element index
%
%   Each frequency is loaded by load_array itself, so the units are exactly
%   the single-frequency ones: sqrt(realized gain), referenced to the
%   stimulated power each file states. load_array reads a whole folder, so the
%   files of one frequency are copied to a temporary folder and read from
%   there; antijam_clear is not touched.
%
%   CST .txt exports are read too, when the folder has no .ffs files, e.g.
%
%       farfield (f=2390) [3]__4X4_06spacing_clean.txt
%
%   They carry no header: the frequency comes from the name alone, the input
%   power is load_array's assumed 0.5 W (same at every frequency, so the band
%   shape is unaffected), and the two header checks below are skipped.
%   reference_position_m is then NaN.
%
%   THREE CHECKS, because a sweep can be wrong in ways one frequency cannot:
%     - the frequency in each file's header equals the one in its name;
%     - every frequency has the same element indices and the same angle grid;
%     - the "Position" header (CST's phase reference point) is the same in
%       every file at every frequency. If it moved, the phase would carry a
%       frequency-dependent offset that looks like a real delay.
%
%   Inputs:
%       sweep_folder   : folder of .ffs files, all frequencies of one array.
%       component_name : 'Copol' | 'Cross' | 'Theta' | 'Phi'. Required -- see
%                        load_array.
%
%   Outputs:
%       element_patterns     : (n_freq x n_elements x n_theta x n_phi) complex.
%                              Units: sqrt(realized gain), dimensionless.
%       frequencies_hz       : (n_freq x 1), ascending. Units: Hz.
%       theta_deg            : (n_theta x 1) elevation grid. Units: degrees.
%       phi_deg              : (n_phi x 1)   azimuth grid, 0..359. Units: degrees.
%       reference_position_m : (1 x 3) CST phase reference point. Units: metres.

% ────────────────────────── CONSTANTS ─────────────────────────────

HEADER_BYTES = 2000;                       % the text header is well inside this
POWER_HEADER = 'Power , Frequency';        % then: radiated, accepted, stimulated, frequency
POSITION_HEADER = '// Position';           % then: x y z
FREQUENCY_TOLERANCE_HZ = 1;
POSITION_TOLERANCE_M = 1e-9;

% ────────────────────────── INDEX THE FILES ───────────────────────

if nargin < 2 || isempty(component_name)
    error('load_ffs_sweep:MissingComponent', ...
        'Missing required argument ''component_name''. Name it explicitly (see load_array).');
end
listing = dir(fullfile(sweep_folder, '*.ffs'));
is_txt = isempty(listing);
if is_txt
    listing = dir(fullfile(sweep_folder, '*.txt'));
end
if isempty(listing)
    error('load_ffs_sweep:NoFiles', 'No .ffs or .txt files found in: %s', sweep_folder);
end

file_mhz   = zeros(numel(listing), 1);
element_id = zeros(numel(listing), 1);
for n = 1:numel(listing)
    tokens = regexp(listing(n).name, '\(f=([0-9.]+)\).*\[(\d+)\]', 'tokens', 'once');
    if isempty(tokens)
        error('load_ffs_sweep:BadName', ...
            'File name does not match "(f=<MHz>)...[<element>]": %s', listing(n).name);
    end
    file_mhz(n)   = str2double(tokens{1});
    element_id(n) = str2double(tokens{2});
end
frequencies_mhz = unique(file_mhz);
n_freq = numel(frequencies_mhz);
frequencies_hz = frequencies_mhz * 1e6;
elements = unique(element_id);

% ────────────────────────── HEADER CHECKS ─────────────────────────

positions = zeros(numel(listing), 3);
for n = 1:numel(listing) * ~is_txt        % .txt exports have no header to check
    path = fullfile(listing(n).folder, listing(n).name);
    handle = fopen(path, 'r');
    head = fread(handle, HEADER_BYTES, '*char').';
    fclose(handle);

    at = strfind(head, POWER_HEADER);
    if isempty(at)
        error('load_ffs_sweep:NoPower', 'No power/frequency block in %s', path);
    end
    values = sscanf(head(at(1) + numel(POWER_HEADER):end), '%f', 4);
    if numel(values) < 4
        error('load_ffs_sweep:NoPower', 'Unreadable power/frequency block in %s', path);
    end
    if abs(values(4) - file_mhz(n) * 1e6) > FREQUENCY_TOLERANCE_HZ
        error('load_ffs_sweep:FrequencyMismatch', ...
            '%s is named f=%g MHz but its header says %.6g Hz.', listing(n).name, file_mhz(n), values(4));
    end

    at = strfind(head, POSITION_HEADER);
    if isempty(at)
        error('load_ffs_sweep:NoPosition', 'No Position header in %s', path);
    end
    xyz = sscanf(head(at(1) + numel(POSITION_HEADER):end), '%f', 3);
    if numel(xyz) < 3
        error('load_ffs_sweep:NoPosition', 'Unreadable Position header in %s', path);
    end
    positions(n, :) = xyz(:).';
end
reference_position_m = positions(1, :);
if is_txt
    reference_position_m = NaN(1, 3);
elseif max(max(abs(positions - repmat(reference_position_m, numel(listing), 1)))) > POSITION_TOLERANCE_M
    error('load_ffs_sweep:ReferenceMoved', ...
        ['The Position (phase reference) header differs between files. A moving ' ...
         'reference puts a frequency-dependent phase on every element.']);
end
for k = 1:n_freq
    if ~isequal(sort(element_id(file_mhz == frequencies_mhz(k))), elements)
        error('load_ffs_sweep:ElementSet', ...
            'Elements at %g MHz differ from those at %g MHz.', frequencies_mhz(k), frequencies_mhz(1));
    end
end

% ────────────────────────── LOAD EACH FREQUENCY ───────────────────

for k = 1:n_freq
    scratch = tempname;
    mkdir(scratch);
    cleanup = onCleanup(@() rmdir(scratch, 's'));          % [MATLAB] onCleanup: R2008a+
    for n = find(file_mhz == frequencies_mhz(k)).'
        copyfile(fullfile(listing(n).folder, listing(n).name), scratch);
    end
    [cube, theta, phi] = load_array(scratch, component_name);
    clear cleanup

    if k == 1
        element_patterns = zeros([n_freq, size(cube)]);
        theta_deg = theta;
        phi_deg   = phi;
    elseif ~isequal(theta, theta_deg) || ~isequal(phi, phi_deg)
        error('load_ffs_sweep:Grid', ...
            'Angle grid at %g MHz differs from the grid at %g MHz.', frequencies_mhz(k), frequencies_mhz(1));
    end
    element_patterns(k, :, :, :) = reshape(cube, [1, size(cube)]);
end
end
