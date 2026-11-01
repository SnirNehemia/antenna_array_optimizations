function array = add_sweep_patterns(array, sweep_patterns, sweep_frequencies_hz, sweep_theta_deg, sweep_phi_deg)
% ══════════════════════════════════════════════════════════════════
% ADD_SWEEP_PATTERNS
% Give a wideband array its measured band: CST patterns at several frequencies.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   array = ADD_SWEEP_PATTERNS(array, sweep_patterns, sweep_frequencies_hz, ...
%                              sweep_theta_deg, sweep_phi_deg)
%
%   Call it on an array that already went through add_wideband_geometry, with
%   the outputs of load_ffs_sweep. From then on wideband_steering interpolates
%   the measured patterns instead of applying the linear-phase model, so every
%   function that takes the array -- the algorithms, the oracles, the packet
%   simulator, the scoring -- sees the measured band without change.
%
%   Adds  sweep_patterns    (n_freq x n_el x n_theta x n_phi), unchanged;
%         sweep_offsets_hz  (n_freq x 1), frequencies minus carrier_hz.
%   The phase centres stay in the struct, so removing the two fields
%   (rmfield) gives the linear-phase model back for a side-by-side run.
%
%   CHECKS, each an error: the sweep holds the array's carrier frequency; it
%   has at least three frequencies, ascending; same elements and angle grid as
%   the array; and its carrier-frequency pattern IS the array's pattern (same
%   array, same component, same units) to 1e-6 relative.
%
%   Inputs:
%       array                : struct from make_array + add_wideband_geometry.
%       sweep_patterns       : (n_freq x n_el x n_theta x n_phi) complex, from
%                              load_ffs_sweep. Units: sqrt(realized gain).
%       sweep_frequencies_hz : (n_freq x 1) ascending. Units: Hz.
%       sweep_theta_deg      : (n_theta x 1). Units: degrees.
%       sweep_phi_deg        : (n_phi x 1).   Units: degrees.
%
%   Outputs:
%       array : the same struct with the two fields above.

MIN_FREQUENCIES = 3;
FREQUENCY_TOLERANCE_HZ = 1;
CARRIER_MATCH_TOLERANCE = 1e-6;     % relative, max over the cube

if ~isfield(array, 'carrier_hz')
    error('add_sweep_patterns:NoGeometry', ...
        'Call add_wideband_geometry first: the array has no carrier_hz.');
end
frequencies_hz = sweep_frequencies_hz(:);
if numel(frequencies_hz) < MIN_FREQUENCIES || any(diff(frequencies_hz) <= 0)
    error('add_sweep_patterns:BadFrequencies', ...
        'The sweep needs at least %d ascending frequencies; got %s Hz.', ...
        MIN_FREQUENCIES, mat2str(frequencies_hz.'));
end
carrier_index = find(abs(frequencies_hz - array.carrier_hz) <= FREQUENCY_TOLERANCE_HZ);
if isempty(carrier_index)
    error('add_sweep_patterns:NoCarrier', ...
        'The sweep (%g..%g MHz) does not contain the array''s carrier %g MHz.', ...
        frequencies_hz(1) / 1e6, frequencies_hz(end) / 1e6, array.carrier_hz / 1e6);
end
if size(sweep_patterns, 1) ~= numel(frequencies_hz) || size(sweep_patterns, 2) ~= array.n_elements
    error('add_sweep_patterns:BadShape', ...
        'sweep_patterns is %s; expected %d frequencies x %d elements x grid.', ...
        mat2str(size(sweep_patterns)), numel(frequencies_hz), array.n_elements);
end
if ~isequal(sweep_theta_deg(:), array.theta_deg(:)) || ~isequal(sweep_phi_deg(:), array.phi_deg(:))
    error('add_sweep_patterns:Grid', 'The sweep''s angle grid differs from the array''s.');
end

at_carrier = reshape(sweep_patterns(carrier_index, :, :, :), size(array.element_patterns));
difference = max(abs(at_carrier(:) - array.element_patterns(:)));
if difference > CARRIER_MATCH_TOLERANCE * max(abs(array.element_patterns(:)))
    error('add_sweep_patterns:NotTheSameArray', ...
        ['The sweep''s %g MHz pattern differs from the array''s (max difference %.3g). ' ...
         'Wrong folder, polarization component or export settings?'], ...
        array.carrier_hz / 1e6, difference);
end

array.sweep_patterns   = sweep_patterns;
array.sweep_offsets_hz = frequencies_hz - array.carrier_hz;
end
