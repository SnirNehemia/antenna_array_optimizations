function model = array_load(array_cfg, carrier_hz)
% ══════════════════════════════════════════════════════════════════
% ARRAY_LOAD
% Build the array model: what the receiver knows about its own antenna,
% on the full theta x phi grid and across the band.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   model = ARRAY_LOAD(array_cfg, carrier_hz)
%
%   THE PATTERNS. One polarization component of the CST exports at the
%   carrier, in sqrt(realized gain) (load_element_patterns).
%
%   THE BAND, one of two models (band_steering):
%     - 'measured': a CST sweep is given. Its frequencies must include the
%       carrier, and its carrier pattern must equal the exports' (same
%       array, component and settings), or loading stops with the reason.
%     - 'linear': no sweep. Each element's phase centre is fitted from its
%       own pattern (fit_phase_centres), and the band is a true time delay
%       per element.
%
%   ONE FOLDER OR TWO. The sweep is either its own folder (sweep_folder) or
%   the array folder itself: when the array folder's file names give more
%   than one frequency (folder_frequencies), the carrier's files are the
%   pattern and the whole folder is the sweep. sweep_folder must then be
%   empty or that same folder, since an array has one sweep.
%
%   THE MODEL HOLDS NOTHING ABOUT THE JAMMER OR THE SCENARIO: it can be
%   handed to any method. hardware_build makes the simulated truth from it.
%
%   Inputs:
%       array_cfg  : one entry of validate_config's cfg.arrays (name, folder,
%                    sweep_folder ('' for none), component).
%       carrier_hz : the channel's centre frequency. Units: Hz.
%
%   Outputs:
%       model : struct with fields
%           name, folder, component, carrier_hz
%           element_patterns : (n_elements x n_theta x n_phi) complex.
%           theta_deg, phi_deg : (n x 1) grids. Units: degrees.
%           n_elements
%           band             : 'measured' | 'linear'.
%           band_source      : 'sweep folder' | 'array folder' | '' (linear).
%           sweep_patterns   : (n_freq x n_el x n_theta x n_phi), measured only.
%           sweep_offsets_hz : (n_freq x 1) from the carrier, measured only.
%           phase_centres_wavelengths : (n_el x 3), linear only.
%           phase_centre_coherence    : (n_el x 1), linear only (1 = a pure delay).
%           power_is_assumed : true when the exports do not record the power fed
%                              to each port, so the gain assumes CST's default.
%           warnings         : {cell} of text.

% ────────────────────────── CONSTANTS ─────────────────────────────

MIN_SWEEP_FREQUENCIES = 3;          % a quadratic at least
FREQUENCY_TOLERANCE_HZ = 1;
CARRIER_MATCH_TOLERANCE = 1e-6;     % relative, max over the cube

% ────────────────────────── ONE FOLDER OR TWO ─────────────────────

[file_hz, listing] = folder_frequencies(array_cfg.folder);
named_hz = unique(file_hz(~isnan(file_hz)));
one_folder = numel(named_hz) > 1;
sweep_folder = array_cfg.sweep_folder;
source = array_cfg.folder;
at_carrier = abs(file_hz - carrier_hz) <= FREQUENCY_TOLERANCE_HZ;
if ~isempty(named_hz) && ~any(at_carrier)               % one frequency or several
    error('array_load:FolderCarrier', ['%s: the folder''s exports (%g..%g MHz) do not include the ' ...
          'carrier, %g MHz.'], array_cfg.name, named_hz(1) / 1e6, named_hz(end) / 1e6, carrier_hz / 1e6);
end
if one_folder
    if any(isnan(file_hz))
        error('array_load:FolderNames', ['%s: the folder holds exports at %d frequencies, so every file ' ...
              'needs its frequency in its name, as CST writes it: "(f=2400)". %d have none.'], ...
              array_cfg.name, numel(named_hz), sum(isnan(file_hz)));
    end
    if ~isempty(sweep_folder) && ~strcmpi(full_path(sweep_folder), full_path(array_cfg.folder))
        error('array_load:TwoSweeps', ['%s: the array folder holds exports at %d frequencies (%g..%g MHz), ' ...
              'so it is the sweep itself. Set sweep_folder: null, or put the carrier''s files alone ' ...
              'in the array folder.'], array_cfg.name, numel(named_hz), named_hz(1) / 1e6, named_hz(end) / 1e6);
    end
    source = listing(at_carrier);
    sweep_folder = array_cfg.folder;
end

% ────────────────────────── PATTERNS AT THE CARRIER ───────────────

[patterns, theta_deg, phi_deg, info] = load_element_patterns(source, array_cfg.component);
if strcmp(info.format, 'ffs') && abs(info.frequency_hz - carrier_hz) > FREQUENCY_TOLERANCE_HZ
    error('array_load:Carrier', ['%s: the .ffs files are at %.6g MHz but carrier_hz is %.6g MHz. ' ...
          'The patterns must be exported at the carrier.'], array_cfg.name, info.frequency_hz / 1e6, ...
          carrier_hz / 1e6);
end
model = struct('name', array_cfg.name, 'folder', array_cfg.folder, 'component', array_cfg.component, ...
               'carrier_hz', carrier_hz, 'element_patterns', patterns, 'theta_deg', theta_deg, ...
               'phi_deg', phi_deg, 'n_elements', size(patterns, 1), 'band', '', 'band_source', '', ...
               'sweep_patterns', [], 'sweep_offsets_hz', [], 'phase_centres_wavelengths', [], ...
               'phase_centre_coherence', [], 'power_is_assumed', info.power_is_assumed, ...
               'warnings', {info.warnings});

% ────────────────────────── THE BAND ──────────────────────────────

if isempty(sweep_folder)
    model.band = 'linear';
    [model.phase_centres_wavelengths, model.phase_centre_coherence] = ...
        fit_phase_centres(patterns, theta_deg, phi_deg);
    return
end

model.band = 'measured';
model.band_source = pick_text(one_folder, 'array folder', 'sweep folder');
sweep = load_cst_sweep(sweep_folder, array_cfg.component);
frequencies_hz = sweep.frequencies_hz(:);
if numel(frequencies_hz) < MIN_SWEEP_FREQUENCIES
    error('array_load:Sweep', '%s: the sweep needs at least %d frequencies; it has %d.', ...
          array_cfg.name, MIN_SWEEP_FREQUENCIES, numel(frequencies_hz));
end
carrier_index = find(abs(frequencies_hz - carrier_hz) <= FREQUENCY_TOLERANCE_HZ);
if isempty(carrier_index)
    error('array_load:SweepCarrier', '%s: the sweep (%g..%g MHz) does not contain the carrier %g MHz.', ...
          array_cfg.name, frequencies_hz(1) / 1e6, frequencies_hz(end) / 1e6, carrier_hz / 1e6);
end
if size(sweep.patterns, 2) ~= model.n_elements
    error('array_load:SweepElements', '%s: the sweep has %d elements, the exports %d.', ...
          array_cfg.name, size(sweep.patterns, 2), model.n_elements);
end
if ~isequal(sweep.theta_deg(:), theta_deg(:)) || ~isequal(sweep.phi_deg(:), phi_deg(:))
    error('array_load:SweepGrid', '%s: the sweep''s angle grid differs from the exports''.', array_cfg.name);
end
at_carrier = reshape(sweep.patterns(carrier_index, :, :, :), size(patterns));
difference = max(abs(at_carrier(:) - patterns(:)));
if difference > CARRIER_MATCH_TOLERANCE * max(abs(patterns(:)))
    error('array_load:NotTheSameArray', ['%s: the sweep''s %g MHz pattern differs from the ' ...
          'exports (max difference %.3g). Wrong folder, component or export settings?'], ...
          array_cfg.name, carrier_hz / 1e6, difference);
end
model.sweep_patterns = sweep.patterns;
model.sweep_offsets_hz = frequencies_hz - carrier_hz;
model.warnings = unique([model.warnings, sweep.warnings], 'stable');
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function text = pick_text(condition, if_true, if_false)
% One of two texts. [MATLAB] stands in for a conditional expression.
if condition
    text = if_true;
else
    text = if_false;
end
end
