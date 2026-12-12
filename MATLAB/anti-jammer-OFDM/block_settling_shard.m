function out_path = block_settling_shard(array_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% BLOCK_SETTLING_SHARD
% [C3] E3.1: how many samples does one block need? Single-block SMI, no
% memory, block length K from 2 to 1,760 samples.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   out_path = BLOCK_SETTLING_SHARD(array_index)
%   out_path = BLOCK_SETTLING_SHARD(array_index, pair_limit)   % smoke test
%
%   For every pair x cell x seed, blocks_per_seed packets are simulated (steady
%   CW jammer at +3.28 MHz, measured band). From each packet, for each K, one
%   block of K consecutive samples at a random offset is taken, and the
%   algorithms see ONLY that block:
%       R = X X' / K           (sample_covariance with no past: lambda unused)
%       detect_jammer(R, [], array_K, horizon)  -- history empty, so the
%           classifier's window is this block alone; array_K.snapshots_per_step
%           = K, the block length the receiver knows, which sets the detector's
%           Marchenko-Pastur threshold.
%   Contestants: detect & null, fix 1 (its tone FFT also sees only the block),
%   max SINR at loading 30 and 300 (antijam_clear, unmodified), and the
%   known-noise what-if at 30 and 300 (known_noise_max_sinr, noise power 1 =
%   the calibrated receiver noise). The same K-blocks feed every method.
%
%   A delivered method that errors on a block (the noise-floor estimate of a
%   rank-deficient covariance is not a power) scores NaN and is counted as
%   'undefined' -- the honest outcome of running it on that many samples.
%
%   SCORE: the closed-form MER (predict_cw_mer_db) of the block's weights
%   against the steady jammer, and the oracle's (one weight, wideband). The
%   jammer-off cell scores the false-alarm rate and the cost of a false null.
%
%   Launch: matlab -batch "cd <this folder>; block_settling_shard(1)"
%
%   Inputs:
%       array_index : row of the design's arrays.
%       pair_limit  : OPTIONAL, positive integer: first pairs only (smoke).
%
%   Outputs:
%       out_path : results/reaction_time/blocks_<array>.mat, holding rows
%                  (n x n_columns), columns (cellstr), pairs, design, guard_deg.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
out_dir = fullfile(this_folder, 'results', 'reaction_time');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

% ────────────────── SETTINGS (as weak_signal_shard) ───────────────

FORGETTING_LAMBDA        = 0.90;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
CARRIER_HZ       = 2.4e9;
MODULATION_ORDER = 64;
N_DATA_SYMBOLS   = 20;
PHI_DEG          = 0;
TONE_SUBCARRIERS = 10.5;
CALIBRATED_NOISE = 1;            % per-element receiver noise; the power reference

[~, design] = reaction_time_design();
ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;
loadings = design.loadings;

[measured, base, guard_deg] = load_measured_band_array(design.arrays(array_index, :), ofdm, ...
                                                       CARRIER_HZ, PHI_DEG);
pairs = reaction_time_design(guard_deg);
smoke = nargin >= 2 && ~isempty(pair_limit);
if smoke
    pairs = pairs(1:pair_limit, :);
end

METHODS = [{'quiescent', 'detect_and_null', 'frequency_aware_null'}, ...
           arrayfun(@(l) sprintf('max_sinr_l%d', l), loadings, 'UniformOutput', false), ...
           arrayfun(@(l) sprintf('known_noise_l%d', l), loadings, 'UniformOutput', false)];
columns = [{'pair', 'set', 'signal_deg', 'jammer_deg', 'cell', 'seed', 'block', 'k', 'oracle'}, ...
           strcat(METHODS, '_mer'), ...
           {'detected', 'music_error_deg', 'fix1_tone_error_khz', 'fix1_theta_error_deg', ...
            'block_start'}];
n_k = numel(design.block_lengths);
n_cells = numel(design.cells);
n_rows = size(pairs, 1) * n_cells * numel(design.seeds) * design.blocks_per_seed * n_k;
rows = nan(n_rows, numel(columns));

out_path = fullfile(out_dir, sprintf('blocks_%s.mat', base.name));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
fprintf('%s: E3.1, %d pairs x %d cells x %d seeds x %d blocks x %d K\n', base.name, ...
        size(pairs, 1), n_cells, numel(design.seeds), design.blocks_per_seed, n_k);

row = 0;
clock_start = tic;
for p = 1:size(pairs, 1)
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    measured.profile = profile;
    signal_port_db = port_gain_db(base, signal_deg, PHI_DEG);
    jammer_port_db = port_gain_db(base, jammer_deg, PHI_DEG);

    for c = 1:n_cells
        cell_spec = design.cells(c);
        snr_iso_db = cell_spec.snr_port_db - signal_port_db;
        jnr_port_db = cell_spec.jnr_port_db;
        if ~isfinite(jnr_port_db)
            jnr_port_db = 0;                         % any value; switched off below
        end
        scenario = make_ofdm_scenario( ...
            make_scenario(profile, 'steady', signal_deg, PHI_DEG, jammer_deg - signal_deg, ...
                          snr_iso_db, jnr_port_db - jammer_port_db, FORGETTING_LAMBDA), ...
            'cw', tone_hz, ofdm);
        if ~isfinite(cell_spec.jnr_port_db)
            scenario.jammer_on(:) = false;
        end
        oracle_mer = predict_cw_mer_db(wideband_oracles(scenario, 1, measured, ofdm), ...
                                       scenario, 1, measured, ofdm);

        for seed = design.seeds
            scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
            offsets = RandStream('mt19937ar', 'Seed', seed + 1);
            for b = 1:design.blocks_per_seed
                packet = simulate_ofdm_packet(scenario, b, measured, ofdm);
                for k_index = 1:n_k
                    k = design.block_lengths(k_index);
                    start = randi(offsets, ofdm.packet_length - k + 1);
                    block = packet.samples(:, start:start + k - 1);
                    covariance = sample_covariance([], block, FORGETTING_LAMBDA);
                    array_k = measured;
                    array_k.snapshots_per_step = k;

                    weights = cell(1, numel(METHODS));
                    weights{1} = quiescent_weights(steering_vector(measured.element_patterns, ...
                        measured.theta_deg, measured.phi_deg, signal_deg, PHI_DEG));
                    detected = NaN; music_error = NaN; tone_error = NaN; fix1_error = NaN;
                    try
                        jammer_state = detect_jammer(covariance, [], array_k, COVARIANCE_HORIZON_STEPS);
                        detected = double(jammer_state.is_present);
                        if jammer_state.is_present
                            music_error = abs(jammer_state.measured_theta_deg - jammer_deg);
                        end
                        weights{2} = detect_and_null(array_k, jammer_state);
                        [weights{3}, diagnostic] = frequency_aware_null(array_k, jammer_state, ...
                                                                        covariance, block, ofdm);
                        tone_error = (diagnostic(1) - tone_hz) / 1e3;
                        fix1_error = abs(diagnostic(2) - jammer_deg);
                    catch failure
                        note_failure(failure, 'detect');
                    end
                    for l = 1:numel(loadings)
                        try
                            weights{3 + l} = max_sinr_weights(covariance, array_k, loadings(l));
                        catch failure
                            note_failure(failure, 'max_sinr');
                        end
                        weights{3 + numel(loadings) + l} = known_noise_max_sinr(covariance, array_k, ...
                                                               loadings(l), CALIBRATED_NOISE);
                    end

                    mer = nan(1, numel(METHODS));
                    for a = 1:numel(METHODS)
                        if ~isempty(weights{a})
                            mer(a) = predict_cw_mer_db(weights{a}, scenario, b, measured, ofdm);
                        end
                    end
                    % Trap 1: a defined score must be finite (NaN marks 'undefined' only).
                    defined = ~cellfun(@isempty, weights);
                    if ~all(isfinite(mer(defined))) || ~isfinite(oracle_mer)
                        error('block_settling_shard:NonFinite', ...
                            'Non-finite MER: pair %d, cell %s, seed %d, K = %d.', p, ...
                            cell_spec.name, seed, k);
                    end
                    row = row + 1;
                    rows(row, :) = [p, pairs(p, 1), signal_deg, jammer_deg, c, seed, b, k, ...
                                    oracle_mer, mer, detected, music_error, tone_error, ...
                                    fix1_error, start];
                end
            end
        end
    end
    fprintf('  pair %d (%d -> %d deg) done, %d/%d rows, %.0f s\n', p, signal_deg, jammer_deg, ...
            row, n_rows, toc(clock_start));
    save(out_path, 'rows', 'columns', 'row', 'pairs', 'design', 'guard_deg', 'METHODS');
end
rows = rows(1:row, :);
save(out_path, 'rows', 'columns', 'row', 'pairs', 'design', 'guard_deg', 'METHODS');
fprintf('wrote %s\n', out_path);
end


% ────────────────────────── HELPERS ───────────────────────────────

function note_failure(failure, what)
% Only the noise-floor failure of a rank-deficient block is an expected
% outcome; anything else is a bug and must stop the run.
expected = {'noise_floor_power:NoNoiseFloor', 'max_sinr_weights:NonFiniteWeights', ...
            'detect_and_null:NonFiniteWeights'};
if ~any(strcmp(failure.identifier, expected))
    fprintf(2, '%s failed unexpectedly: %s\n', what, failure.message);
    rethrow(failure);
end
end

function gain_db = port_gain_db(array, theta_deg, phi_deg)
% Mean realized gain of the elements toward one direction. Units: dBi.
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
