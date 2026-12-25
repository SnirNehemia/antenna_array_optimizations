function make_ideal_arrays()
% ══════════════════════════════════════════════════════════════════
% MAKE_IDEAL_ARRAYS
% Write three textbook arrays as CST-style far-field sources (.ffs), one
% file per element, for the examples folder: a line and a ring of 8
% half-wave dipoles, and a 4 x 4 patch array.
%
% Part of: not_my_jam -- Milestone 8 delivery tooling (not shipped)
% ══════════════════════════════════════════════════════════════════
%
%   matlab -batch "cd docs/milestone8/tools; make_ideal_arrays"
%
%   Writes data/<name>/ (what make_delivery.ps1 ships) and copies it to
%   "Milestone 8/examples/<name>/" (what the example configurations read).
%   Files of the same names are overwritten; the output is deterministic.
%
%   THESE ARE NOT CST RESULTS. Closed-form patterns, every element identical,
%   matched and lossless, with no mutual coupling. An element's position
%   enters as the phase exp(j k r_n . u) only. One frequency, the carrier.
%
%   THE ARRAYS (lambda = c / 2.4 GHz = 124.9 mm, each centred on the origin):
%     synthetic_dipole_line_8 : z-directed dipoles along x, lambda/2 apart.
%     synthetic_dipole_ring_8 : z-directed dipoles on a circle in z = 0,
%                               lambda/2 between neighbours, element 1 at phi = 0.
%     synthetic_patch_4x4     : x-polarized patches in z = 0 facing +z, lambda/2
%                               apart; the index runs along x first, then y.
%   The names sort after irregular_array_4: the tests use the first example.
%
%   THE DIPOLE. E_theta = cos(pi/2 cos(theta)) / sin(theta), E_phi = 0.
%
%   THE PATCH. The cavity model's TM010 mode: two radiating slots, L apart
%   along x and W wide along y, over an infinite ground plane (Balanis,
%   Antenna Theory, the microstrip chapter):
%       F       = cos(k L/2 sin(theta) cos(phi)) sinc(W/lambda sin(theta) sin(phi))
%       E_theta =  F cos(phi),   E_phi = -F cos(theta) sin(phi)
%   A square patch, L = W = lambda / (2 sqrt(eps_r)).
%   BEHIND THE GROUND PLANE the model is zero. A real one is finite, so the
%   field continues there as the front pattern's mirror image,
%   PATCH_FRONT_TO_BACK_DB down, with a smooth step across the horizon.
%   This is a choice, not part of the cavity model.
%
%   THE FLOOR. The bench sets powers per element port, so a direction where
%   the gain is exactly zero (a dipole's axis, a patch's H-plane horizon) is
%   an error there. The main component is never less than FLOOR_DB below its
%   peak.

% ────────────────────────── CONSTANTS ─────────────────────────────

CARRIER_HZ = 2.4e9;
SPEED_OF_LIGHT = 299792458;                 % Units: m/s
SPACING_WAVELENGTHS = 0.5;                  % between neighbours, every array
N_DIPOLES = 8;
N_PATCHES_SIDE = 4;

wavelength_m = SPEED_OF_LIGHT / CARRIER_HZ;
theta_deg = (0:180).';                      % (181 x 1)
phi_deg = 0:360;                            % (1 x 361): CST repeats phi = 0 at 360

% ────────────────────────── POSITIONS ─────────────────────────────

line_index = (0:N_DIPOLES - 1).' - (N_DIPOLES - 1) / 2;
line_wavelengths = [SPACING_WAVELENGTHS * line_index, zeros(N_DIPOLES, 2)];

% The chord between neighbours is the spacing: 2 R sin(pi / N) = d.
ring_radius = SPACING_WAVELENGTHS / (2 * sin(pi / N_DIPOLES));
ring_angle = 2 * pi * (0:N_DIPOLES - 1).' / N_DIPOLES;
ring_wavelengths = ring_radius * [cos(ring_angle), sin(ring_angle), zeros(N_DIPOLES, 1)];

side = SPACING_WAVELENGTHS * ((0:N_PATCHES_SIDE - 1) - (N_PATCHES_SIDE - 1) / 2);
[patch_x, patch_y] = ndgrid(side, side);
patch_wavelengths = [patch_x(:), patch_y(:), zeros(N_PATCHES_SIDE ^ 2, 1)];

% ────────────────────────── WRITE ─────────────────────────────────

[dipole_theta, dipole_phi] = dipole_field(theta_deg, phi_deg);
[patch_theta, patch_phi] = patch_field(theta_deg, phi_deg);
arrays = {'synthetic_dipole_line_8', line_wavelengths, dipole_theta, dipole_phi; ...
          'synthetic_dipole_ring_8', ring_wavelengths, dipole_theta, dipole_phi; ...
          'synthetic_patch_4x4', patch_wavelengths, patch_theta, patch_phi};

repo = fullfile(fileparts(mfilename('fullpath')), '..', '..', '..');
for a = 1:size(arrays, 1)
    [name, positions, e_theta, e_phi] = arrays{a, :};
    folder = fullfile(repo, 'data', name);
    if ~exist(folder, 'dir')
        mkdir(folder);
    end
    [e_theta, e_phi, peak_dbi] = to_field_strength(e_theta, e_phi, theta_deg, phi_deg);
    for n = 1:size(positions, 1)
        % Geometry: an element at r_n is ahead of one at the origin by k r_n . u.
        path_wavelengths = positions(n, 1) * sind(theta_deg) .* cosd(phi_deg) + ...
                           positions(n, 2) * sind(theta_deg) .* sind(phi_deg) + ...
                           positions(n, 3) * cosd(theta_deg);
        phase = exp(1i * 2 * pi * path_wavelengths);
        phase(:, end) = phase(:, 1);        % the seam: phi = 360 is phi = 0, to the bit
        write_ffs(fullfile(folder, sprintf('farfield_source_(f=%g)_[%d].ffs', CARRIER_HZ / 1e6, n)), ...
                  theta_deg, phi_deg, e_theta .* phase, e_phi .* phase, CARRIER_HZ);
    end
    copyfile(folder, fullfile(repo, 'Milestone 8', 'examples', name));
    span_m = max(max(positions, [], 1) - min(positions, [], 1)) * wavelength_m;
    fprintf('%s: %d elements, element gain %.2f dBi, %.0f mm across\n', name, size(positions, 1), ...
            peak_dbi, 1e3 * span_m);
end
end

% ────────────────────────── ELEMENT PATTERNS ──────────────────────

function [e_theta, e_phi] = dipole_field(theta_deg, phi_deg)
% A z-directed half-wave dipole, peak 1, on the (theta x phi) grid.
amplitude = cos(pi / 2 * cosd(theta_deg)) ./ sind(theta_deg);
amplitude(sind(theta_deg) == 0) = 0;        % 0/0 on the axis; the limit is 0
amplitude = max(amplitude, floor_amplitude());
e_theta = repmat(amplitude, 1, numel(phi_deg));
e_phi = zeros(size(e_theta));
end

function [e_theta, e_phi] = patch_field(theta_deg, phi_deg)
% An x-polarized cavity-model patch facing +z, peak 1, on the (theta x phi) grid.
RELATIVE_PERMITTIVITY = 2.2;                % a common PTFE laminate
PATCH_FRONT_TO_BACK_DB = 20;
HORIZON_STEP_DEG = [80, 100];               % the front pattern ends, the back one begins

side_wavelengths = 1 / (2 * sqrt(RELATIVE_PERMITTIVITY));
u = sind(theta_deg) .* cosd(phi_deg);
v = sind(theta_deg) .* sind(phi_deg);
slot = side_wavelengths * v;
slot_pattern = sin(pi * slot) ./ (pi * slot);
slot_pattern(slot == 0) = 1;
pattern = cos(pi * side_wavelengths * u) .* slot_pattern;

% Ludwig-3 components (x reference) of E_theta = F cos(phi), E_phi = -F |cos(theta)| sin(phi).
% |cos| mirrors the front pattern behind the ground plane.
obliquity = abs(cosd(theta_deg));
copol = pattern .* (cosd(phi_deg) .^ 2 + obliquity .* sind(phi_deg) .^ 2);
cross = pattern .* sind(phi_deg) .* cosd(phi_deg) .* (1 - obliquity);

% The finite ground plane: 1 in front, the back lobe's level behind, a half cosine between.
back = 10 ^ (-PATCH_FRONT_TO_BACK_DB / 20);
progress = min(max((theta_deg - HORIZON_STEP_DEG(1)) / diff(HORIZON_STEP_DEG), 0), 1);
screen = back + (1 - back) * (1 + cos(pi * progress)) / 2;
copol = max(copol .* screen, floor_amplitude());
cross = cross .* screen;

e_theta = copol .* cosd(phi_deg) + cross .* sind(phi_deg);
e_phi = -copol .* sind(phi_deg) + cross .* cosd(phi_deg);
end

function amplitude = floor_amplitude()
FLOOR_DB = -60;                             % below the element's peak
amplitude = 10 ^ (FLOOR_DB / 20);
end

% ────────────────────────── UNITS AND FILES ───────────────────────

function [e_theta, e_phi, peak_dbi] = to_field_strength(e_theta, e_phi, theta_deg, phi_deg)
% Scale a pattern to V/m at 1 m for a lossless, matched element fed INPUT_POWER_W:
% the power through the sphere, |E|^2 / (2 eta0) integrated, equals the input.
FREE_SPACE_IMPEDANCE_OHM = 376.730313;
power = abs(e_theta) .^ 2 + abs(e_phi) .^ 2;
once = power(:, 1:end - 1);                 % phi = 360 repeats phi = 0
cell_sr = deg2rad(theta_deg(2) - theta_deg(1)) * deg2rad(phi_deg(2) - phi_deg(1));
radiated = sum(sum(once .* sind(theta_deg))) * cell_sr / (2 * FREE_SPACE_IMPEDANCE_OHM);
scale = sqrt(input_power_w() / radiated);
e_theta = scale * e_theta;
e_phi = scale * e_phi;
peak_dbi = 10 * log10(max(power(:)) * scale ^ 2 * 2 * pi / (FREE_SPACE_IMPEDANCE_OHM * input_power_w()));
end

function power_w = input_power_w()
power_w = 0.5;                              % CST's default stimulated power
end

function write_ffs(file_path, theta_deg, phi_deg, e_theta, e_phi, frequency_hz)
% One far-field source file in CST's layout (version 3.0), theta the fast axis.
file = fopen(file_path, 'w');
if file < 0
    error('make_ideal_arrays:Write', 'Cannot write %s', file_path);
end
closer = onCleanup(@() fclose(file));
header = {'// CST Farfield Source File', ' ', ...
    '// Synthetic: closed-form pattern written by make_ideal_arrays.m, not a CST result', ' ', ...
    '// Version:', '3.0 ', '', '// Data Type', 'Farfield ', '', '// #Frequencies', '1 ', '', ...
    '// Position', '0.000000e+00 0.000000e+00 0.000000e+00 ', '', ...
    '// zAxis', '0.000000e+00 0.000000e+00 1.000000e+00 ', '', ...
    '// xAxis', '1.000000e+00 0.000000e+00 0.000000e+00 ', '', ...
    '// Radiated/Accepted/Stimulated Power , Frequency ', ...
    sprintf('%.6e ', input_power_w()), sprintf('%.6e ', input_power_w()), ...
    sprintf('%.6e ', input_power_w()), sprintf('%.6e ', frequency_hz), '', '', ...
    '// >> Total #phi samples, total #theta samples', ...
    sprintf('%d %d', numel(phi_deg), numel(theta_deg)), '', ...
    '// >> Phi, Theta, Re(E_Theta), Im(E_Theta), Re(E_Phi), Im(E_Phi): '};
fprintf(file, '%s\r\n', header{:});
[phi_grid, theta_grid] = meshgrid(phi_deg, theta_deg);
rows = [phi_grid(:), theta_grid(:), real(e_theta(:)), imag(e_theta(:)), real(e_phi(:)), imag(e_phi(:))];
fprintf(file, '%8.3f  %8.3f  %15.8e  %15.8e  %15.8e  %15.8e\r\n', rows.');
end
