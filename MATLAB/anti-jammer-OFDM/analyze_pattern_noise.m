function analyze_pattern_noise(variant)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_PATTERN_NOISE
% Statistics of the hardware pattern-noise study [C2].
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% Reads every shard written by pattern_noise_shard, checks the design is
% complete, and reduces each (array, cell, method, knob point) to the numbers
% the report draws.
%
% THE UNIT OF ANALYSIS IS THE ANGLE PAIR (as analyze_weak_signal). Per pair:
%   loss  = MER at zero error - MER on this hardware, for the SAME method,
%           pair and noise seed (decided with the user: a method is judged
%           against its own clean MER, so a clean gap is not counted twice).
%           Median over the 5 builds. Positive = worse.
%   gap   = oracle on the true patterns - MER (median over builds).
% Across pairs: median with a cluster-bootstrap 95 % CI, the 90th percentile
% and the worst pair.
%
% TOLERANCE per method and knob family: the error at which the median pair
% (and the 90th-percentile pair) first loses 3 dB, linearly interpolated
% between knob points (sigma in dB). Inf = not reached at the largest knob;
% -Inf = already lost at the smallest.
%
% HEAVIER LOADINGS (follow-up, 2026-11-03). Where a shard run with
% extra_loadings = HEAVY_LOADINGS exists (<array>_<cell>_l100-300-1000.mat), its
% max-SINR columns join the main shard's rows as further methods. The two runs
% share seeds, so their common columns must agree exactly; that is checked.
%
% OTHER ARRAYS (follow-up, 2026-11-25). analyze_pattern_noise('other_arrays')
% reduces the reduced run on the five arrays without a CST sweep (pattern_noise_design's
% 'other_arrays' variant, max SINR at 30 / 100 / 300) into
% results/pattern_noise_other.{mat,json}. The default run then carries that
% result as .other, so the one report shows both. Run 'other_arrays' first.
%
%   analyze_pattern_noise()                 % the swept arrays (default)
%   analyze_pattern_noise('other_arrays')
%
% OUTPUT: results/pattern_noise.json (+ .mat), or pattern_noise_other.*.

if nargin < 1
    variant = 'swept';
end

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
results_dir = fullfile(this_folder, 'results');
shard_dir   = fullfile(results_dir, 'pattern_noise');
out_name    = 'pattern_noise';
shard_suffix = '';

N_BOOTSTRAP    = 2000;
BOOTSTRAP_SEED = 20261103;
LOSS_DB        = 3;
METHODS        = {'no_nulling', 'detect_and_null', 'max_sinr', 'max_sinr_l10', 'max_sinr_l3', ...
                  'frequency_aware_null'};
FAMILY_NAMES   = {'baseline', 'phase', 'gain', 'sigma', 'combined'};
FAMILY_COLUMN  = [0, 2, 3, 4, 0];         % knob_points column that is the family's axis
HEAVY_LOADINGS = [100, 300, 1000];
HEAVY_METHODS  = arrayfun(@(l) sprintf('max_sinr_l%d', l), HEAVY_LOADINGS, 'UniformOutput', false);
HEAVY_SUFFIX   = ['_l' strjoin(arrayfun(@num2str, HEAVY_LOADINGS, 'UniformOutput', false), '-')];
if strcmp(variant, 'other_arrays')
    METHODS        = {'no_nulling', 'detect_and_null', 'max_sinr', 'max_sinr_l100', 'max_sinr_l300', ...
                      'frequency_aware_null'};
    HEAVY_METHODS  = {};
    HEAVY_LOADINGS = [];
    HEAVY_SUFFIX   = '_none';
    shard_dir      = fullfile(results_dir, 'pattern_noise_other');
    out_name       = 'pattern_noise_other';
    shard_suffix   = '_l100-300';
end

[~, knob_points, hardware_seeds, noise_seed, arrays, cells, correlation_deg] = pattern_noise_design([], variant);
n_runs = 1 + (size(knob_points, 1) - 1) * numel(hardware_seeds);

%% ────────────────────── LOAD AND CHECK ───────────────────────────

shards = cell(size(arrays, 1), numel(cells));
for i = 1:size(arrays, 1)
    for c = 1:numel(cells)
        file = fullfile(shard_dir, sprintf('%s_%s%s.mat', arrays{i, 1}, cells(c).name, shard_suffix));
        if ~exist(file, 'file')
            error('analyze_pattern_noise:MissingShard', 'Missing shard %s', file);
        end
        shard = load(file);
        if ~isequal(shard.knob_points, knob_points)
            error('analyze_pattern_noise:Design', 'Knob points differ in %s.', file);
        end
        expected = n_runs * size(shard.pairs, 1);
        if shard.row ~= expected
            error('analyze_pattern_noise:Incomplete', '%s has %d cases; the design has %d.', ...
                  file, shard.row, expected);
        end
        shard.methods = METHODS;
        shard.heavy_cases = 0;
        heavy_file = strrep(file, '.mat', [HEAVY_SUFFIX '.mat']);
        if exist(heavy_file, 'file')
            heavy = load(heavy_file);
            if heavy.row ~= expected || ~isequal(heavy.pairs, shard.pairs)
                error('analyze_pattern_noise:Heavy', '%s is incomplete or of another design.', heavy_file);
            end
            for common = {'knob', 'build', 'signal_deg', 'jammer_deg', 'oracle', 'max_sinr_mer', 'detect_and_null_mer'}
                a = shard.rows(1:expected, strcmp(shard.columns, common{1}));
                b = heavy.rows(1:expected, strcmp(heavy.columns, common{1}));
                if ~isequal(a, b)
                    error('analyze_pattern_noise:HeavyMismatch', '%s differs from the main shard in %s.', ...
                          heavy_file, common{1});
                end
            end
            new_columns = [strcat(HEAVY_METHODS, '_mer'), strcat(HEAVY_METHODS, '_ltf')];
            take = cellfun(@(n) find(strcmp(heavy.columns, n)), new_columns);
            shard.rows = [shard.rows(1:expected, :), heavy.rows(1:expected, take)];
            shard.columns = [shard.columns, new_columns];
            shard.methods = [METHODS, HEAVY_METHODS];
            shard.heavy_cases = heavy.row;
        end
        shards{i, c} = shard;
    end
end
n_main  = sum(cellfun(@(s) s.row, shards(:)));
n_heavy = sum(cellfun(@(s) s.heavy_cases, shards(:)));
fprintf('%d shards loaded, %d cases, plus %d heavier-loading cases\n', numel(shards), n_main, n_heavy);

%% ────────────────────── REDUCE ───────────────────────────────────

stream = RandStream('mt19937ar', 'Seed', BOOTSTRAP_SEED);
entries = {};
for i = 1:size(arrays, 1)
    for c = 1:numel(cells)
        shard = shards{i, c};
        rows = shard.rows(1:shard.row, :);
        n_pairs = size(shard.pairs, 1);
        col = @(name) find(strcmp(shard.columns, name));
        pair_of = @(r) match_pair(r, shard.pairs, col);
        rows_pair = pair_of(rows);
        if any(rows(:, col('build')) == 0 & rows(:, col('knob')) ~= 1)
            error('analyze_pattern_noise:Order', 'Build 0 outside the baseline in %s.', cells(c).name);
        end

        baseline_rows = rows(rows(:, col('knob')) == 1, :);
        baseline_pair = rows_pair(rows(:, col('knob')) == 1);
        [~, order] = sort(baseline_pair);
        baseline_rows = baseline_rows(order, :);

        diagnostics = struct('knob', {}, 'detect_fraction_mean', {}, 'detector_error_p50', {}, ...
                             'detector_error_max', {}, 'oracle_p50', {});
        for k = 1:size(knob_points, 1)
            in_knob = rows(:, col('knob')) == k;
            errors = rows(in_knob, col('detector_error_deg'));
            diagnostics(k) = struct('knob', k, ...
                'detect_fraction_mean', mean(rows(in_knob, col('detect_fraction'))), ...
                'detector_error_p50', percentile(errors, 50), ...
                'detector_error_max', max([errors(~isnan(errors)); NaN]), ...
                'oracle_p50', percentile(accumarray(rows_pair(in_knob), rows(in_knob, col('oracle')), ...
                                                    [n_pairs, 1], @median, NaN), 50));
        end

        for m = shard.methods
            name = m{1};
            base_mer = baseline_rows(:, col([name '_mer']));
            points = struct('knob', {}, 'loss', {}, 'gap', {}, 'mer_p50', {}, 'ltf_p50', {}, ...
                            'build_sd_max', {});
            for k = 1:size(knob_points, 1)
                in_knob = rows(:, col('knob')) == k;
                mer = rows(in_knob, col([name '_mer']));
                pair = rows_pair(in_knob);
                loss_cases = base_mer(pair) - mer;
                loss = accumarray(pair, loss_cases, [n_pairs, 1], @median, NaN);
                gap  = accumarray(pair, rows(in_knob, col('oracle')) - mer, [n_pairs, 1], @median, NaN);
                pair_mer = accumarray(pair, mer, [n_pairs, 1], @median, NaN);
                ltf = accumarray(pair, rows(in_knob, col([name '_ltf'])), [n_pairs, 1], @median, NaN);
                loss_d = describe(loss);
                loss_d.median_ci = bootstrap_ci(loss, @median, stream, N_BOOTSTRAP);
                points(k) = struct('knob', k, 'loss', loss_d, 'gap', describe(gap), ...
                    'mer_p50', percentile(pair_mer, 50), 'ltf_p50', percentile(ltf, 50), ...
                    'build_sd_max', max(accumarray(pair, mer, [n_pairs, 1], @std, NaN)));
            end

            tolerance = struct();
            for f = 2:4
                in_family = find(knob_points(:, 1) == f - 1);
                if isempty(in_family)
                    continue                % a family the variant does not run
                end
                axis_values = knob_points(in_family, FAMILY_COLUMN(f)).';
                median_loss = arrayfun(@(k) points(k).loss.p50, in_family).';
                p90_loss    = arrayfun(@(k) points(k).loss.p90, in_family).';
                if f == 4
                    tolerance.(FAMILY_NAMES{f}) = struct( ...
                        'median', crossing(axis_values, median_loss, LOSS_DB), ...
                        'p90',    crossing(axis_values, p90_loss,    LOSS_DB));
                else
                    % the zero baseline is the family's first point (loss 0 by definition)
                    tolerance.(FAMILY_NAMES{f}) = struct( ...
                        'median', crossing([0, axis_values], [0, median_loss], LOSS_DB), ...
                        'p90',    crossing([0, axis_values], [0, p90_loss],    LOSS_DB));
                end
            end

            entries{end + 1} = struct('array', arrays{i, 1}, 'cell', cells(c).name, 'method', name, ...
                'baseline_mer_p50', percentile(base_mer, 50), 'points', points, ...
                'tolerance', tolerance); %#ok<SAGROW>
            fprintf('%-22s %-12s %-21s clean %5.1f  loss p50 at 1 deg %5.2f, combo %5.2f\n', ...
                arrays{i, 1}, cells(c).name, name, percentile(base_mer, 50), ...
                points(knob_points(:, 1) == 1 & knob_points(:, 2) == 1).loss.p50, ...
                points(knob_points(:, 1) == 4).loss.p50);
        end
        entries{end + 1} = struct('array', arrays{i, 1}, 'cell', cells(c).name, 'method', '_diagnostics', ...
            'baseline_mer_p50', NaN, 'points', diagnostics, 'tolerance', struct()); %#ok<SAGROW>
    end
end

%% ────────────────────── SAVE ─────────────────────────────────────

meta = struct('knob_points', knob_points, 'family_names', {FAMILY_NAMES}, ...
              'hardware_seeds', hardware_seeds, 'noise_seed', noise_seed, ...
              'correlation_deg', correlation_deg, 'loss_db', LOSS_DB, 'n_bootstrap', N_BOOTSTRAP, ...
              'methods', {[METHODS, HEAVY_METHODS]}, 'heavy_loadings', HEAVY_LOADINGS, 'cells', cells, 'arrays', {arrays(:, 1).'}, ...
              'pairs', {cellfun(@(s) s.pairs, shards(:, 1), 'UniformOutput', false).'}, ...
              'n_cases', n_main, 'n_heavy_cases', n_heavy);
% jsonencode writes -Inf/Inf as null; carry the sigma axis as text-safe numbers.
meta.knob_points(isinf(meta.knob_points)) = -999;
% Each array's size and how well its phase centres fit (the linear-phase band
% rests on them for the arrays without a sweep).
meta.n_elements = zeros(1, size(arrays, 1));
meta.aperture_wavelengths = zeros(1, size(arrays, 1));
meta.coherence_min = nan(1, size(arrays, 1));
for i = 1:size(arrays, 1)
    fit = load(fullfile(results_dir, sprintf('phase_centres_%s.mat', arrays{i, 1})));
    meta.n_elements(i) = size(fit.offsets_wavelengths, 1);
    meta.aperture_wavelengths(i) = max(max(fit.offsets_wavelengths) - min(fit.offsets_wavelengths));
    if isfield(fit, 'coherence')
        meta.coherence_min(i) = min(fit.coherence);
    end
end
meta.band_model = 'measured';
if strcmp(variant, 'other_arrays')
    meta.band_model = 'linear';
end
pattern_noise = struct('meta', meta, 'entries', {entries});
other_file = fullfile(results_dir, 'pattern_noise_other.mat');
if strcmp(variant, 'swept') && exist(other_file, 'file')
    other = load(other_file);
    pattern_noise.other = other.pattern_noise;
end
save(fullfile(results_dir, [out_name '.mat']), 'pattern_noise');
handle = fopen(fullfile(results_dir, [out_name '.json']), 'w');
fwrite(handle, jsonencode(pattern_noise));
fclose(handle);
fprintf('wrote results/%s.json\n', out_name);
end


% ────────────────────────── HELPERS ───────────────────────────────

function pair = match_pair(rows, pairs, col)
% Index of each row's (signal, jammer) pair in the design.
[found, pair] = ismember(rows(:, [col('signal_deg'), col('jammer_deg')]), pairs(:, 2:3), 'rows');
if ~all(found)
    error('analyze_pattern_noise:Pairs', 'Rows with a pair outside the design.');
end
end

function value = crossing(x, y, level)
% First x at which y reaches level, linear between points; Inf if never,
% -Inf if already at the first point. Encoded for JSON: 1e9 / -1e9.
value = 1e9;
if y(1) >= level
    value = -1e9;
    return
end
for k = 2:numel(x)
    if y(k) >= level
        value = x(k - 1) + (level - y(k - 1)) * (x(k) - x(k - 1)) / (y(k) - y(k - 1));
        return
    end
end
end

function d = describe(values)
% Percentiles, mean, min and max of a vector.
values = values(~isnan(values));
d = struct('p5', percentile(values, 5), 'p25', percentile(values, 25), 'p50', percentile(values, 50), ...
           'p75', percentile(values, 75), 'p90', percentile(values, 90), 'p95', percentile(values, 95), ...
           'mean', mean(values), 'min', min(values), 'max', max(values));
end

function q = percentile(values, p)
% Linear interpolation between order statistics at (n-1)p/100.
% [MATLAB] prctile needs the Statistics Toolbox; this does not.
values = sort(values(~isnan(values(:))));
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
