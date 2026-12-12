% ══════════════════════════════════════════════════════════════════
% TEST_PERTURB_ARRAY_PATTERNS
% perturb_array_patterns: zero is identity, the draws have the asked spread.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% Run from MATLAB; every check prints PASS or stops with an error.
%   1. ZERO         all knobs zero returns the array unchanged (isequal).
%   2. BIAS         bias only: the error is one constant per element, and its
%                   gain / phase spread over 100 builds is the asked RMS.
%   3. SIGMA        pattern error only: RMS |e_true/e - 1| is sigma, its
%                   correlation 20 deg apart is exp(-chord^2 / 2 l^2), and it is
%                   single-valued at the pole.
%   4. BAND         every sweep node gets the same multiplier, so the carrier
%                   node still equals element_patterns.
%   5. PAIRED       the same seed at twice the spread gives twice the error.
%   6. GUARDS       a missing knob and a negative spread are errors.

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
data_dir = fullfile(this_folder, '..', '..', 'data');

CARRIER_HZ = 2.4e9;
CORRELATION_DEG = 20;
N_BUILDS = 100;
SPREAD_TOLERANCE = 0.10;            % relative, on an RMS from N_BUILDS x n_el draws
CORRELATION_TOLERANCE = 0.05;       % absolute

ofdm = wifi_numerology(64, 20);
base = make_array(fullfile(data_dir, 'irregular_array_4'), 'Copol', 30, 0);
cache = load(fullfile(this_folder, 'results', 'phase_centres_irregular_array_4.mat'), 'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);
[cube, frequencies_hz, theta_deg, phi_deg] = load_ffs_sweep(fullfile(data_dir, 'Sparse_sweep'), 'Copol');
array = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_deg);
knobs = @(p, g, s) struct('phase_rms_deg', p, 'gain_rms_db', g, 'sigma_db', s, ...
                          'correlation_deg', CORRELATION_DEG);

%% ────────────────────── 1. ZERO ──────────────────────────────────

assert(isequal(perturb_array_patterns(array, knobs(0, 0, -Inf), 7), array), 'zero knobs changed the array');
fprintf('PASS 1  zero knobs return the array unchanged\n');

%% ────────────────────── 2. BIAS ──────────────────────────────────

gain_db = zeros(array.n_elements, N_BUILDS);
phase_deg = zeros(array.n_elements, N_BUILDS);
for b = 1:N_BUILDS
    truth = perturb_array_patterns(array, knobs(2, 1, -Inf), b);
    ratio = truth.element_patterns ./ array.element_patterns;
    ratio = reshape(ratio, array.n_elements, []);
    ratio = ratio(:, all(isfinite(ratio), 1));
    assert(max(max(abs(ratio - ratio(:, 1)))) <= 1e-12, 'bias varies over angle (build %d)', b);
    gain_db(:, b) = 20 * log10(abs(ratio(:, 1)));
    phase_deg(:, b) = rad2deg(angle(ratio(:, 1)));
end
gain_rms = sqrt(mean(gain_db(:) .^ 2));
phase_rms = sqrt(mean(phase_deg(:) .^ 2));
assert(abs(gain_rms / 1 - 1) <= SPREAD_TOLERANCE, 'gain RMS %.3f dB, asked 1', gain_rms);
assert(abs(phase_rms / 2 - 1) <= SPREAD_TOLERANCE, 'phase RMS %.3f deg, asked 2', phase_rms);
fprintf('PASS 2  bias is per element; RMS %.3f dB (asked 1), %.3f deg (asked 2)\n', gain_rms, phase_rms);

%% ────────────────────── 3. SIGMA ─────────────────────────────────

SIGMA_DB = -20;
LAG_DEG = 20;
phi0 = find(array.phi_deg == 0);
theta_a = find(array.theta_deg <= 160);                     % pairs (theta, theta + LAG) on phi = 0
error_power = 0; n_points = 0; products = 0; powers_a = 0; powers_b = 0;
pole_spread = 0;
for b = 1:20
    truth = perturb_array_patterns(array, knobs(0, 0, SIGMA_DB), b);
    z = truth.element_patterns ./ array.element_patterns - 1;
    finite = isfinite(z);
    error_power = error_power + sum(abs(z(finite)) .^ 2);
    n_points = n_points + nnz(finite);
    a = z(:, theta_a, phi0);
    c = z(:, theta_a + LAG_DEG, phi0);
    keep = isfinite(a) & isfinite(c);
    products = products + sum(a(keep) .* conj(c(keep)));
    powers_a = powers_a + sum(abs(a(keep)) .^ 2);
    powers_b = powers_b + sum(abs(c(keep)) .^ 2);
    at_pole = squeeze(truth.element_patterns(:, 1, :) ./ array.element_patterns(:, 1, :));
    at_pole = at_pole(:, all(isfinite(at_pole), 1));
    pole_spread = max(pole_spread, max(max(abs(at_pole - at_pole(:, 1)))));
end
sigma_rms_db = 10 * log10(error_power / n_points);
correlation = real(products) / sqrt(powers_a * powers_b);
expected = exp(-(2 * sind(LAG_DEG / 2)) ^ 2 / (2 * deg2rad(CORRELATION_DEG) ^ 2));
assert(abs(sigma_rms_db - SIGMA_DB) <= 0.5, 'sigma RMS %.2f dB, asked %g', sigma_rms_db, SIGMA_DB);
assert(abs(correlation - expected) <= CORRELATION_TOLERANCE, ...
       'correlation at %g deg is %.3f, expected %.3f', LAG_DEG, correlation, expected);
assert(pole_spread <= 1e-9, 'the error differs between phi cuts at the pole (%.3g)', pole_spread);
fprintf('PASS 3  sigma RMS %.2f dB (asked %g); correlation at %g deg %.3f (expected %.3f); pole single-valued\n', ...
        sigma_rms_db, SIGMA_DB, LAG_DEG, correlation, expected);

%% ────────────────────── 4. BAND ──────────────────────────────────

truth = perturb_array_patterns(array, knobs(1, 0.5, -30), 3);
multiplier = truth.element_patterns ./ array.element_patterns;
for k = 1:numel(frequencies_hz)
    node = reshape(truth.sweep_patterns(k, :, :, :), size(multiplier)) ./ ...
           reshape(array.sweep_patterns(k, :, :, :), size(multiplier));
    both = isfinite(node) & isfinite(multiplier);
    assert(max(abs(node(both) - multiplier(both))) <= 1e-12, 'node %d has another multiplier', k);
end
add_sweep_patterns(rmfield(truth, {'sweep_patterns', 'sweep_offsets_hz'}), truth.sweep_patterns, ...
                   frequencies_hz, theta_deg, phi_deg);      % errors if the carrier node disagrees
fprintf('PASS 4  one multiplier at every sweep node; the carrier node still matches\n');

%% ────────────────────── 5. PAIRED ────────────────────────────────

one = perturb_array_patterns(array, knobs(1, 0.5, -Inf), 11);
two = perturb_array_patterns(array, knobs(2, 1.0, -Inf), 11);
ratio_one = log(one.element_patterns(:, 31, 1) ./ array.element_patterns(:, 31, 1));
ratio_two = log(two.element_patterns(:, 31, 1) ./ array.element_patterns(:, 31, 1));
assert(max(abs(ratio_two - 2 * ratio_one)) <= 1e-12, 'the same seed is not the same build');
fprintf('PASS 5  the same seed at twice the spread gives twice the log error\n');

%% ────────────────────── 6. GUARDS ────────────────────────────────

expect_error(@() perturb_array_patterns(array, rmfield(knobs(1, 0, -Inf), 'sigma_db'), 1), ...
             'perturb_array_patterns:MissingKnob');
expect_error(@() perturb_array_patterns(array, knobs(-1, 0, -Inf), 1), 'perturb_array_patterns:BadKnob');
fprintf('PASS 6  missing knob and negative spread are errors\n');

function expect_error(fn, identifier)
try
    fn();
catch caught
    assert(strcmp(caught.identifier, identifier), 'got %s, expected %s', caught.identifier, identifier);
    return
end
error('no error; expected %s', identifier);
end
