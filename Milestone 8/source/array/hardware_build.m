function truth = hardware_build(model, errors, seed)
% ══════════════════════════════════════════════════════════════════
% HARDWARE_BUILD
% One simulated hardware build: the array's patterns with a frozen
% calibration error. The truth for the simulator and the scorer only.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   truth = HARDWARE_BUILD(model, errors, seed)
%
%   The receiver is calibrated on the clean patterns (the model); the
%   hardware it runs on is not quite that:
%
%       e_true_n(theta, phi, f) = e_n(theta, phi, f) g_n (1 + sigma z_n(theta, phi))
%       g_n = 10^(b_dB,n / 20) exp(j b_deg,n),   b_dB ~ N(0, gain_rms_db),
%                                                b_deg ~ N(0, phase_rms_deg)
%
%   MULTIPLICATIVE, so the error scales with the pattern (an additive error
%   of the same size would swamp the pattern in its nulls). Only the spread
%   matters: a factor common to all elements cancels in every SINR and MER.
%
%   z_n is unit-variance circular complex Gaussian, smooth over the sphere:
%   corr(z(u), z(v)) = exp(-|u - v|^2 / (2 l^2)), |u - v| the chord between
%   the directions, l = correlation_deg. It is a sum of Gaussian bumps of
%   width l / sqrt(2) on quasi-uniform centres (Fibonacci sphere), normalised
%   point by point to unit variance: isotropic, and single-valued at the poles.
%
%   FROZEN AND BAND-FLAT: one draw multiplies the carrier pattern and every
%   node of the CST sweep alike (the band is 0.8 % wide). The same seed draws
%   the same normals whatever the error sizes, so changing a size scales one
%   fixed hardware shape. No error at all returns the model unchanged.
%
%   Inputs:
%       model  : struct from array_load.
%       errors : struct with fields phase_rms_deg (deg), gain_rms_db (dB),
%                pattern_noise_db (dB; -Inf for none), correlation_deg (deg).
%       seed   : integer, one hardware build.
%
%   Outputs:
%       truth : the model with element_patterns (and sweep_patterns) perturbed.

% ────────────────────────── CONSTANTS ─────────────────────────────

% Bump-centre spacing as a fraction of the bump width: dense enough that the
% discrete sum has the continuum's correlation.
CENTRE_SPACING_PER_WIDTH = 0.25;

% ────────────────────────── CHECKS ────────────────────────────────

if errors.phase_rms_deg < 0 || errors.gain_rms_db < 0 || ~(errors.correlation_deg > 0)
    error('hardware_build:Errors', ['RMS spreads must be >= 0 and the correlation length ' ...
          'positive; got %g deg, %g dB, %g deg.'], errors.phase_rms_deg, errors.gain_rms_db, ...
          errors.correlation_deg);
end
truth = model;
if errors.phase_rms_deg == 0 && errors.gain_rms_db == 0 && errors.pattern_noise_db == -Inf
    return
end

% ────────────────────────── THE DRAWS (fixed order) ───────────────

n_el = model.n_elements;
bump_width_rad = deg2rad(errors.correlation_deg) / sqrt(2);
n_centres = ceil(4 * pi / (CENTRE_SPACING_PER_WIDTH * bump_width_rad) ^ 2);
stream = RandStream('mt19937ar', 'Seed', seed);
gain_normals = randn(stream, n_el, 1);
phase_normals = randn(stream, n_el, 1);
coefficients = (randn(stream, n_centres, n_el) + 1j * randn(stream, n_centres, n_el)) / sqrt(2);

bias = 10 .^ (errors.gain_rms_db * gain_normals / 20) .* exp(1j * deg2rad(errors.phase_rms_deg) * phase_normals);
multiplier = repmat(bias, [1, numel(model.theta_deg), numel(model.phi_deg)]);   % (n_el x n_theta x n_phi)

% ────────────────────────── PATTERN NOISE ─────────────────────────

sigma = 10 ^ (errors.pattern_noise_db / 20);
if sigma > 0
    centres = fibonacci_sphere(n_centres);                                      % (n_centres x 3)
    phi_rad = deg2rad(model.phi_deg(:));
    for t = 1:numel(model.theta_deg)
        theta_rad = deg2rad(model.theta_deg(t));
        directions = [sin(theta_rad) * cos(phi_rad), sin(theta_rad) * sin(phi_rad), ...
                      cos(theta_rad) * ones(size(phi_rad))];                    % (n_phi x 3)
        chord_squared = max(2 - 2 * directions * centres.', 0);
        bumps = exp(-chord_squared / (2 * bump_width_rad ^ 2));                 % (n_phi x n_centres)
        field = (bumps * coefficients) ./ sqrt(sum(bumps .^ 2, 2));             % (n_phi x n_el), unit variance
        multiplier(:, t, :) = multiplier(:, t, :) .* reshape((1 + sigma * field).', [n_el, 1, numel(phi_rad)]);
    end
end

% ────────────────────────── APPLY ─────────────────────────────────

truth.element_patterns = model.element_patterns .* multiplier;
if strcmp(model.band, 'measured')
    for k = 1:size(model.sweep_patterns, 1)
        truth.sweep_patterns(k, :, :, :) = reshape( ...
            reshape(model.sweep_patterns(k, :, :, :), size(multiplier)) .* multiplier, ...
            [1, size(multiplier)]);
    end
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function points = fibonacci_sphere(n)
% Quasi-uniform unit vectors on the sphere (golden-angle spiral).
k = (0:n - 1).';
z = 1 - (2 * k + 1) / n;
azimuth = k * pi * (3 - sqrt(5));
radius = sqrt(1 - z .^ 2);
points = [radius .* cos(azimuth), radius .* sin(azimuth), z];
end
