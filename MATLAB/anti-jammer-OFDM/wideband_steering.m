function steering = wideband_steering(array, look_theta_deg, look_phi_deg, frequency_offsets_hz)
% ══════════════════════════════════════════════════════════════════
% WIDEBAND_STEERING
% The array's response to one direction, at every frequency in the band.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   steering = WIDEBAND_STEERING(array, look_theta_deg, look_phi_deg, ...
%                                frequency_offsets_hz)
%
%   THE LINEAR-PHASE APPROXIMATION. The CST pattern is known at the carrier
%   f0 only. Its geometric part, exp(j 2 pi d_n . u) with d_n in wavelengths,
%   scales with frequency; everything else -- the element's own gain and phase
%   pattern -- is held at its f0 value:
%
%       e_n(f) = e_n(f0) * exp( j 2 pi (f - f0)/f0 * d_n . u )
%
%   This is exactly a true time delay d_n . u / c per element, which is what a
%   plane wave sweeping across the aperture is. What it leaves out is the
%   element's own frequency response (match, pattern drift across 20 MHz),
%   which a multi-frequency CST export would supply.
%
%   At frequency_offsets_hz = 0 this returns steering_vector(...) exactly, so a
%   zero-bandwidth run reproduces the narrowband antijam_clear numbers.
%
%   MEASURED BAND, WHEN THERE IS ONE. If the array carries a CST frequency
%   sweep (add_sweep_patterns), the approximation above is not used at all. The
%   element vector at the look direction is read at every swept frequency and
%   interpolated in frequency by the polynomial through all of them (Lagrange,
%   degree n_freq - 1). No delay model and no fitted phase centres are involved,
%   so element match, pattern drift and the frequency dependence of coupling
%   are all in it. Against irregular_array_4's CST sweep, a quadratic through
%   three frequencies predicts the ones between them to -80 dB or better where
%   the linear-phase model reaches -33 dB at the band edge (run_sweep_validation).
%   Offsets outside the swept range are an error, never extrapolated: a
%   polynomial leaves the data fast.
%
%   Inputs:
%       array                : struct from make_array, with the OFDM fields
%                              added by add_wideband_geometry
%                              (phase_centres_wavelengths, carrier_hz), and
%                              optionally the sweep from add_sweep_patterns.
%       look_theta_deg       : elevation. Units: degrees.
%       look_phi_deg         : azimuth.   Units: degrees.
%       frequency_offsets_hz : (1 x n_freq) offsets from the carrier. Units: Hz.
%
%   Outputs:
%       steering : (n_elements x n_freq) complex. Units: sqrt(realized gain).

if isfield(array, 'sweep_patterns')
    steering = swept_steering(array, look_theta_deg, look_phi_deg, frequency_offsets_hz);
    return
end

centre = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                         look_theta_deg, look_phi_deg);

% The same grid point steering_vector snapped to, so the delay and the pattern
% describe one direction.
[~, theta_index] = min(abs(array.theta_deg - look_theta_deg));
[~, phi_index]   = min(abs(array.phi_deg   - look_phi_deg));
theta = array.theta_deg(theta_index);
phi   = array.phi_deg(phi_index);
direction = [sind(theta) * cosd(phi); sind(theta) * sind(phi); cosd(theta)];

path_wavelengths = array.phase_centres_wavelengths * direction;          % (n x 1)
relative_frequency = frequency_offsets_hz(:).' / array.carrier_hz;         % (1 x n_freq)

steering = centre .* exp(1i * 2 * pi * path_wavelengths * relative_frequency);
end


% ────────────────────────── HELPERS ───────────────────────────────

function steering = swept_steering(array, look_theta_deg, look_phi_deg, frequency_offsets_hz)
% The element vector at the look direction, interpolated across the CST sweep.

% Offsets farther outside the swept range than this are an error. Units: Hz.
RANGE_TOLERANCE_HZ = 1;

nodes_hz   = array.sweep_offsets_hz(:);                    % (n_freq x 1)
offsets_hz = frequency_offsets_hz(:).';                    % (1 x n_target)
if min(offsets_hz) < nodes_hz(1) - RANGE_TOLERANCE_HZ || max(offsets_hz) > nodes_hz(end) + RANGE_TOLERANCE_HZ
    error('wideband_steering:OutsideSweep', ...
        ['Requested offsets %.4g..%.4g MHz lie outside the CST sweep %.4g..%.4g MHz ' ...
         'from the carrier. Extrapolating a polynomial is not done; export more frequencies.'], ...
        min(offsets_hz) / 1e6, max(offsets_hz) / 1e6, nodes_hz(1) / 1e6, nodes_hz(end) / 1e6);
end

theta_index = nearest_index(array.theta_deg, look_theta_deg);
phi_index   = nearest_index(array.phi_deg,   look_phi_deg);
% (n_freq x n_el) -> (n_el x n_freq). [MATLAB] trailing singleton dims drop here.
vectors = array.sweep_patterns(:, :, theta_index, phi_index).';

% Lagrange weights, one column per requested offset. Nodes in MHz, so the
% products stay near unity. At a node the weights are exactly 0 and 1.
nodes_mhz   = nodes_hz / 1e6;
offsets_mhz = offsets_hz / 1e6;
n_freq = numel(nodes_mhz);
weights = ones(n_freq, numel(offsets_mhz));
for k = 1:n_freq
    for m = [1:k - 1, k + 1:n_freq]
        weights(k, :) = weights(k, :) .* (offsets_mhz - nodes_mhz(m)) / (nodes_mhz(k) - nodes_mhz(m));
    end
end
steering = vectors * weights;
end
