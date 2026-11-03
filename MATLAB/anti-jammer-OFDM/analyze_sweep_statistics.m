% ══════════════════════════════════════════════════════════════════
% ANALYZE_SWEEP_STATISTICS
% Statistics of the measured-band study over angles and seeds.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% Reads every shard written by sweep_statistics_shard, checks the design is
% complete, and reduces it to the numbers the report draws.
%
% THE UNIT OF ANALYSIS IS THE ANGLE PAIR, not the case. The five seeds of one
% pair share its geometry, so they are not independent samples; treating them
% as such would shrink every interval five-fold. Each pair is first reduced to
% its seed median (or, for rates, the fraction of its seeds that pass), and
% intervals come from a cluster bootstrap that resamples pairs.
%
%   gap          oracle_mm - method_mm: dB below the best single weight on
%                the measured band. 0 is perfect.
%   rate_25/16/5 share of cases with MER >= 25 / 16 / 5 dB (54 / 24 / 6 Mb/s).
%   within_1     share of cases within 1 dB of the oracle.
%   pred_error   method_ll - method_mm: what the one-frequency model predicted
%                minus what the measured band gives. > 0 means optimistic.
%   built_cost   method_mm - method_lm: the loss from building the weights on
%                the model and running them on the real band (model-based
%                methods only; max SINR adapts to what it receives).
%   seed_sd      standard deviation of a method's MER over the seeds of one pair.
%
% The random pairs are the population estimate; the grid pairs feed the
% heatmaps. Both sets are summarised separately and pooled.
%
% Percentiles: linear interpolation between order statistics at (n-1)p.
% Intervals: 95 %, percentile bootstrap, N_BOOTSTRAP resamples of pairs.
%
% OUTPUT: results/sweep_statistics.json (+ .mat).

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
results_dir = fullfile(this_folder, 'results');
shard_dir   = fullfile(results_dir, 'sweep_statistics');

N_BOOTSTRAP    = 2000;
BOOTSTRAP_SEED = 20261102;
RATE_DB        = [25, 16, 5];
WITHIN_DB      = 1;
METHODS        = {'detect_and_null', 'max_sinr', 'frequency_aware_null', 'band_null'};
MODEL_BASED    = {'detect_and_null', 'frequency_aware_null', 'band_null'};
SET_NAMES      = {'grid', 'random'};

[~, seeds, arrays, jsr_list, grid_axes] = sweep_statistics_design();
designs = cell(size(arrays, 1), 1);      % per array, from its shards
guards  = cell(size(arrays, 1), 1);

%% ────────────────────── LOAD AND CHECK ───────────────────────────

listing = dir(fullfile(shard_dir, '*.mat'));
if isempty(listing)
    error('analyze_sweep_statistics:NoShards', 'No shard files in %s', shard_dir);
end
all_rows = [];
array_of_row = [];
pair_of_row  = [];
array_names = arrays(:, 1);
for n = 1:numel(listing)
    shard = load(fullfile(listing(n).folder, listing(n).name));
    if isempty(all_rows)
        columns = shard.columns;
    elseif ~isequal(columns, shard.columns)
        error('analyze_sweep_statistics:Columns', 'Column layout differs in %s', listing(n).name);
    end
    % A shard runs its pairs in order, every seed of a pair in a row (see
    % sweep_statistics_shard), so the pair index of each row follows from the
    % file name. Matching on angles would not do: one random pair repeats.
    hit = find(cellfun(@(a) startsWith(listing(n).name, a), array_names));   % [MATLAB] startsWith: R2016b+
    if isempty(designs{hit(end)})
        designs{hit(end)} = shard.design;
        guards{hit(end)}  = shard.guard_deg;
    elseif ~isequal(designs{hit(end)}, shard.design)
        error('analyze_sweep_statistics:Design', 'Design differs between shards of %s.', array_names{hit(end)});
    end
    tokens = regexp(listing(n).name, '_shard(\d+)of(\d+)\.mat$', 'tokens', 'once');
    shard_index = str2double(tokens{1});
    n_shards    = str2double(tokens{2});
    pairs = find(mod((1:size(shard.design, 1)) - 1, n_shards) == shard_index - 1);
    rows_pairs = repelem(pairs(:), numel(seeds));
    rows_pairs = rows_pairs(1:shard.row);
    all_rows     = [all_rows; shard.rows(1:shard.row, :)]; %#ok<AGROW>
    array_of_row = [array_of_row; hit(end) * ones(shard.row, 1)]; %#ok<AGROW>
    pair_of_row  = [pair_of_row; rows_pairs]; %#ok<AGROW>
end
col = @(name) find(strcmp(columns, name));
for i = 1:size(arrays, 1)
    mine = array_of_row == i;
    if any(all_rows(mine, col('signal_deg')) ~= designs{i}(pair_of_row(mine), 2) | ...
           all_rows(mine, col('jammer_deg')) ~= designs{i}(pair_of_row(mine), 3))
        error('analyze_sweep_statistics:Order', 'Shard rows of %s are not in design order.', arrays{i, 1});
    end
end

for i = 1:size(arrays, 1)
    expected = size(designs{i}, 1) * numel(seeds);
    for j = jsr_list
        found = sum(array_of_row == i & all_rows(:, col('jsr_db')) == j);
        if found ~= expected
            error('analyze_sweep_statistics:Incomplete', ...
                '%s at JSR %+d dB has %d cases; the design has %d.', arrays{i, 1}, j, found, expected);
        end
    end
end
fprintf('%d cases loaded: %d arrays x %d JSR x (%s) pairs x %d seeds\n', size(all_rows, 1), ...
        size(arrays, 1), numel(jsr_list), num2str(cellfun(@(d) size(d, 1), designs).'), numel(seeds));

%% ────────────────────── REDUCE ───────────────────────────────────

stream = RandStream('mt19937ar', 'Seed', BOOTSTRAP_SEED);
groups = {};
for i = 1:size(arrays, 1)
    design = designs{i};
    for j = jsr_list
        in_group = array_of_row == i & all_rows(:, col('jsr_db')) == j;
        rows = all_rows(in_group, :);
        case_pair = pair_of_row(in_group);

        % Pair-level tables, in design order.
        n_pairs = size(design, 1);
        pair = struct('set', design(:, 1).', 'signal_deg', design(:, 2).', 'jammer_deg', design(:, 3).');
        reduce = @(values) accumarray(case_pair, values, [n_pairs, 1], @median, NaN).';
        pair.oracle_mm = reduce(rows(:, col('oracle_mm')));
        pair.oracle_ll = reduce(rows(:, col('oracle_ll')));
        pair.jnr_db    = reduce(rows(:, col('jnr_db')));
        for m = [{'no_nulling'}, METHODS]
            name = m{1};
            pair.mm.(name) = reduce(rows(:, col([name '_mm'])));
            pair.ll.(name) = reduce(rows(:, col([name '_ll'])));
            pair.lm.(name) = reduce(rows(:, col([name '_lm'])));
            pair.seed_sd.(name) = accumarray(case_pair, rows(:, col([name '_mm'])), [n_pairs, 1], @std, NaN).';
        end

        group = struct('array', arrays{i, 1}, 'component', arrays{i, 3}, 'jsr_db', j, ...
                       'n_grid_pairs', sum(design(:, 1) == 1), 'n_random_pairs', sum(design(:, 1) == 2), ...
                       'guard_deg', guards{i});
        for s = 1:numel(SET_NAMES) + 1
            if s <= numel(SET_NAMES)
                set_name = SET_NAMES{s};
                in_set = design(:, 1).' == s;
            else
                set_name = 'pooled';
                in_set = true(1, n_pairs);
            end
            summary = struct('n_pairs', sum(in_set));
            summary.oracle = describe(pair.oracle_mm(in_set));
            summary.oracle.rate_25 = rate_with_ci(rows, case_pair, in_set, rows(:, col('oracle_mm')) >= 25, stream, N_BOOTSTRAP);
            for m = METHODS
                name = m{1};
                mm = rows(:, col([name '_mm']));
                gap = pair.oracle_mm(in_set) - pair.mm.(name)(in_set);
                entry = struct();
                entry.mer = describe(pair.mm.(name)(in_set));
                entry.gap = describe(gap);
                entry.gap.median_ci = bootstrap_ci(gap, @median, stream, N_BOOTSTRAP);
                entry.gap.mean_ci   = bootstrap_ci(gap, @mean,   stream, N_BOOTSTRAP);
                for r = RATE_DB
                    entry.(sprintf('rate_%d', r)) = rate_with_ci(rows, case_pair, in_set, mm >= r, stream, N_BOOTSTRAP);
                end
                entry.within_1 = rate_with_ci(rows, case_pair, in_set, ...
                    rows(:, col('oracle_mm')) - mm <= WITHIN_DB, stream, N_BOOTSTRAP);
                entry.pred_error = describe(pair.ll.(name)(in_set) - pair.mm.(name)(in_set));
                entry.pred_error.mean_ci = bootstrap_ci(pair.ll.(name)(in_set) - pair.mm.(name)(in_set), @mean, stream, N_BOOTSTRAP);
                if any(strcmp(name, MODEL_BASED))
                    built = pair.mm.(name)(in_set) - pair.lm.(name)(in_set);
                    entry.built_cost = describe(built);
                    entry.built_cost.mean_ci = bootstrap_ci(built, @mean, stream, N_BOOTSTRAP);
                end
                entry.seed_sd = describe(pair.seed_sd.(name)(in_set));
                summary.(name) = entry;
            end
            % Head to head, paired per angle pair.
            for versus = {'frequency_aware_null', 'band_null', 'detect_and_null'}
                difference = pair.mm.(versus{1})(in_set) - pair.mm.max_sinr(in_set);
                head = describe(difference);
                head.median_ci = bootstrap_ci(difference, @median, stream, N_BOOTSTRAP);
                head.share_not_worse = mean(difference >= -0.1);
                summary.(['vs_max_sinr_' versus{1}]) = head;
            end
            summary.oracle_pred_error = describe(pair.oracle_ll(in_set) - pair.oracle_mm(in_set));
            group.(set_name) = summary;
        end

        % Detector and fix diagnostics, over all cases.
        jammer_deg = rows(:, col('jammer_deg'));
        group.diagnostics = struct( ...
            'detector_exact',    mean(rows(:, col('detector_deg_m')) == jammer_deg), ...
            'detector_within_1', mean(abs(rows(:, col('detector_deg_m')) - jammer_deg) <= 1), ...
            'fix1_angle_exact',  mean(rows(:, col('fix1_deg_m')) == jammer_deg), ...
            'fix1_tone_error_khz_max', 1e3 * max(abs(rows(:, col('fix1_tone_mhz_m')) - 3.28125)), ...
            'band_angle_exact',  mean(rows(:, col('band_deg_m')) == jammer_deg), ...
            'band_rank_measured', histcounts_int(rows(:, col('band_rank_m'))), ...
            'band_rank_model',    histcounts_int(rows(:, col('band_rank_l'))));

        % Heatmaps over the grid pairs: seed-median values on (signal, jammer).
        grid_signal = grid_axes.signal_deg;
        grid_jammer = grid_axes.jammer_deg;
        heat = struct('signal_deg', grid_signal, 'jammer_deg', grid_jammer);
        heat.oracle = to_grid(pair.oracle_mm, design, grid_signal, grid_jammer);
        for m = METHODS
            name = m{1};
            heat.gap.(name)        = to_grid(pair.oracle_mm - pair.mm.(name), design, grid_signal, grid_jammer);
            heat.pred_error.(name) = to_grid(pair.ll.(name) - pair.mm.(name), design, grid_signal, grid_jammer);
        end
        group.heat  = heat;
        group.pairs = pair;
        groups{end + 1} = group; %#ok<SAGROW>
        fprintf('%-22s JSR %+d: pooled median gap  d&n %.1f  maxSINR %.1f  fix1 %.1f  fix2 %.1f dB\n', ...
                arrays{i, 1}, j, group.pooled.detect_and_null.gap.p50, group.pooled.max_sinr.gap.p50, ...
                group.pooled.frequency_aware_null.gap.p50, group.pooled.band_null.gap.p50);
    end
end

%% ────────────────────── SAVE ─────────────────────────────────────

meta = struct('seeds', seeds, 'jsr_db', jsr_list, 'n_bootstrap', N_BOOTSTRAP, ...
              'rate_db', RATE_DB, 'within_db', WITHIN_DB, 'n_cases', size(all_rows, 1), ...
              'tone_mhz', 3.28125, 'snr_db', 20);
statistics = struct('meta', meta, 'groups', {groups});
save(fullfile(results_dir, 'sweep_statistics.mat'), 'statistics');
handle = fopen(fullfile(results_dir, 'sweep_statistics.json'), 'w');
fwrite(handle, jsonencode(statistics));
fclose(handle);
fprintf('wrote results/sweep_statistics.json\n');


% ────────────────────────── HELPERS ───────────────────────────────

function d = describe(values)
% Five percentiles and the mean of a vector.
values = values(~isnan(values));
d = struct('p5', percentile(values, 5), 'p25', percentile(values, 25), 'p50', percentile(values, 50), ...
           'p75', percentile(values, 75), 'p95', percentile(values, 95), 'mean', mean(values), ...
           'min', min(values), 'max', max(values));
end

function q = percentile(values, p)
% Linear interpolation between order statistics at (n-1)p/100.
% [MATLAB] prctile needs the Statistics Toolbox; this does not.
values = sort(values(:));
n = numel(values);
if n == 0, q = NaN; return; end
position = 1 + (n - 1) * p / 100;
low = floor(position);
high = min(low + 1, n);
q = values(low) + (position - low) * (values(high) - values(low));
end

function ci = bootstrap_ci(pair_values, statistic, stream, n_bootstrap)
% 95 % percentile bootstrap of statistic over resampled pairs.
pair_values = pair_values(~isnan(pair_values));
n = numel(pair_values);
draws = zeros(n_bootstrap, 1);
for b = 1:n_bootstrap
    draws(b) = statistic(pair_values(randi(stream, n, n, 1)));
end
ci = [percentile(draws, 2.5), percentile(draws, 97.5)];
end

function r = rate_with_ci(rows, case_pair, in_set, passes, stream, n_bootstrap)
% Share of cases that pass, as the mean over pairs of each pair's passing
% share (every pair has the same number of seeds), with a pair bootstrap.
pairs = find(in_set);
share = zeros(1, numel(pairs));
for k = 1:numel(pairs)
    share(k) = mean(passes(case_pair == pairs(k)));
end
r = struct('value', mean(share), 'ci', bootstrap_ci(share, @mean, stream, n_bootstrap));
end

function grid = to_grid(pair_values, design, grid_signal, grid_jammer)
% (n_jammer x n_signal) matrix of the grid pairs' values; NaN where excluded.
grid = NaN(numel(grid_jammer), numel(grid_signal));
for p = find(design(:, 1) == 1).'
    grid(grid_jammer == design(p, 3), grid_signal == design(p, 2)) = pair_values(p);
end
end

function counts = histcounts_int(values)
% Counts of the integer values 0..max as a row; NaN ignored.
values = values(~isnan(values));
counts = accumarray(values(:) + 1, 1).';
end
