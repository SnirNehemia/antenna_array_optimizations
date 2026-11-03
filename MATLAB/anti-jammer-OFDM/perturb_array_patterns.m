function truth = perturb_array_patterns(array, knobs, seed)
% ══════════════════════════════════════════════════════════════════
% PERTURB_ARRAY_PATTERNS
% One hardware build: the array's patterns with a frozen calibration error.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   truth = PERTURB_ARRAY_PATTERNS(array, knobs, seed)
%
%   [C2] The receiver is calibrated on the clean patterns; the hardware it
%   runs on is not quite that. The returned TRUTH array is for the simulator,
%   the oracles and the scorers only (run_ofdm_closed_loop's truth_array).
%   The algorithms keep the clean array.
%
%       e_true_n(theta, phi, f) = e_n(theta, phi, f) . g_n . (1 + sigma . z_n(theta, phi))
%       g_n = 10^(b_dB,n / 20) . exp(j b_deg,n),   b_dB ~ N(0, gain_rms_db),
%                                                  b_deg ~ N(0, phase_rms_deg)
%
%   MULTIPLICATIVE, so the error scales with the pattern: an additive error
%   of the same size would swamp the pattern in its deep nulls. Only the
%   SPREAD of the bias is a knob: a factor common to all elements cancels in
%   every SINR and MER.
%
%   z_n is unit-variance circular complex Gaussian, smooth over the sphere:
%   corr(z(u), z(v)) = exp(-|u - v|^2 / (2 l^2)), |u - v| the chord between
%   the two directions (= the angle in radians, to 1.5 % at 20 deg), l =
%   correlation_deg. It is built as a sum of Gaussian bumps of width l/sqrt(2)
%   on quasi-uniform centres (Fibonacci sphere), normalised point by point to
%   unit variance. Isotropic and single-valued at the poles, which a separable
%   smoothing on the (theta, phi) grid is not.
%
%   FROZEN AND BAND-FLAT. One draw multiplies the carrier pattern and every
%   node of the CST sweep alike: the band is 0.8 % wide.
%
%   PAIRED ACROSS KNOBS. The same seed draws the same normals whatever the
%   knobs, so a knob sweep scales one fixed hardware shape. All knobs zero
%   (sigma_db = -Inf) returns the array unchanged.
%
%   Inputs:
%       array : make_array + add_wideband_geometry (+ add_sweep_patterns).
%       knobs : struct, every field required:
%           phase_rms_deg   : per-element phase bias spread.    Units: deg.
%           gain_rms_db     : per-element gain bias spread.     Units: dB.
%           sigma_db        : RMS relative pattern error, 20 log10(sigma);
%                             -Inf for none.                    Units: dB.
%           correlation_deg : l, angular correlation length.    Units: deg.
%       seed  : integer; one hardware build.
%
%   Outputs:
%       truth : the array with element_patterns (and sweep_patterns) perturbed.

% ────────────────────────── CONSTANTS ─────────────────────────────

% Bump-centre spacing as a fraction of the bump width: dense enough that the
% discrete sum has the continuum's correlation (checked in the test).
CENTRE_SPACING_PER_WIDTH = 0.25;

REQUIRED = {'phase_rms_deg', 'gain_rms_db', 'sigma_db', 'correlation_deg'};
for r = 1:numel(REQUIRED)
    if ~isfield(knobs, REQUIRED{r})
        error('perturb_array_patterns:MissingKnob', 'knobs.%s is required.', REQUIRED{r});
    end
end
if knobs.phase_rms_deg < 0 || knobs.gain_rms_db < 0 || ~(knobs.correlation_deg > 0)
    error('perturb_array_patterns:BadKnob', ...
        'RMS spreads must be >= 0 and correlation_deg > 0; got %g deg, %g dB, l = %g deg.', ...
        knobs.phase_rms_deg, knobs.gain_rms_db, knobs.correlation_deg);
end

truth = array;
if knobs.phase_rms_deg == 0 && knobs.gain_rms_db == 0 && knobs.sigma_db == -Inf
    return
end

% ── the draws, in a fixed order whatever the knobs ──
n_el = array.n_elements;
bump_width_rad = deg2rad(knobs.correlation_deg) / sqrt(2);
n_centres = ceil(4 * pi / (CENTRE_SPACING_PER_WIDTH * bump_width_rad) ^ 2);
stream = RandStream('mt19937ar', 'Seed', seed);
gain_normals  = randn(stream, n_el, 1);
phase_normals = randn(stream, n_el, 1);
coefficients  = (randn(stream, n_centres, n_el) + 1j * randn(stream, n_centres, n_el)) / sqrt(2);

bias = 10 .^ (knobs.gain_rms_db * gain_normals / 20) .* exp(1j * deg2rad(knobs.phase_rms_deg) * phase_normals);
multiplier = repmat(bias, [1, numel(array.theta_deg), numel(array.phi_deg)]);   % (n_el x n_theta x n_phi)

sigma = 10 ^ (knobs.sigma_db / 20);
if sigma > 0
    centres = fibonacci_sphere(n_centres);                                    % (n_centres x 3)
    phi_rad = deg2rad(array.phi_deg(:));
    for t = 1:numel(array.theta_deg)
        theta_rad = deg2rad(array.theta_deg(t));
        directions = [sin(theta_rad) * cos(phi_rad), sin(theta_rad) * sin(phi_rad), ...
                      cos(theta_rad) * ones(size(phi_rad))];                  % (n_phi x 3)
        chord_squared = max(2 - 2 * directions * centres.', 0);
        bumps = exp(-chord_squared / (2 * bump_width_rad ^ 2));               % (n_phi x n_centres)
        field = (bumps * coefficients) ./ sqrt(sum(bumps .^ 2, 2));           % (n_phi x n_el), unit variance
        multiplier(:, t, :) = multiplier(:, t, :) .* reshape((1 + sigma * field).', [n_el, 1, numel(phi_rad)]);
    end
end

truth.element_patterns = array.element_patterns .* multiplier;
if isfield(array, 'sweep_patterns')
    for k = 1:size(array.sweep_patterns, 1)
        truth.sweep_patterns(k, :, :, :) = reshape( ...
            reshape(array.sweep_patterns(k, :, :, :), size(multiplier)) .* multiplier, ...
            [1, size(multiplier)]);
    end
end
end

function points = fibonacci_sphere(n)
% Quasi-uniform unit vectors on the sphere (golden-angle spiral).
k = (0:n - 1).';
z = 1 - (2 * k + 1) / n;
azimuth = k * pi * (3 - sqrt(5));
radius = sqrt(1 - z .^ 2);
points = [radius .* cos(azimuth), radius .* sin(azimuth), z];
end
