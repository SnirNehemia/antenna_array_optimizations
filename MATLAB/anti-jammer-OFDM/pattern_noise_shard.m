function out_path = pattern_noise_shard(array_index, cell_index, pair_limit, extra_loadings, variant)
% ══════════════════════════════════════════════════════════════════
% PATTERN_NOISE_SHARD
% One slice of the hardware pattern-noise study [C2], for headless runs.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   out_path = PATTERN_NOISE_SHARD(array_index, cell_index)
%   out_path = PATTERN_NOISE_SHARD(array_index, cell_index, pair_limit)
%   out_path = PATTERN_NOISE_SHARD(array_index, cell_index, pair_limit, extra_loadings)
%   out_path = PATTERN_NOISE_SHARD(..., extra_loadings, variant)
%
%   One array, one power cell of pattern_noise_design: every knob point x
%   every hardware build x every pair. A CW tone at +3.28 MHz on the MEASURED
%   band, as points 1 and the statistics study.
%
%   CLEAN CALIBRATION, NOISY HARDWARE. The algorithms get the clean measured
%   array; run_ofdm_closed_loop's truth_array is perturb_array_patterns of it.
%   The packets, the closed-form MER and the oracle all use the truth. The
%   cell's powers are set from the clean patterns (the nominal link budget),
%   so a knob point changes the hardware, not the scenario.
%
%   The zero baseline (family 0) is run once, not per build: with no error
%   every build is the same array.
%
%   PER CASE, for no nulling, detect & null, max SINR at loading 30 / 10 / 3
%   and fix 1:
%     mer   closed-form MER on the truth, averaged over the scored packets.
%     ltf   MER after the Wi-Fi receiver's own LTF equalisation.
%   plus the oracle's MER on the truth, the detector's hit rate and median
%   angle error, and fix 1's null direction on the last packet.
%
%   RESUMES: an existing file of the same design keeps its finished
%   (knob, build) runs and the shard continues from there.
%
%   pair_limit (optional) runs only the first pair_limit pairs: the smoke test.
%   [] runs them all.
%
%   extra_loadings (optional) replaces the two lighter max-SINR loadings
%   (10, 3) by others, e.g. [100 300 1000] for the heavier-loading follow-up;
%   the file name then ends in _l<loadings>.
%
%   Launch: matlab -batch "cd <this folder>; pattern_noise_shard(1, 3)"
%
%   Inputs:
%       array_index : row of the design's arrays.
%       cell_index  : entry of the design's cells.
%       pair_limit     : OPTIONAL, positive integer or [].
%       extra_loadings : OPTIONAL, (1 x n) loading factors for extra max-SINR runs;
%                        [] keeps 10 and 3.
%       variant        : OPTIONAL, pattern_noise_design's variant. 'other_arrays'
%                        runs the arrays without a CST sweep on the linear-phase
%                        band (both sides), fits and caches phase centres where
%                        none are cached, and writes to results/pattern_noise_other/.
%
%   Outputs:
%       out_path : results/pattern_noise/<array>_<cell>.mat, holding rows
%                  (n_cases x n_columns), columns (cellstr), row, pairs,
%                  knob_points, guard_deg.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');   % stated in the report
data_dir = fullfile(this_folder, '..', '..', 'data');
if nargin < 5
    variant = 'swept';
end
out_dir  = fullfile(this_folder, 'results', 'pattern_noise');
if strcmp(variant, 'other_arrays')
    out_dir = fullfile(this_folder, 'results', 'pattern_noise_other');
end
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

% ────────────────── SETTINGS (as weak_signal_shard) ───────────────

FORGETTING_LAMBDA        = 0.90;
LOADING_FACTOR           = 30;
EXTRA_LOADINGS           = [10, 3];
if nargin >= 4 && ~isempty(extra_loadings)
    EXTRA_LOADINGS = extra_loadings;
end
smoke = nargin >= 3 && ~isempty(pair_limit);
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
SETTLE_STEPS             = 3 * COVARIANCE_HORIZON_STEPS;
CARRIER_HZ         = 2.4e9;
MODULATION_ORDER   = 64;
N_DATA_SYMBOLS     = 20;
PHI_DEG            = 0;
TONE_SUBCARRIERS   = 10.5;

[~, knob_points, hardware_seeds, noise_seed, arrays, cells, correlation_deg] = pattern_noise_design([], variant);
power_cell = cells(cell_index);
ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

loading_names = arrayfun(@(l) sprintf('max_sinr_l%d', l), EXTRA_LOADINGS, 'UniformOutput', false);
EXTRAS = struct('name', 'frequency_aware_null', 'weights_fn', ...
    @(arr, jammer_state, covariance, samples) frequency_aware_null(arr, jammer_state, covariance, samples, ofdm));
for l = 1:numel(EXTRA_LOADINGS)
    EXTRAS(end + 1) = struct('name', loading_names{l}, 'weights_fn', ...
        @(arr, jammer_state, covariance, samples) loaded_max_sinr(arr, covariance, EXTRA_LOADINGS(l))); %#ok<AGROW>
end
NAMES = [{'no_nulling', 'detect_and_null', 'max_sinr', 'frequency_aware_null'}, loading_names];

columns = [{'knob', 'family', 'phase_rms_deg', 'gain_rms_db', 'sigma_db', 'build', ...
            'set', 'signal_deg', 'jammer_deg', 'snr_iso_db', 'jnr_iso_db', 'oracle'}, ...
           strcat(repmat(NAMES, 1, 2), repelem({'_mer', '_ltf'}, numel(NAMES))), ...
           {'detect_fraction', 'detector_error_deg', 'fix1_deg'}];

% ────────────────── THE ARRAY, MEASURED BAND ──────────────────────

base = make_array(fullfile(data_dir, arrays{array_index, 1}), arrays{array_index, 3}, 0, PHI_DEG);
guard_deg = zeros(1, 61);
for signal_deg = 0:60
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    guard_deg(signal_deg + 1) = profile.guard_deg;
    if ~profile.is_target_illuminated
        guard_deg(signal_deg + 1) = Inf;
    end
end
pairs = pattern_noise_design(guard_deg, variant);
if smoke
    pairs = pairs(1:pair_limit, :);
end
cache_file = fullfile(this_folder, 'results', sprintf('phase_centres_%s.mat', base.name));
if ~exist(cache_file, 'file')
    % Arrays not used in an OFDM study before: fit once, as run_ofdm_demo does.
    fprintf('fitting phase centres for %s (once)...\n', base.name);
    [offsets_wavelengths, coherence] = estimate_phase_centres( ...
        base.element_patterns, base.theta_deg, base.phi_deg);
    save(cache_file, 'offsets_wavelengths', 'coherence');
end
cache = load(cache_file, 'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);
if isempty(arrays{array_index, 2})
    measured = linear;              % no CST sweep: the linear-phase band, on both sides
else
    [cube, frequencies_hz, theta_deg, phi_deg] = ...
        load_ffs_sweep(fullfile(data_dir, arrays{array_index, 2}), arrays{array_index, 3});
    measured = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_deg);
    clear cube
end
clear linear

% The scenarios depend only on the pair: build them once.
scenarios = cell(size(pairs, 1), 1);
profiles  = cell(size(pairs, 1), 1);
powers    = zeros(size(pairs, 1), 2);
for p = 1:size(pairs, 1)
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profiles{p} = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    signal_port_db = port_gain_db(base, signal_deg, PHI_DEG);
    jammer_port_db = port_gain_db(base, jammer_deg, PHI_DEG);
    switch power_cell.snr_at
        case 'iso',  snr_iso_db = power_cell.snr_db;
        case 'port', snr_iso_db = power_cell.snr_db - signal_port_db;
        otherwise, error('pattern_noise_shard:Cell', 'Unknown snr_at ''%s''.', power_cell.snr_at);
    end
    switch power_cell.jammer_quantity
        case 'jsr_port', jnr_iso_db = snr_iso_db + power_cell.jammer_db + (signal_port_db - jammer_port_db);
        case 'jnr_port', jnr_iso_db = power_cell.jammer_db - jammer_port_db;
        otherwise, error('pattern_noise_shard:Cell', 'Unknown jammer_quantity ''%s''.', power_cell.jammer_quantity);
    end
    powers(p, :) = [snr_iso_db, jnr_iso_db];
    scenarios{p} = make_ofdm_scenario( ...
        make_scenario(profiles{p}, 'steady', signal_deg, PHI_DEG, jammer_deg - signal_deg, ...
                      snr_iso_db, jnr_iso_db, FORGETTING_LAMBDA), 'cw', tone_hz, ofdm);
end

% (knob, build) runs in order; the baseline only with build 0.
runs = [1, 0];
for k = 2:size(knob_points, 1)
    runs = [runs; k * ones(numel(hardware_seeds), 1), (1:numel(hardware_seeds)).']; %#ok<AGROW>
end
n_cases = size(runs, 1) * size(pairs, 1);
rows = zeros(n_cases, numel(columns));
out_path = fullfile(out_dir, sprintf('%s_%s.mat', base.name, power_cell.name));
if nargin >= 4 && ~isempty(extra_loadings)
    out_path = strrep(out_path, '.mat', ['_l' strjoin(arrayfun(@num2str, EXTRA_LOADINGS, 'UniformOutput', false), '-') '.mat']);
end
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
fprintf('%s, %s: %d (knob, build) x %d pairs\n', base.name, power_cell.name, size(runs, 1), size(pairs, 1));

% Resume: a partial file of the same design keeps its finished (knob, build) runs.
row = 0;
first_run = 1;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.knob_points, knob_points) && ...
       isequal(partial.columns, columns) && mod(partial.row, size(pairs, 1)) == 0
        row = partial.row;
        rows(1:row, :) = partial.rows(1:row, :);
        first_run = row / size(pairs, 1) + 1;
        fprintf('  resuming after %d finished (knob, build) runs\n', first_run - 1);
    end
end

clock_start = tic;
for r = first_run:size(runs, 1)
    knob = knob_points(runs(r, 1), :);
    build = runs(r, 2);
    knobs = struct('phase_rms_deg', knob(2), 'gain_rms_db', knob(3), 'sigma_db', knob(4), ...
                   'correlation_deg', correlation_deg);
    if build == 0
        truth = measured;
    else
        truth = perturb_array_patterns(measured, knobs, hardware_seeds(build));
    end

    for p = 1:size(pairs, 1)
        signal_deg = pairs(p, 2);
        jammer_deg = pairs(p, 3);
        measured.profile = profiles{p};
        truth.profile    = profiles{p};
        scenario = scenarios{p};
        scored = SETTLE_STEPS:scenario.n_steps;
        oracle = predict_cw_mer_db(wideband_oracles(scenario, scored(end), truth, ofdm), ...
                                   scenario, scored(end), truth, ofdm);

        scenario.random_stream = RandStream('mt19937ar', 'Seed', noise_seed);
        run = run_ofdm_closed_loop(measured, scenario, ofdm, FORGETTING_LAMBDA, ...
                                   COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS, truth);
        mer = zeros(1, numel(NAMES));
        ltf = zeros(1, numel(NAMES));
        for a = 1:numel(NAMES)
            mer(a) = mer_over(run.weights(:, :, a), scored, scenario, truth, ofdm);
            error_power = run.error_power(scored, :, a);
            ltf(a) = -10 * log10(mean(error_power(:)));
        end
        detected = run.music_theta_deg(scored);
        detected = detected(isfinite(detected));
        detect_fraction = numel(detected) / numel(scored);
        detector_error  = NaN;
        if ~isempty(detected)
            detector_error = median(abs(detected - jammer_deg));
        end

        values = [runs(r, 1), knob, build, pairs(p, :), powers(p, :), oracle, mer, ltf, ...
                  detect_fraction, detector_error, run.extra_diagnostic(scenario.n_steps, 1, 2)];
        % Trap 1 of the rewrite brief: a run that completes is not a run that worked.
        if ~all(isfinite([oracle, mer, ltf]))
            error('pattern_noise_shard:NonFinite', ...
                'Non-finite score: knob %d build %d, pair %d -> %d deg.', runs(r, 1), build, ...
                signal_deg, jammer_deg);
        end
        row = row + 1;
        rows(row, :) = values;
    end
    fprintf('  knob %2d build %d done, %d/%d cases, %.0f s\n', runs(r, 1), build, row, n_cases, ...
            toc(clock_start));
    save(out_path, 'rows', 'columns', 'row', 'pairs', 'knob_points', 'guard_deg');   % partial results survive an interruption
end
rows = rows(1:row, :);
save(out_path, 'rows', 'columns', 'row', 'pairs', 'knob_points', 'guard_deg');
fprintf('wrote %s\n', out_path);
end


% ────────────────────────── HELPERS ───────────────────────────────

function [weights, diagnostic] = loaded_max_sinr(array, covariance, loading_factor)
% antijam_clear's max_sinr_weights at another loading, as an extra approach.
weights = max_sinr_weights(covariance, array, loading_factor);
diagnostic = [NaN, NaN];
end

function mer_db = mer_over(weights, scored, scenario, array, ofdm)
% Closed-form MER of one approach's weights on one truth (as weak_signal_shard).
error_power = zeros(numel(scored), numel(ofdm.data_bins));
for k = 1:numel(scored)
    [~, subcarrier_db] = predict_cw_mer_db(weights(:, scored(k)), scenario, scored(k), array, ofdm);
    error_power(k, :) = 10 .^ (-subcarrier_db / 10);
end
mer_db = -10 * log10(mean(error_power(:)));
end

function gain_db = port_gain_db(array, theta_deg, phi_deg)
% Mean realized gain of the elements toward one direction. Units: dBi.
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
