% ══════════════════════════════════════════════════════════════════
% TEST_SWEEP_STEERING
% wideband_steering with a CST sweep attached: regression, accuracy, guards.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% Run from MATLAB; every check prints PASS or stops with an error.
%   1. REGRESSION  at offset 0 the swept array returns steering_vector exactly.
%   2. NODES       at each swept frequency it returns CST's own vector.
%   3. HELD OUT    fitted on 2390/2400/2410 only, it predicts 2395/2405 to better
%                  than -70 dB and beats the linear-phase model by 30 dB or more
%                  at the band edge. (Through the production path; the numbers
%                  match run_sweep_validation.)
%   4. SHAPE       a vector of offsets gives (n_elements x n_offsets).
%   5. GUARDS      offsets outside the sweep, a sweep of another array, and a
%                  sweep without the carrier are all errors.

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
data_dir = fullfile(this_folder, '..', '..', 'data');

CARRIER_HZ = 2.4e9;
SIGNAL_THETA_DEG = 30;
SIGNAL_PHI_DEG = 0;
% [theta phi]: signal, the two study jammers, and an off-axis direction.
DIRECTIONS = [30 0; 75 0; 90 0; 60 45];
HELD_OUT_LIMIT_DB = -70;
MARGIN_OVER_LINEAR_DB = 30;

%% ────────────────────── BUILD ────────────────────────────────────

ofdm = wifi_numerology(64, 20);
base = make_array(fullfile(data_dir, 'irregular_array_4'), 'Copol', SIGNAL_THETA_DEG, SIGNAL_PHI_DEG);
cache = load(fullfile(this_folder, 'results', 'phase_centres_irregular_array_4.mat'), 'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);

[cube, frequencies_hz, theta_deg, phi_deg] = load_ffs_sweep(fullfile(data_dir, 'Sparse_sweep'), 'Copol');
swept = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_deg);
train = [1 3 5];                                                  % 2390, 2400, 2410
swept3 = add_sweep_patterns(linear, cube(train, :, :, :), frequencies_hz(train), theta_deg, phi_deg);

%% ────────────────────── 1. REGRESSION ────────────────────────────

for d = 1:size(DIRECTIONS, 1)
    reference = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, ...
                                DIRECTIONS(d, 1), DIRECTIONS(d, 2));
    got = wideband_steering(swept, DIRECTIONS(d, 1), DIRECTIONS(d, 2), 0);
    assert(max(abs(got - reference)) == 0, 'offset 0 differs from steering_vector at direction %d', d);
end
fprintf('PASS 1  offset 0 reproduces steering_vector exactly (%d directions)\n', size(DIRECTIONS, 1));

%% ────────────────────── 2. NODES ─────────────────────────────────

for d = 1:size(DIRECTIONS, 1)
    for k = 1:numel(frequencies_hz)
        truth = squeeze(cube(k, :, DIRECTIONS(d, 1) + 1, DIRECTIONS(d, 2) + 1)).';
        got = wideband_steering(swept, DIRECTIONS(d, 1), DIRECTIONS(d, 2), frequencies_hz(k) - CARRIER_HZ);
        assert(max(abs(got - truth)) <= 1e-12 * max(abs(truth)), ...
               'not CST''s vector at %g MHz, direction %d', frequencies_hz(k) / 1e6, d);
    end
end
fprintf('PASS 2  every swept frequency returns CST''s own vector\n');

%% ────────────────────── 3. HELD OUT ──────────────────────────────

fprintf('3  held out (fitted on 2390/2400/2410), dB below one element:\n');
fprintf('   %-10s %-10s %10s %10s\n', 'direction', 'f MHz', 'swept', 'linear');
smallest_margin_db = Inf;
for d = 1:size(DIRECTIONS, 1)
    for k = [2 4]
        truth = squeeze(cube(k, :, DIRECTIONS(d, 1) + 1, DIRECTIONS(d, 2) + 1)).';
        offset_hz = frequencies_hz(k) - CARRIER_HZ;
        swept_db  = floor_db(truth, wideband_steering(swept3, DIRECTIONS(d, 1), DIRECTIONS(d, 2), offset_hz));
        linear_db = floor_db(truth, wideband_steering(linear, DIRECTIONS(d, 1), DIRECTIONS(d, 2), offset_hz));
        fprintf('   %-10s %-10g %10.1f %10.1f\n', mat2str(DIRECTIONS(d, :)), frequencies_hz(k) / 1e6, swept_db, linear_db);
        smallest_margin_db = min(smallest_margin_db, linear_db - swept_db);
        assert(swept_db < HELD_OUT_LIMIT_DB, 'held-out error %.1f dB at direction %d, %g MHz', ...
               swept_db, d, frequencies_hz(k) / 1e6);
    end
end
assert(smallest_margin_db >= MARGIN_OVER_LINEAR_DB, ...
       'swept model is only %.1f dB better than linear-phase, expected %g', smallest_margin_db, MARGIN_OVER_LINEAR_DB);
fprintf('PASS 3  held-out error under %g dB everywhere; at least %.1f dB better than linear phase\n', ...
        HELD_OUT_LIMIT_DB, smallest_margin_db);

%% ────────────────────── 4. SHAPE ─────────────────────────────────

offsets_hz = (-10:0.5:10) * 1e6;
got = wideband_steering(swept, 75, 0, offsets_hz);
assert(isequal(size(got), [base.n_elements, numel(offsets_hz)]), 'bad shape %s', mat2str(size(got)));
assert(all(isfinite(got(:))), 'non-finite steering');
fprintf('PASS 4  vector of %d offsets gives %d x %d\n', numel(offsets_hz), size(got, 1), size(got, 2));

%% ────────────────────── 5. GUARDS ────────────────────────────────

expect_error(@() wideband_steering(swept, 75, 0, 10.5e6), 'wideband_steering:OutsideSweep');
expect_error(@() wideband_steering(swept, 75, 0, -11e6), 'wideband_steering:OutsideSweep');
wrong = cube;  wrong(3, :, :, :) = 1.01 * wrong(3, :, :, :);
expect_error(@() add_sweep_patterns(linear, wrong, frequencies_hz, theta_deg, phi_deg), 'add_sweep_patterns:NotTheSameArray');
expect_error(@() add_sweep_patterns(linear, cube, frequencies_hz + 1e6, theta_deg, phi_deg), 'add_sweep_patterns:NoCarrier');
expect_error(@() add_sweep_patterns(linear, cube(1:2, :, :, :), frequencies_hz(1:2), theta_deg, phi_deg), 'add_sweep_patterns:BadFrequencies');
expect_error(@() add_sweep_patterns(base, cube, frequencies_hz, theta_deg, phi_deg), 'add_sweep_patterns:NoGeometry');
fprintf('PASS 5  six guards raise their errors\n');
fprintf('\nAll sweep-steering checks passed.\n');


% ────────────────────────── HELPERS ───────────────────────────────

function value_db = floor_db(truth, predicted)
% 20 log10 of the sine of the angle between two vectors (see run_sweep_validation).
overlap = abs(truth' * predicted) ^ 2;
epsilon = sqrt(max(0, 1 - overlap / ((truth' * truth) * (predicted' * predicted))));
value_db = 20 * log10(max(epsilon, 1e-7));
end

function expect_error(fn, identifier)
% The call must fail with exactly this identifier.
try
    fn();
catch caught
    assert(strcmp(caught.identifier, identifier), 'expected %s, got %s', identifier, caught.identifier);
    return
end
error('test_sweep_steering:NoError', 'expected %s, but the call succeeded', identifier);
end
