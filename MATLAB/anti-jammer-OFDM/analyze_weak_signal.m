% ══════════════════════════════════════════════════════════════════
% ANALYZE_WEAK_SIGNAL
% Statistics of the weak-signal / weak-jammer study [C1].
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
% Reads every shard written by weak_signal_shard, checks the design is
% complete, and reduces each (array, port SNR, port JNR) cell to the numbers
% the report draws. Conventions as analyze_sweep_statistics:
%
% THE UNIT OF ANALYSIS IS THE ANGLE PAIR. Each pair is reduced to its seed
% median (rates: the share of its seeds that pass); intervals are a cluster
% bootstrap over pairs. The cell statistics pool the published and random pairs.
%
%   gap           oracle - method: dB below the best single weight. 0 is perfect.
%   rate_25/16/5  share of cases with MER >= 25 / 16 / 5 dB (54 / 24 / 6 Mb/s).
%   worse_than_none  share of pairs where the method's MER is more than 0.1 dB
%                 below no nulling: where nulling costs rather than pays (H1.4).
%   ltf           MER after the receiver's own LTF equalisation (median).
%   ber           raw 64-QAM bit error rate, mean over cases (a footnote).
%
% OUTPUT: results/weak_signal.json (+ .mat).

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
results_dir = fullfile(this_folder, 'results');
shard_dir   = fullfile(results_dir, 'weak_signal');

N_BOOTSTRAP    = 2000;
BOOTSTRAP_SEED = 20261102;
RATE_DB        = [25, 16, 5];
NOT_WORSE_DB   = 0.1;
METHODS        = {'no_nulling', 'detect_and_null', 'max_sinr', 'frequency_aware_null'};
TONE_MHZ       = 3.28125;

[~, seeds, arrays, snr_list, jnr_list] = weak_signal_design();
n_per_pair = numel(jnr_list) * numel(seeds);

%% ────────────────────── LOAD AND CHECK ───────────────────────────

all_rows = [];
array_of_row = [];
pair_of_row  = [];
designs = cell(size(arrays, 1), 1);
for i = 1:size(arrays, 1)
    for s = snr_list
        file = fullfile(shard_dir, sprintf('%s_snr%d.mat', arrays{i, 1}, s));
        if ~exist(file, 'file')
            error('analyze_weak_signal:MissingShard', 'Missing shard %s', file);
        end
        shard = load(file);
        if isempty(all_rows)
            columns = shard.columns;
        elseif ~isequal(columns, shard.columns)
            error('analyze_weak_signal:Columns', 'Column layout differs in %s', file);
        end
        if isempty(designs{i})
            designs{i} = shard.pairs;
        elseif ~isequal(designs{i}, shard.pairs)
            error('analyze_weak_signal:Design', 'Pairs differ between shards of %s.', arrays{i, 1});
        end
        expected = size(shard.pairs, 1) * n_per_pair;
        if shard.row ~= expected
            error('analyze_weak_signal:Incomplete', '%s has %d cases; the design has %d.', ...
                  file, shard.row, expected);
        end
        % weak_signal_shard writes pair-major: every JNR and seed of a pair in a row.
        rows_pairs = repelem((1:size(shard.pairs, 1)).', n_per_pair);
        all_rows     = [all_rows; shard.rows(1:shard.row, :)]; %#ok<AGROW>
        array_of_row = [array_of_row; i * ones(shard.row, 1)]; %#ok<AGROW>
        pair_of_row  = [pair_of_row; rows_pairs]; %#ok<AGROW>
    end
end
col = @(name) find(strcmp(columns, name));
for i = 1:size(arrays, 1)
    mine = array_of_row == i;
    if any(all_rows(mine, col('signal_deg')) ~= designs{i}(pair_of_row(mine), 2) | ...
           all_rows(mine, col('jammer_deg')) ~= designs{i}(pair_of_row(mine), 3))
        error('analyze_weak_signal:Order', 'Shard rows of %s are not in design order.', arrays{i, 1});
    end
end
if ~all(isfinite(all_rows(:, col('oracle'))))
    error('analyze_weak_signal:NonFinite', 'Non-finite oracle MER in the shards.');
end
fprintf('%d cases loaded: %d arrays x %d SNR x %d JNR x (%s) pairs x %d seeds\n', size(all_rows, 1), ...
        size(arrays, 1), numel(snr_list), numel(jnr_list), ...
        num2str(cellfun(@(d) size(d, 1), designs).'), numel(seeds));

%% ────────────────────── REDUCE ───────────────────────────────────

stream = RandStream('mt19937ar', 'Seed', BOOTSTRAP_SEED);
cells = {};
for i = 1:size(arrays, 1)
    design  = designs{i};
    n_pairs = size(design, 1);
    for s = snr_list
        for j = jnr_list
            in_cell = array_of_row == i & all_rows(:, col('snr_port_db')) == s & ...
                      all_rows(:, col('jnr_port_db')) == j;
            rows = all_rows(in_cell, :);
            case_pair = pair_of_row(in_cell);
            reduce = @(values) accumarray(case_pair, values, [n_pairs, 1], @median, NaN).';

            oracle = reduce(rows(:, col('oracle')));
            entry_of = struct();
            entry_of.oracle = describe(oracle);
            for r = RATE_DB
                entry_of.oracle.(sprintf('rate_%d', r)) = ...
                    rate_with_ci(case_pair, n_pairs, rows(:, col('oracle')) >= r, stream, N_BOOTSTRAP);
            end
            pair_mer = struct();
            for m = METHODS
                name = m{1};
                mer = rows(:, col([name '_mer']));
                pair_mer.(name) = reduce(mer);
                gap = oracle - pair_mer.(name);
                entry = struct();
                entry.mer = describe(pair_mer.(name));
                entry.gap = describe(gap);
                entry.gap.median_ci = bootstrap_ci(gap, @median, stream, N_BOOTSTRAP);
                for r = RATE_DB
                    entry.(sprintf('rate_%d', r)) = rate_with_ci(case_pair, n_pairs, mer >= r, stream, N_BOOTSTRAP);
                end
                entry.ltf_p50  = percentile(reduce(rows(:, col([name '_ltf']))), 50);
                entry.ber_mean = mean(rows(:, col([name '_ber'])));
                entry.seed_sd_max = max(accumarray(case_pair, mer, [n_pairs, 1], @std, NaN));
                entry_of.(name) = entry;
            end
            for m = METHODS(2:end)
                name = m{1};
                entry_of.(name).worse_than_none = ...
                    mean(pair_mer.(name) < pair_mer.no_nulling - NOT_WORSE_DB);
                entry_of.(name).gain_over_none = describe(pair_mer.(name) - pair_mer.no_nulling);
            end

            detector_error = rows(:, col('detector_error_deg'));
            diagnostics = struct( ...
                'detect_fraction_mean', mean(rows(:, col('detect_fraction'))), ...
                'detect_fraction_min',  min(rows(:, col('detect_fraction'))), ...
                'detector_error_p50',   percentile(detector_error, 50), ...
                'detector_error_max',   max(detector_error(~isnan(detector_error))), ...
                'fix1_tone_error_khz_max', 1e3 * max(abs(rows(:, col('fix1_tone_mhz')) - TONE_MHZ)));
            if isempty(diagnostics.detector_error_max)
                diagnostics.detector_error_max = NaN;
            end

            % The published pairs, one row each, for the headline table.
            published = struct('signal_deg', {}, 'jammer_deg', {}, 'oracle', {}, 'mer', {});
            for p = find(design(:, 1) == 1).'
                values = cellfun(@(name) pair_mer.(name)(p), METHODS);
                published(end + 1) = struct('signal_deg', design(p, 2), 'jammer_deg', design(p, 3), ...
                                            'oracle', oracle(p), 'mer', values); %#ok<SAGROW>
            end

            cells{end + 1} = struct('array', arrays{i, 1}, 'component', arrays{i, 3}, ...
                'snr_port_db', s, 'jnr_port_db', j, 'n_pairs', n_pairs, ...
                'stats', entry_of, 'diagnostics', diagnostics, 'published', published, ...
                'pair_gap_max_sinr', oracle - pair_mer.max_sinr, ...
                'pair_gap_fix1', oracle - pair_mer.frequency_aware_null); %#ok<SAGROW>
            fprintf('%-22s SNR %+3d JNR %+3d: oracle %5.1f  gap  none %5.1f  d&n %5.1f  maxSINR %5.1f  fix1 %5.1f dB  detect %.2f\n', ...
                arrays{i, 1}, s, j, entry_of.oracle.p50, entry_of.no_nulling.gap.p50, ...
                entry_of.detect_and_null.gap.p50, entry_of.max_sinr.gap.p50, ...
                entry_of.frequency_aware_null.gap.p50, diagnostics.detect_fraction_mean);
        end
    end
end

%% ────────────────────── SAVE ─────────────────────────────────────

meta = struct('seeds', seeds, 'snr_port_db', snr_list, 'jnr_port_db', jnr_list, ...
              'n_bootstrap', N_BOOTSTRAP, 'rate_db', RATE_DB, 'n_cases', size(all_rows, 1), ...
              'tone_mhz', TONE_MHZ, 'methods', {METHODS}, ...
              'arrays', {arrays(:, 1).'}, 'pairs', {designs.'});
weak_signal = struct('meta', meta, 'cells', {cells});
save(fullfile(results_dir, 'weak_signal.mat'), 'weak_signal');
handle = fopen(fullfile(results_dir, 'weak_signal.json'), 'w');
fwrite(handle, jsonencode(weak_signal));
fclose(handle);
fprintf('wrote results/weak_signal.json\n');


% ────────────────────────── HELPERS ───────────────────────────────

function d = describe(values)
% Five percentiles, mean, min and max of a vector.
values = values(~isnan(values));
d = struct('p5', percentile(values, 5), 'p25', percentile(values, 25), 'p50', percentile(values, 50), ...
           'p75', percentile(values, 75), 'p95', percentile(values, 95), 'mean', mean(values), ...
           'min', min(values), 'max', max(values));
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

function r = rate_with_ci(case_pair, n_pairs, passes, stream, n_bootstrap)
% Share of cases that pass: the mean over pairs of each pair's passing share
% (every pair has the same number of seeds), with a pair bootstrap.
share = accumarray(case_pair, double(passes), [n_pairs, 1], @mean, NaN).';
r = struct('value', mean(share), 'ci', bootstrap_ci(share, @mean, stream, n_bootstrap));
end
