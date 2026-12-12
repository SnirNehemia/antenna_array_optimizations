function results_folder = run_room_narrowband()
% ══════════════════════════════════════════════════════════════════
% RUN_ROOM_NARROWBAND
% Stage 1: every receiver, both arrays, both orientations, LOS and NLOS,
% at a single frequency.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   results_folder = RUN_ROOM_NARROWBAND()
%
%   For each configuration (array x orientation x channel model) it draws
%   N_REALIZATIONS static channels -- a random device position, random rays
%   (generate_room_rays) -- and for every reference SNR it simulates the
%   received samples and scores five receivers against the true channel:
%
%     single element  -- element 1 alone: a device without an array
%     best element    -- selection diversity (best_element_weights)
%     steering        -- one beam at the strongest direction (steering_weights)
%     eigen-beam      -- the proposed blind receiver (eigen_beam_weights)
%     oracle          -- maximum-ratio combining with the TRUE channel: the ceiling
%
%   The same channels are reused at every SNR, so differences between SNRs and
%   between receivers are not sampling noise in the channel.
%
%   REFERENCE SNR. The channel is normalised so an isotropic antenna receives
%   unit mean power; SNR_ref is that antenna's mean SNR, i.e. the link budget
%   before any antenna gain. Path loss across the room (4.8 dB nadir to corner)
%   is not included: like the customer's model, this is small-scale fading.
%
%   A second sweep varies the number of samples K at the lowest SNR, where the
%   blind estimate is hardest.
%
%   Run R1 gates first: test_room_channel.
%
%   Outputs:
%       results_folder : where summary.csv, snapshot_sweep.csv and
%                        narrowband_raw.mat were written.

repository_root = setup_room_paths();

% ────────────────────────── CONFIGURATION ─────────────────────────

% Arrays and their dominant polarization (checks/inspect_arrays.m).
ARRAYS = {'spacing0.6',        'Cross';
          'irregular_array_4', 'Copol'};
ORIENTATIONS = {'face_up', 'upright_x'};
% The customer's LOS model at their nominal settings, and their NLOS model.
CHANNELS = struct('label', {'LOS', 'NLOS'}, 'model', {'D', 'A'}, ...
                  'delay_spread_ns', {10, 10}, 'k_factor_db', {7, []});
% Reference SNRs: the low end, since the user specified low transmit power. Units: dB.
SNR_REF_DB = [-10 -5 0 5 10];
% Channel draws per configuration. 4000 puts about 40 draws below the 1% point.
N_REALIZATIONS = 4000;
% Samples per estimate: about one 6.4 us Wi-Fi long training field at 20 MS/s.
N_SNAPSHOTS = 128;
% Sample counts for the K sweep, and the draws used for it.
SNAPSHOT_SWEEP = [8 16 32 64 128 256];
N_SWEEP_REALIZATIONS = 2000;
% Steering scan resolution. Units: degrees.
SCAN_STEP_DEG = 2;
% Base seed; each configuration gets its own stream derived from it.
BASE_SEED = 20261008;

RECEIVERS = {'single element', 'best element', 'steering', 'eigen-beam', 'oracle'};
n_receivers = numel(RECEIVERS);
n_snr = numel(SNR_REF_DB);

room = customer_room();
results_folder = fullfile(repository_root, 'Room-optimization', 'results', ...
                          [datestr(now, 'yyyymmdd_HHMMSS'), '_narrowband']);
mkdir(results_folder);

% ────────────────────────── MAIN SWEEP ────────────────────────────

configurations = struct('array', {}, 'component', {}, 'orientation', {}, 'channel', {}, ...
                        'output_snr_db', {}, 'ap_in_front', {}, 'device_position_m', {});
summary_rows = {};
configuration_index = 0;
for a = 1:size(ARRAYS, 1)
    array = load_device_array(fullfile(repository_root, 'data', ARRAYS{a, 1}), ARRAYS{a, 2});
    scan_manifold = steering_scan_grid(array, SCAN_STEP_DEG);
    for o = 1:numel(ORIENTATIONS)
        local_axes = device_orientation(ORIENTATIONS{o});
        for c = 1:numel(CHANNELS)
            configuration_index = configuration_index + 1;
            channel_settings = CHANNELS(c);
            profile = cdl_profile(channel_settings.model, channel_settings.delay_spread_ns, ...
                                  channel_settings.k_factor_db);
            stream = RandStream('mt19937ar', 'Seed', BASE_SEED + configuration_index);

            output_snr = zeros(N_REALIZATIONS, n_snr, n_receivers);
            ap_in_front = false(N_REALIZATIONS, 1);
            device_position_m = zeros(N_REALIZATIONS, 3);
            for r = 1:N_REALIZATIONS
                rays = generate_room_rays(profile, room, stream);
                channel = channel_vector(array, rays, local_axes);
                % Truth kept for analysis only: is the AP on the array's face side?
                ap_in_front(r) = rays.los_direction * local_axes(:, 3) > 0;
                device_position_m(r, :) = rays.device_position_m;
                for s = 1:n_snr
                    noise_power = 10 ^ (-SNR_REF_DB(s) / 10);
                    output_snr(r, s, :) = score_receivers(channel, noise_power, N_SNAPSHOTS, ...
                                                          scan_manifold, stream);
                end
            end

            configurations(end + 1) = struct( ...
                'array', array.name, 'component', array.component_name, ...
                'orientation', ORIENTATIONS{o}, 'channel', channel_settings.label, ...
                'output_snr_db', output_snr, 'ap_in_front', ap_in_front, ...
                'device_position_m', device_position_m); %#ok<AGROW>
            summary_rows = [summary_rows; summarize(configurations(end), SNR_REF_DB, RECEIVERS)]; %#ok<AGROW>
            fprintf('done: %-18s %-10s %-4s\n', array.name, ORIENTATIONS{o}, channel_settings.label);
        end
    end
end

summary = cell2table(summary_rows, 'VariableNames', ...
    {'array', 'orientation', 'channel', 'subset', 'n_draws', 'snr_ref_db', 'receiver', ...
     'mean_db', 'median_db', 'p5_db', 'p1_db', 'median_gap_to_oracle_db'});
writetable(summary, fullfile(results_folder, 'summary.csv'));

% ────────────────────────── SNAPSHOT-COUNT SWEEP ──────────────────

% Lowest SNR, face-up, LOS: where the blind estimate has least to work with.
sweep_rows = {};
for a = 1:size(ARRAYS, 1)
    array = load_device_array(fullfile(repository_root, 'data', ARRAYS{a, 1}), ARRAYS{a, 2});
    local_axes = device_orientation('face_up');
    profile = cdl_profile(CHANNELS(1).model, CHANNELS(1).delay_spread_ns, CHANNELS(1).k_factor_db);
    stream = RandStream('mt19937ar', 'Seed', BASE_SEED + 100 + a);
    noise_power = 10 ^ (-min(SNR_REF_DB) / 10);
    gap_db = zeros(N_SWEEP_REALIZATIONS, numel(SNAPSHOT_SWEEP));
    for r = 1:N_SWEEP_REALIZATIONS
        rays = generate_room_rays(profile, room, stream);
        channel = channel_vector(array, rays, local_axes);
        oracle_db = output_snr_db(channel, channel, noise_power);
        for k = 1:numel(SNAPSHOT_SWEEP)
            snapshots = simulate_room_snapshots(channel, noise_power, SNAPSHOT_SWEEP(k), stream);
            gap_db(r, k) = oracle_db - output_snr_db(eigen_beam_weights(snapshots), channel, noise_power);
        end
    end
    for k = 1:numel(SNAPSHOT_SWEEP)
        sweep_rows(end + 1, :) = {array.name, 'face_up', 'LOS', min(SNR_REF_DB), SNAPSHOT_SWEEP(k), ...
                                  median(gap_db(:, k)), percentile_value(gap_db(:, k), 95)}; %#ok<AGROW>
    end
end
snapshot_sweep = cell2table(sweep_rows, 'VariableNames', ...
    {'array', 'orientation', 'channel', 'snr_ref_db', 'n_snapshots', ...
     'median_gap_to_oracle_db', 'p95_gap_to_oracle_db'});
writetable(snapshot_sweep, fullfile(results_folder, 'snapshot_sweep.csv'));

settings = struct('snr_ref_db', SNR_REF_DB, 'receivers', {RECEIVERS}, ...
                  'n_realizations', N_REALIZATIONS, 'n_snapshots', N_SNAPSHOTS, ...
                  'scan_step_deg', SCAN_STEP_DEG, 'base_seed', BASE_SEED, 'room', room);
save(fullfile(results_folder, 'narrowband_raw.mat'), 'configurations', 'settings', ...
     'summary', 'snapshot_sweep');
fprintf('results: %s\n', results_folder);
end

function snr_db = score_receivers(channel, noise_power, n_snapshots, scan_manifold, stream)
% One noisy observation, five receivers, each scored on the true channel.
snapshots = simulate_room_snapshots(channel, noise_power, n_snapshots, stream);
single_element = zeros(numel(channel), 1);
single_element(1) = 1;
weights = {single_element, best_element_weights(snapshots), ...
           steering_weights(snapshots, scan_manifold), eigen_beam_weights(snapshots), channel};
snr_db = zeros(1, numel(weights));
for k = 1:numel(weights)
    snr_db(k) = output_snr_db(weights{k}, channel, noise_power);
end
end

function rows = summarize(configuration, snr_ref_db, receivers)
% Statistics per SNR and receiver, over all draws and, for the upright
% orientation, separately for the AP in front of and behind the array.
subsets = {'all', true(size(configuration.ap_in_front))};
if strcmp(configuration.orientation, 'upright_x')
    subsets = [subsets; {'AP in front', configuration.ap_in_front; ...
                         'AP behind', ~configuration.ap_in_front}];
end
oracle_index = numel(receivers);
rows = {};
for g = 1:size(subsets, 1)
    keep = subsets{g, 2};
    for s = 1:numel(snr_ref_db)
        oracle = configuration.output_snr_db(keep, s, oracle_index);
        for k = 1:numel(receivers)
            values = configuration.output_snr_db(keep, s, k);
            rows(end + 1, :) = {configuration.array, configuration.orientation, ...
                configuration.channel, subsets{g, 1}, nnz(keep), snr_ref_db(s), receivers{k}, ...
                10 * log10(mean(10 .^ (values / 10))), median(values), ...
                percentile_value(values, 5), percentile_value(values, 1), ...
                median(oracle - values)}; %#ok<AGROW>
        end
    end
end
end
