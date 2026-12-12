function array = add_wideband_geometry(array, phase_centres_wavelengths, carrier_hz, ofdm)
% ══════════════════════════════════════════════════════════════════
% ADD_WIDEBAND_GEOMETRY
% Give a narrowband antijam_clear array what it needs to span a band.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   array = ADD_WIDEBAND_GEOMETRY(array, phase_centres_wavelengths, ...
%                                 carrier_hz, ofdm)
%
%   Adds two fields and changes one. The array struct stays a valid
%   antijam_clear array, so every algorithm there takes it unchanged.
%
%   ADDED  phase_centres_wavelengths, carrier_hz -- read by wideband_steering.
%
%   CHANGED snapshots_per_step. antijam_clear draws K = 2 * n_elements samples
%   per step; here one step is one Wi-Fi packet and the receiver has every
%   sample of it (1760 at 20 data symbols). The detector's eigenvalue threshold
%   is a function of K (estimate_jammer_angle), so K must say how many samples
%   the covariance was really built from, or the threshold is wrong.
%
%   Passing zeros(n_elements, 3) as the phase centres makes the array exactly
%   narrowband -- every subcarrier sees the carrier's steering vector -- which
%   is the regression check against the antijam_clear numbers.
%
%   Inputs:
%       array                     : struct from make_array (antijam_clear).
%       phase_centres_wavelengths : (n_elements x 3) from estimate_phase_centres.
%                                   Units: wavelengths at carrier_hz.
%       carrier_hz                : frequency the CST patterns were exported at.
%                                   Units: Hz.
%       ofdm                      : struct from wifi_numerology.
%
%   Outputs:
%       array : the same struct with the fields above.

if size(phase_centres_wavelengths, 1) ~= array.n_elements || size(phase_centres_wavelengths, 2) ~= 3
    error('add_wideband_geometry:BadCentres', ...
        'phase_centres_wavelengths must be %d x 3; got %d x %d.', ...
        array.n_elements, size(phase_centres_wavelengths, 1), size(phase_centres_wavelengths, 2));
end
if ~(carrier_hz > 0)
    error('add_wideband_geometry:BadCarrier', 'carrier_hz must be positive; got %g.', carrier_hz);
end

array.phase_centres_wavelengths = phase_centres_wavelengths;
array.carrier_hz                = carrier_hz;
array.snapshots_per_step        = ofdm.packet_length;
end
