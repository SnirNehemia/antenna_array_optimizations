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
%           sweep_patterns   : (n_freq x n_el x n_theta x n_phi), measured only.
%           sweep_offsets_hz : (n_freq x 1) from the carrier, measured only.
%           phase_centres_wavelengths : (n_el x 3), linear only.
%           phase_centre_coherence    : (n_el x 1), linear only (1 = a pure delay).
%           warnings         : {cell} of text.

% ────────────────────────── CONSTANTS ─────────────────────────────

MIN_SWEEP_FREQUENCIES = 3;          % a quadratic at least
FREQUENCY_TOLERANCE_HZ = 1;
CARRIER_MATCH_TOLERANCE = 1e-6;     % relative, max over the cube

% ────────────────────────── PATTERNS AT THE CARRIER ───────────────

[patterns, theta_deg, phi_deg, info] = load_element_patterns(array_cfg.folder, array_cfg.component);
if strcmp(info.format, 'ffs') && abs(info.frequency_hz - carrier_hz) > FREQUENCY_TOLERANCE_HZ
    error('array_load:Carrier', ['%s: the .ffs files are at %.6g MHz but carrier_hz is %.6g MHz. ' ...
          'The patterns must be exported at the carrier.'], array_cfg.name, info.frequency_hz / 1e6, ...
          carrier_hz / 1e6);
end
model = struct('name', array_cfg.name, 'folder', array_cfg.folder, 'component', array_cfg.component, ...
               'carrier_hz', carrier_hz, 'element_patterns', patterns, 'theta_deg', theta_deg, ...
               'phi_deg', phi_deg, 'n_elements', size(patterns, 1), 'band', '', ...
               'sweep_patterns', [], 'sweep_offsets_hz', [], 'phase_centres_wavelengths', [], ...
               'phase_centre_coherence', [], 'warnings', {info.warnings});

% ────────────────────────── THE BAND ──────────────────────────────

if isempty(array_cfg.sweep_folder)
    model.band = 'linear';
    [model.phase_centres_wavelengths, model.phase_centre_coherence] = ...
        fit_phase_centres(patterns, theta_deg, phi_deg);
    return
end

model.band = 'measured';
sweep = load_cst_sweep(array_cfg.sweep_folder, array_cfg.component);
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
