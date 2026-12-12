% ══════════════════════════════════════════════════════════════════
% RUN_SWEEP_VALIDATION
% How wrong is the linear-phase band model, measured against CST?
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% QUESTION. wideband_steering extends the 2.4 GHz CST patterns across the band
% by one assumption: each element's response changes only by the geometric
% delay, exp(j 2 pi (f-f0)/f0 * d_n.u). The sweep in data/Sparse_sweep (5
% frequencies, 2390..2410 MHz, irregular_array_4) is the truth to test it
% against.
%
% THE METRIC. What a null needs is the steering vector UP TO A COMPLEX SCALE,
% so the error of a predicted vector p against CST's c, per direction, is the
% sine of the angle between them,
%
%       eps(u) = sqrt( 1 - |c'p|^2 / (|c|^2 |p|^2) ).
%
% A null built on p leaves the jammer (whose true vector is c) at most eps^2
% below its per-element power, so 20 log10(eps) is the DEEPEST NULL THE MODEL
% PERMITS, in dB below one element. It is a floor on the model alone; the
% adaptive algorithm's own estimation error adds to it.
%
% FOUR PREDICTORS of the pattern at a frequency the model has not seen:
%   narrowband    the 2400 MHz pattern, unchanged (nothing frequency-aware)
%   linear phase  the current model: 2400 MHz pattern x geometric delay
%   de-embedded   take the delay out of the three training patterns
%                 (2390, 2400, 2410), interpolate what is left with a
%                 quadratic in f, put the delay back
%   raw quadratic quadratic in f through the three training patterns, no
%                 delay model at all
% Linear phase is tested at all four other frequencies; the interpolating ones
% at 2395 and 2405 only, which are the frequencies they were not trained on.
%
% OUTPUT: results/sweep_validation.json and .mat.

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
results_dir = fullfile(this_folder, 'results');
if ~exist(results_dir, 'dir'), mkdir(results_dir); end
data_dir = fullfile(this_folder, '..', '..', 'data');

%% ────────────────────── SETTINGS (all stated, none defaulted) ────

SWEEP_FOLDER   = fullfile(data_dir, 'Sparse_sweep');
COMPONENT      = 'Copol';
ARRAY_NAME     = 'irregular_array_4';        % the sweep's array: its 2400 files are identical
CARRIER_MHZ    = 2400;
TRAIN_MHZ      = [2390 2400 2410];           % interpolators are fitted on these
THETA_MAX_DEG  = 90;                         % upper hemisphere: where the array looks
ANGLE_STEP_DEG = 1;                          % the files' own grid; the named directions sit on it
% Directions scored: those where the array's steering vector is within this of
% its strongest. Deeper than this the pattern is a null and any model is noise.
STRONG_DB      = 15;
% Named directions [theta phi], as the OFDM studies use them (phi 0 assumed).
NAMED = [30 0; 75 0; 90 0];
NAMED_LABELS = {'signal 30', 'jammer 75', 'jammer 90'};

%% ────────────────────── LOAD ─────────────────────────────────────

[cube, frequencies_hz, theta_deg, phi_deg, reference_position_m] = ...
    load_ffs_sweep(SWEEP_FOLDER, COMPONENT);
frequencies_mhz = frequencies_hz / 1e6;
n_elements = size(cube, 2);
fprintf('Sweep: %d frequencies %s MHz, %d elements, grid %d x %d, reference %s m\n', ...
    numel(frequencies_mhz), mat2str(frequencies_mhz.'), n_elements, ...
    numel(theta_deg), numel(phi_deg), mat2str(reference_position_m));

at = @(mhz) find(abs(frequencies_mhz - mhz) < 1e-6);
for mhz = [CARRIER_MHZ, TRAIN_MHZ]
    if isempty(at(mhz))
        error('run_sweep_validation:MissingFrequency', 'No %g MHz in the sweep.', mhz);
    end
end
carrier_pattern = squeeze(cube(at(CARRIER_MHZ), :, :, :));      % (n_el x n_theta x n_phi)

%% ────────────────────── PHASE CENTRES (the current model) ────────

cache = fullfile(results_dir, sprintf('phase_centres_%s.mat', ARRAY_NAME));
if exist(cache, 'file')
    loaded = load(cache, 'offsets_wavelengths', 'coherence');
    offsets_wavelengths = loaded.offsets_wavelengths;
    coherence = loaded.coherence;
else
    fprintf('fitting phase centres for %s (once)...\n', ARRAY_NAME);
    [offsets_wavelengths, coherence] = estimate_phase_centres(carrier_pattern, theta_deg, phi_deg);
    save(cache, 'offsets_wavelengths', 'coherence');
end
fprintf('phase-centre coherence per element: %s\n', mat2str(round(coherence.', 2)));

%% ────────────────────── DIRECTIONS SCORED ────────────────────────

theta_pick = find(theta_deg <= THETA_MAX_DEG & mod(theta_deg, ANGLE_STEP_DEG) == 0);
phi_pick   = find(mod(phi_deg, ANGLE_STEP_DEG) == 0);
[phi_grid, theta_grid] = meshgrid(phi_deg(phi_pick), theta_deg(theta_pick));
direction = [sind(theta_grid(:)) .* cosd(phi_grid(:)), ...
             sind(theta_grid(:)) .* sind(phi_grid(:)), cosd(theta_grid(:))].';   % (3 x n_dir)
path_wavelengths = offsets_wavelengths * direction;                 % (n_el x n_dir)

take = @(pattern) reshape(pattern(:, theta_pick, phi_pick), n_elements, []);   % (n_el x n_dir)
at_frequency = @(mhz) take(squeeze(cube(at(mhz), :, :, :)));
embed = @(pattern, offset_mhz) pattern .* exp(1i * 2 * pi * (offset_mhz / CARRIER_MHZ) * path_wavelengths);

carrier = take(carrier_pattern);
norm_carrier = sqrt(sum(abs(carrier) .^ 2, 1));
is_strong = norm_carrier >= max(norm_carrier) * 10 ^ (-STRONG_DB / 20);

named_index = zeros(size(NAMED, 1), 1);
for k = 1:size(NAMED, 1)
    named_index(k) = find(theta_grid(:) == NAMED(k, 1) & phi_grid(:) == NAMED(k, 2));
end
fprintf('%d of %d directions are within %g dB of the peak\n', sum(is_strong), numel(is_strong), STRONG_DB);

%% ────────────────────── PREDICT AND SCORE ────────────────────────

% Lagrange weights of the quadratic through the three training offsets.
train_offset = TRAIN_MHZ - CARRIER_MHZ;
lagrange = @(x) arrayfun(@(k) prod((x - train_offset(setdiff(1:3, k))) ./ ...
                                   (train_offset(k) - train_offset(setdiff(1:3, k)))), 1:3);

train = cell(1, 3);
deembedded = cell(1, 3);
for k = 1:3
    train{k} = at_frequency(TRAIN_MHZ(k));
    deembedded{k} = embed(train{k}, -train_offset(k));
end

predict = struct('name', {'narrowband', 'linear_phase', 'deembedded', 'raw_quadratic'});
TARGET_MHZ = setdiff(frequencies_mhz.', CARRIER_MHZ);
rows = {};
fprintf('\n%-14s %6s | %8s %8s %8s | %s\n', 'model', 'f MHz', 'median', 'p90', 'worst', ...
        ['at ' strjoin(NAMED_LABELS, ' | ')]);
fprintf('%s\n', repmat('-', 1, 92));
for target = TARGET_MHZ
    truth = at_frequency(target);
    x = target - CARRIER_MHZ;
    weights = lagrange(x);
    is_trained = any(target == TRAIN_MHZ);

    candidates = {carrier, embed(carrier, x), [], []};
    if ~is_trained
        candidates{3} = embed(weights(1) * deembedded{1} + weights(2) * deembedded{2} + ...
                              weights(3) * deembedded{3}, x);
        candidates{4} = weights(1) * train{1} + weights(2) * train{2} + weights(3) * train{3};
    end

    for m = 1:4
        if isempty(candidates{m}), continue; end
        floor_db = null_floor_db(truth, candidates{m});
        row = struct('model', predict(m).name, 'frequency_mhz', target, ...
            'median_db', median(floor_db(is_strong)), ...
            'p90_db', prctile_sorted(floor_db(is_strong), 90), ...
            'worst_db', max(floor_db(is_strong)), ...
            'named_db', floor_db(named_index).');
        rows{end + 1} = row; %#ok<SAGROW>
        fprintf('%-14s %6g | %8.1f %8.1f %8.1f | %s\n', row.model, target, row.median_db, ...
                row.p90_db, row.worst_db, sprintf('%7.1f ', row.named_db));
    end
end

%% ────────────────────── ELEMENT DRIFT (diagnostic) ───────────────

% Median amplitude change of each element over the band, in the strong
% directions: the part of the drift that is not geometry.
low  = at_frequency(min(frequencies_mhz));
high = at_frequency(max(frequencies_mhz));
amplitude_drift_db = zeros(n_elements, 1);
for n = 1:n_elements
    amplitude_drift_db(n) = median(20 * log10(abs(high(n, is_strong)) ./ abs(low(n, is_strong))));
end
fprintf('\nElement amplitude change %g -> %g MHz (median, dB): %s\n', ...
    min(frequencies_mhz), max(frequencies_mhz), sprintf('%.2f ', amplitude_drift_db));

%% ────────────────────── SAVE ─────────────────────────────────────

summary = struct('array', ARRAY_NAME, 'carrier_mhz', CARRIER_MHZ, 'train_mhz', TRAIN_MHZ, ...
    'strong_db', STRONG_DB, 'named', {NAMED_LABELS}, 'coherence', coherence.', ...
    'amplitude_drift_db', amplitude_drift_db.', 'rows', {rows});
save(fullfile(results_dir, 'sweep_validation.mat'), 'summary');
handle = fopen(fullfile(results_dir, 'sweep_validation.json'), 'w');
fwrite(handle, jsonencode(summary));
fclose(handle);
fprintf('wrote results/sweep_validation.json\n');


% ────────────────────────── HELPERS ───────────────────────────────

function floor_db = null_floor_db(truth, predicted)
% 20 log10 of the sine of the angle between the true and predicted steering
% vectors, per direction (columns). Units: dB below one element.
overlap = abs(sum(conj(truth) .* predicted, 1)) .^ 2;
power_product = sum(abs(truth) .^ 2, 1) .* sum(abs(predicted) .^ 2, 1);
epsilon = sqrt(max(0, 1 - overlap ./ power_product));
floor_db = 20 * log10(max(epsilon, 1e-7));
end

function value = prctile_sorted(values, percent)
% Percentile without the Statistics Toolbox. Units: those of values.
sorted = sort(values(:));
value = sorted(max(1, ceil(percent / 100 * numel(sorted))));
end
