function vectors = band_steering(model, theta_deg, phi_deg, frequency_offsets_hz)
% ══════════════════════════════════════════════════════════════════
% BAND_STEERING
% The array's response to one direction at every requested frequency in
% the band.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   vectors = BAND_STEERING(model, theta_deg, phi_deg, frequency_offsets_hz)
%
%   MEASURED BAND (model.band 'measured', a CST sweep). The element vector at
%   the direction is read at every swept frequency and interpolated in
%   frequency by the polynomial through all of them (Lagrange). Element match,
%   pattern drift and coupling are all in it. Between swept points this
%   matches CST to -79 dB in the worst direction (run_sweep_validation).
%   Offsets outside the sweep are an error: a polynomial is never
%   extrapolated (it leaves the data fast).
%
%   LINEAR PHASE (model.band 'linear', one frequency). The pattern is held at
%   its carrier value and only its geometric part scales with frequency, a
%   true time delay per element from its fitted phase centre d_n:
%       e_n(f) = e_n(f0) exp( j 2 pi (f - f0)/f0 d_n . u )
%   Good for most directions, but it limits a null to about -33 dB at the
%   channel edge, and it explains little of a band shape that is not a delay.
%
%   At offset 0 both return steering(model, ...) exactly.
%
%   Inputs:
%       model                : struct from array_load (or a truth).
%       theta_deg, phi_deg   : the direction. Units: degrees.
%       frequency_offsets_hz : (1 x n_freq) offsets from the carrier. Units: Hz.
%
%   Outputs:
%       vectors : (n_elements x n_freq) complex. Units: sqrt(realized gain).

switch model.band
    case 'measured'
        vectors = swept(model, theta_deg, phi_deg, frequency_offsets_hz);
    case 'linear'
        centre = steering(model, theta_deg, phi_deg);
        % The grid point steering snapped to, so the delay and the pattern
        % describe one direction.
        [~, theta_index] = min(abs(model.theta_deg - theta_deg));
        [~, phi_index] = min(abs(model.phi_deg - phi_deg));
        theta = model.theta_deg(theta_index);
        phi = model.phi_deg(phi_index);
        direction = [sind(theta) * cosd(phi); sind(theta) * sind(phi); cosd(theta)];
        path_wavelengths = model.phase_centres_wavelengths * direction;          % (n x 1)
        relative_frequency = frequency_offsets_hz(:).' / model.carrier_hz;       % (1 x n_freq)
        vectors = centre .* exp(1i * 2 * pi * path_wavelengths * relative_frequency);
    otherwise
        error('band_steering:Band', 'Unknown band model ''%s''.', model.band);
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function vectors = swept(model, theta_deg, phi_deg, frequency_offsets_hz)
% The element vector at the direction, interpolated across the CST sweep.
RANGE_TOLERANCE_HZ = 1;
nodes_hz = model.sweep_offsets_hz(:);                       % (n_freq x 1)
offsets_hz = frequency_offsets_hz(:).';                     % (1 x n_target)
if min(offsets_hz) < nodes_hz(1) - RANGE_TOLERANCE_HZ || max(offsets_hz) > nodes_hz(end) + RANGE_TOLERANCE_HZ
    error('band_steering:OutsideSweep', ['Frequencies %.4g..%.4g MHz from the carrier lie ' ...
          'outside the CST sweep (%.4g..%.4g MHz). The band model never extrapolates. Export a ' ...
          'sweep that covers the channel, or set sweep_folder: null to use the linear-phase ' ...
          'model over the whole band.'], min(offsets_hz) / 1e6, max(offsets_hz) / 1e6, ...
          nodes_hz(1) / 1e6, nodes_hz(end) / 1e6);
end
[~, theta_index] = min(abs(model.theta_deg(:) - theta_deg));
[~, phi_index] = min(abs(model.phi_deg(:) - phi_deg));
% (n_freq x n_el) -> (n_el x n_freq). [MATLAB] trailing singleton dims drop here.
nodes = model.sweep_patterns(:, :, theta_index, phi_index).';

% Lagrange weights, one column per requested offset; nodes in MHz so the
% products stay near unity. At a node the weights are exactly 0 and 1.
nodes_mhz = nodes_hz / 1e6;
offsets_mhz = offsets_hz / 1e6;
n_freq = numel(nodes_mhz);
weights = ones(n_freq, numel(offsets_mhz));
for k = 1:n_freq
    for m = [1:k - 1, k + 1:n_freq]
        weights(k, :) = weights(k, :) .* (offsets_mhz - nodes_mhz(m)) / (nodes_mhz(k) - nodes_mhz(m));
    end
end
vectors = nodes * weights;
end
