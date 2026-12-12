function output_path = build_room_explainer(results_folder)
% ══════════════════════════════════════════════════════════════════
% BUILD_ROOM_EXPLAINER
% Write the explainer page: the HTML template plus this run's real numbers.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   output_path = BUILD_ROOM_EXPLAINER(results_folder)
%
%   Reads narrowband_raw.mat from a run_room_narrowband folder, reduces it to
%   what the page draws, and injects it as JSON into
%   Room-optimization/report/explainer_template.html, replacing the
%   placeholder /*__ROOM_DATA__*/null. The page is written to
%   Room-optimization/room_beamforming_explained.html.
%
%   What the page receives (nothing it shows is typed in by hand):
%     sets       -- per array / orientation / channel / subset: output-SNR
%                   quantiles at a log-spaced probability grid, for every
%                   reference SNR and receiver (the CDF explorer), plus median,
%                   5% and 1% points (the overview chart);
%     threshold  -- eigen-beam loss to the oracle, binned by the true combined
%                   SNR, both arrays (the blind-estimation threshold chart);
%     sweep      -- the snapshot-count sweep;
%     layouts    -- element positions fitted from each array's pattern phase.
%
%   Inputs:
%       results_folder : a run_room_narrowband output folder.
%
%   Outputs:
%       output_path : the HTML file written.

repository_root = setup_room_paths();
addpath(fullfile(repository_root, 'MATLAB', 'anti-jammer-OFDM'));   % estimate_phase_centres
room_folder = fullfile(repository_root, 'Room-optimization');

% Probability grid for the CDFs: log-spaced from 0.1% to 100%.
N_PROBABILITIES = 61;
PROBABILITIES = logspace(-3, 0, N_PROBABILITIES);
% Threshold chart: bin width and the fewest draws a bin may hold. Units: dB, count.
BIN_EDGES_DB = -16:2:12;
MIN_BIN_COUNT = 50;
% Rounding of exported values. Units: dB.
EXPORT_RESOLUTION_DB = 0.01;

loaded = load(fullfile(results_folder, 'narrowband_raw.mat'));
configurations = loaded.configurations;
settings = loaded.settings;
n_receivers = numel(settings.receivers);
n_snr = numel(settings.snr_ref_db);

% ────────────────────────── OUTPUT-SNR DISTRIBUTIONS ──────────────

sets = {};
for c = 1:numel(configurations)
    configuration = configurations(c);
    subsets = {'all', true(size(configuration.ap_in_front))};
    if strcmp(configuration.orientation, 'upright_x')
        subsets = [subsets; {'AP in front', configuration.ap_in_front; ...
                             'AP behind', ~configuration.ap_in_front}]; %#ok<AGROW>
    end
    for g = 1:size(subsets, 1)
        keep = subsets{g, 2};
        quantiles = zeros(n_snr, n_receivers, N_PROBABILITIES);
        median_db = zeros(n_snr, n_receivers);
        p5_db = zeros(n_snr, n_receivers);
        p1_db = zeros(n_snr, n_receivers);
        for s = 1:n_snr
            for k = 1:n_receivers
                values = configuration.output_snr_db(keep, s, k);
                for p = 1:N_PROBABILITIES
                    quantiles(s, k, p) = percentile_value(values, 100 * PROBABILITIES(p));
                end
                median_db(s, k) = median(values);
                p5_db(s, k) = percentile_value(values, 5);
                p1_db(s, k) = percentile_value(values, 1);
            end
        end
        sets{end + 1} = struct( ...
            'array', configuration.array, 'orientation', configuration.orientation, ...
            'channel', configuration.channel, 'subset', subsets{g, 1}, 'n', nnz(keep), ...
            'quantiles', round_to(quantiles, EXPORT_RESOLUTION_DB), ...
            'median', round_to(median_db, EXPORT_RESOLUTION_DB), ...
            'p5', round_to(p5_db, EXPORT_RESOLUTION_DB), ...
            'p1', round_to(p1_db, EXPORT_RESOLUTION_DB)); %#ok<AGROW>
    end
end

% ────────────────────────── THRESHOLD BINS ────────────────────────

array_names = unique({configurations.array}, 'stable');
threshold = {};
for a = 1:numel(array_names)
    selected = find(strcmp({configurations.array}, array_names{a}));
    oracle_db = [];
    loss_db = [];
    for c = selected
        oracle = configurations(c).output_snr_db(:, :, n_receivers);
        eigen = configurations(c).output_snr_db(:, :, strcmp(settings.receivers, 'eigen-beam'));
        oracle_db = [oracle_db; oracle(:)]; %#ok<AGROW>
        loss_db = [loss_db; oracle(:) - eigen(:)]; %#ok<AGROW>
    end
    bin_low = [];
    bin_count = [];
    bin_median = [];
    for b = 1:numel(BIN_EDGES_DB) - 1
        inside = oracle_db >= BIN_EDGES_DB(b) & oracle_db < BIN_EDGES_DB(b + 1);
        if nnz(inside) >= MIN_BIN_COUNT
            bin_low(end + 1) = BIN_EDGES_DB(b); %#ok<AGROW>
            bin_count(end + 1) = nnz(inside); %#ok<AGROW>
            bin_median(end + 1) = median(loss_db(inside)); %#ok<AGROW>
        end
    end
    array = load_device_array(fullfile(repository_root, 'data', array_names{a}), ...
                              configurations(selected(1)).component);
    threshold{end + 1} = struct('array', array_names{a}, 'n_elements', array.n_elements, ...
        'bin_low', bin_low, 'bin_width', BIN_EDGES_DB(2) - BIN_EDGES_DB(1), ...
        'count', bin_count, 'median_loss', round_to(bin_median, EXPORT_RESOLUTION_DB)); %#ok<AGROW>
end

% ────────────────────────── SNAPSHOT SWEEP ────────────────────────

sweep_table = loaded.snapshot_sweep;
sweep = {};
for a = 1:numel(array_names)
    rows = sweep_table(strcmp(sweep_table.array, array_names{a}), :);
    sweep{end + 1} = struct('array', array_names{a}, 'snr_ref_db', rows.snr_ref_db(1), ...
        'n_snapshots', rows.n_snapshots.', ...
        'median', round_to(rows.median_gap_to_oracle_db.', EXPORT_RESOLUTION_DB), ...
        'p95', round_to(rows.p95_gap_to_oracle_db.', EXPORT_RESOLUTION_DB)); %#ok<AGROW>
end

% ────────────────────────── ELEMENT LAYOUTS ───────────────────────

layouts = {};
for a = 1:numel(array_names)
    selected = find(strcmp({configurations.array}, array_names{a}), 1);
    array = load_device_array(fullfile(repository_root, 'data', array_names{a}), ...
                              configurations(selected).component);
    offsets = estimate_phase_centres(array.element_patterns, array.theta_deg, array.phi_deg);
    layouts{end + 1} = struct('array', array_names{a}, ...
        'x', round(offsets(:, 1).' * 1000) / 1000, 'y', round(offsets(:, 2).' * 1000) / 1000); %#ok<AGROW>
end

% ────────────────────────── WRITE ─────────────────────────────────

data = struct( ...
    'probabilities', PROBABILITIES, ...
    'snr_ref_db', settings.snr_ref_db, ...
    'receivers', {settings.receivers}, ...
    'n_realizations', settings.n_realizations, ...
    'n_snapshots', settings.n_snapshots, ...
    'results_folder', strrep(results_folder((numel(room_folder) + 2):end), '\', '/'), ...
    'sets', {sets}, 'threshold', {threshold}, 'sweep', {sweep}, 'layouts', {layouts});
json_text = jsonencode(data);

template_path = fullfile(room_folder, 'report', 'explainer_template.html');
template = fileread(template_path);
placeholder = '/*__ROOM_DATA__*/null';
if ~contains(template, placeholder)
    error('build_room_explainer:Placeholder', 'Placeholder %s not found in %s.', placeholder, template_path);
end
page = strrep(template, placeholder, json_text);

output_path = fullfile(room_folder, 'room_beamforming_explained.html');
file_id = fopen(output_path, 'w', 'n', 'UTF-8');
cleanup = onCleanup(@() fclose(file_id));
fprintf(file_id, '%s', page);
fprintf('wrote %s (%.0f kB, data %.0f kB)\n', output_path, numel(page) / 1024, numel(json_text) / 1024);
end

function rounded = round_to(values, resolution)
% Round to a fixed resolution so the embedded JSON stays compact.
rounded = round(values / resolution) * resolution;
end
