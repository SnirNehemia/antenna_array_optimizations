function sweep = load_cst_sweep(sweep_folder, component_name)
% ══════════════════════════════════════════════════════════════════
% LOAD_CST_SWEEP
% One polarization component of an array at every frequency of a CST sweep.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   sweep = LOAD_CST_SWEEP(sweep_folder, component_name)
%
%   ONE FOLDER, ALL FREQUENCIES. The exports of every element at every swept
%   frequency, the frequency in MHz in the name and the element in brackets:
%       farfield_source_(f=2390)_[3].ffs
%       farfield (f=2390) [3]__name.txt
%   Each frequency is read by load_element_patterns, so the units are those
%   of a single-frequency folder.
%
%   THREE CHECKS, because a sweep can be wrong in ways one frequency cannot:
%     - the frequency in each .ffs header equals the one in its name;
%     - every frequency has the same elements and the same angle grid;
%     - the .ffs phase reference ("Position") is the same in every file. A
%       moving reference puts a frequency-dependent phase on every element,
%       which would look like a real delay.
%   .txt exports have no header: the frequency comes from the name alone.
%
%   Inputs:
%       sweep_folder   : the folder of the sweep's files.
%       component_name : 'Copol' | 'Cross' | 'Theta' | 'Phi'. Required.
%
%   Outputs:
%       sweep : struct with fields
%           patterns       : (n_freq x n_elements x n_theta x n_phi) complex.
%                            Units: sqrt(realized gain).
%           frequencies_hz : (n_freq x 1), ascending. Units: Hz.
%           theta_deg      : (n_theta x 1). Units: degrees.
%           phi_deg        : (n_phi x 1). Units: degrees.
%           warnings       : {cell} of text.

% ────────────────────────── CONSTANTS ─────────────────────────────

FREQUENCY_TOLERANCE_HZ = 1;
POSITION_TOLERANCE_M = 1e-9;

% ────────────────────────── INDEX THE FILES ───────────────────────

if ~exist(sweep_folder, 'dir')
    error('load_cst_sweep:NoFolder', 'Sweep folder not found: %s', sweep_folder);
end
listing = dir(fullfile(sweep_folder, '*.ffs'));
if isempty(listing)
    listing = dir(fullfile(sweep_folder, '*.txt'));
end
if isempty(listing)
    error('load_cst_sweep:NoFiles', 'No .ffs or .txt files in the sweep folder %s', sweep_folder);
end
file_mhz = zeros(numel(listing), 1);
element_id = zeros(numel(listing), 1);
for n = 1:numel(listing)
    tokens = regexp(listing(n).name, '\(f=([0-9.]+)\).*\[(\d+)\]', 'tokens', 'once');
    if isempty(tokens)
        error('load_cst_sweep:Name', ['%s: a sweep file name must hold "(f=<MHz>)" and ' ...
              '"[<element>]".'], listing(n).name);
    end
    file_mhz(n) = str2double(tokens{1});
    element_id(n) = str2double(tokens{2});
end
frequencies_mhz = unique(file_mhz);
n_freq = numel(frequencies_mhz);
if n_freq < 2
    error('load_cst_sweep:OneFrequency', ['%s holds one frequency only; a sweep needs at ' ...
          'least two. For one frequency, set sweep_folder: null.'], sweep_folder);
end
elements = unique(element_id);

% ────────────────────────── LOAD EACH FREQUENCY ───────────────────

sweep = struct('patterns', [], 'frequencies_hz', frequencies_mhz * 1e6, 'theta_deg', [], ...
               'phi_deg', [], 'warnings', {{}});
reference_position = [];
for k = 1:n_freq
    these = listing(file_mhz == frequencies_mhz(k));
    if ~isequal(sort(element_id(file_mhz == frequencies_mhz(k))), elements)
        error('load_cst_sweep:Elements', 'The elements at %g MHz differ from those at %g MHz.', ...
              frequencies_mhz(k), frequencies_mhz(1));
    end
    [cube, theta, phi, info] = load_element_patterns(these, component_name);
    if strcmp(info.format, 'ffs')
        if abs(info.frequency_hz - frequencies_mhz(k) * 1e6) > FREQUENCY_TOLERANCE_HZ
            error('load_cst_sweep:Frequency', 'The files named f=%g MHz say %.6g Hz in their header.', ...
                  frequencies_mhz(k), info.frequency_hz);
        end
        if isempty(reference_position)
            reference_position = info.position_m(1, :);
        end
        if max(max(abs(info.position_m - reference_position))) > POSITION_TOLERANCE_M
            error('load_cst_sweep:Reference', ['The Position (phase reference) header moves ' ...
                  'between frequencies: that would add a frequency-dependent phase to every element.']);
        end
    end
    if k == 1
        sweep.patterns = zeros([n_freq, size(cube)]);
        sweep.theta_deg = theta;
        sweep.phi_deg = phi;
        sweep.warnings = info.warnings;
    elseif ~isequal(theta, sweep.theta_deg) || ~isequal(phi, sweep.phi_deg)
        error('load_cst_sweep:Grid', 'The angle grid at %g MHz differs from the one at %g MHz.', ...
              frequencies_mhz(k), frequencies_mhz(1));
    end
    sweep.patterns(k, :, :, :) = reshape(cube, [1, size(cube)]);
end
end
