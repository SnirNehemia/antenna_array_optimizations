function summary = analyze_loading_window()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_LOADING_WINDOW
% Pool E1's shards into the loading-window map, and print it.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_LOADING_WINDOW()
%
%   A CELL is (array, mismatch level, port SNR, port JNR). Its population is
%   every angle pair x every hardware build at that level (100 x 3; the
%   clean level has one build). Per cell and per loading the MEDIAN loss over
%   the population is taken, and the p90 alongside, so one bad geometry is
%   visible without setting the answer.
%
%   Per cell:
%     best_loading     : argmin over L of the median loss.
%     best_loss_db     : that median loss.
%     window_1db/3db   : [lo hi] loadings whose median loss is within 1 / 3 dB
%                        of the best (contiguous around the best on the grid).
%     closed           : best_loss_db > 3 -- no loading on the grid gets within
%                        3 dB of the oracle.
%     the same for the selective null over its thresholds.
%
%   Per (array, mismatch):
%     regret of each FIXED loading over all cells (median, worst), and of the
%     rule L = c N SNR_port with c fitted to minimise the worst regret.
%
%   Output:
%       summary : struct, also saved to loading_window/results/loading_window.mat
%                 and .json (the report input).

this_folder = fileparts(mfilename('fullpath'));
results_dir = fullfile(this_folder, 'results');
design = loading_window_design();
n_arrays = size(design.arrays, 1);
loads = design.loading_factors;
levels = design.mismatch_scale;
n_snr = numel(design.snr_port_db);
n_jnr = numel(design.jnr_port_db);
% Candidate offsets for the rule L = c N SNR_port, as 10 log10 c. Units: dB.
RULE_OFFSETS_DB = -30:1:10;

summary = struct('design', design, 'arrays', {{}});
for a = 1:n_arrays
    file = fullfile(results_dir, sprintf('%s.mat', design.arrays{a, 1}));
    if ~exist(file, 'file')
        fprintf('MISSING %s -- skipped\n', file);
        continue
    end
    r = load(file);
    entry = struct('name', r.array_name, 'n_el', r.n_el, 'n_pairs', size(r.pairs, 1), 'levels', []);
    for m = 1:numel(levels)
        rows = abs(r.variants(:, 1) - levels(m)) < 1e-12;
        pool = @(x) reshape(x(:, rows, :, :, :), [], n_snr, n_jnr, size(x, 5));
        max_sinr  = pool(r.loss_max_sinr);
        selective = pool(r.loss_selective);
        quiescent = pool(r.loss_quiescent);

        level = struct('scale', levels(m));
        level.median_max_sinr  = squeeze(median(max_sinr, 1));           % snr x jnr x L
        level.p90_max_sinr     = squeeze(percentile_dim1(max_sinr, 90));
        level.median_selective = squeeze(median(selective, 1));
        level.p90_selective    = squeeze(percentile_dim1(selective, 90));
        level.median_quiescent = squeeze(median(quiescent, 1));
        [level.best_loss_db, level.best_index] = min(level.median_max_sinr, [], 3);
        [level.best_sel_loss_db, level.best_sel_index] = min(level.median_selective, [], 3);
        level.best_loading = loads(level.best_index);
        level.best_threshold = design.thresholds(level.best_sel_index);
        level.window_1db = window_bounds(level.median_max_sinr, level.best_index, 1, loads);
        level.window_3db = window_bounds(level.median_max_sinr, level.best_index, 3, loads);
        level.closed = level.best_loss_db > 3;
        level.sel_window_1db = window_bounds(level.median_selective, level.best_sel_index, 1, ...
                                             design.thresholds);

        % ── one fixed value per nominal SNR: how many JNR cells within 3 dB ──
        % (a deployment knows its nominal SNR, not the jammer's power)
        [level.row_cover_loading, level.row_best_loading] = row_cover(level.median_max_sinr, loads);
        [level.row_cover_selective, level.row_best_threshold] = row_cover(level.median_selective, ...
                                                                          design.thresholds);

        % ── fixed-loading regret against the per-cell best ──
        regret = level.median_max_sinr - level.best_loss_db;               % snr x jnr x L
        level.fixed_regret_median = squeeze(median(reshape(regret, [], numel(loads)), 1));
        level.fixed_regret_worst  = squeeze(max(reshape(regret, [], numel(loads)), [], 1));

        % ── the rule L = c N SNR_port, interpolated on the grid in log L ──
        worst_rule = zeros(size(RULE_OFFSETS_DB));
        log_loads = 10 * log10(loads);
        for c = 1:numel(RULE_OFFSETS_DB)
            worst = 0;
            for si = 1:n_snr
                target_db = RULE_OFFSETS_DB(c) + 10 * log10(r.n_el) + design.snr_port_db(si);
                target_db = min(max(target_db, log_loads(1)), log_loads(end));
                for ji = 1:n_jnr
                    curve = squeeze(level.median_max_sinr(si, ji, :)).';
                    loss = interp1(log_loads, curve, target_db);
                    worst = max(worst, loss - level.best_loss_db(si, ji));
                end
            end
            worst_rule(c) = worst;
        end
        [level.rule_worst_regret_db, best_c] = min(worst_rule);
        level.rule_offset_db = RULE_OFFSETS_DB(best_c);
        level.rule_curve_db = worst_rule;

        entry.levels = [entry.levels, level];
    end
    summary.arrays{end + 1} = entry;
end
summary.rule_offsets_db = RULE_OFFSETS_DB;

save(fullfile(results_dir, 'loading_window.mat'), 'summary', '-v7');
fid = fopen(fullfile(results_dir, 'loading_window.json'), 'w');
fwrite(fid, jsonencode(summary), 'char');
fclose(fid);

print_summary(summary);
end

% ══════════════════════════════════════════════════════════════════

function bounds = window_bounds(curves, best_index, margin_db, loads)
% [lo hi] loadings, contiguous around the best, within margin of the best.
[n_snr, n_jnr, n_load] = size(curves);
bounds = zeros(n_snr, n_jnr, 2);
for si = 1:n_snr
    for ji = 1:n_jnr
        curve = squeeze(curves(si, ji, :));
        b = best_index(si, ji);
        ok = curve <= curve(b) + margin_db;
        lo = b; while lo > 1 && ok(lo - 1), lo = lo - 1; end
        hi = b; while hi < n_load && ok(hi + 1), hi = hi + 1; end
        bounds(si, ji, :) = [loads(lo), loads(hi)];
    end
end
end

function [cover, best_value] = row_cover(curves, values)
% Per SNR row: the single value (over all JNR) that keeps the most cells within
% 3 dB of the oracle, and that count.
counts = squeeze(sum(curves <= 3, 2));                 % snr x value
[cover, index] = max(counts, [], 2);
best_value = values(index);
cover = cover(:).';
best_value = best_value(:).';
end

function print_summary(summary)
design = summary.design;
fprintf('\n=== E1 loading window: best loading per cell (median over pairs x builds) ===\n');
fprintf('    "." = window closed (best median loss > 3 dB); value = best L\n');
for a = 1:numel(summary.arrays)
    entry = summary.arrays{a};
    for m = 1:numel(entry.levels)
        level = entry.levels(m);
        fprintf('\n%s (%d el), mismatch %gx\n  SNR\\JNR', entry.name, entry.n_el, level.scale);
        fprintf('%6d', design.jnr_port_db);
        fprintf('\n');
        for si = 1:numel(design.snr_port_db)
            fprintf('  %6d ', design.snr_port_db(si));
            for ji = 1:numel(design.jnr_port_db)
                if level.closed(si, ji)
                    fprintf('%6s', '.');
                else
                    fprintf('%6g', level.best_loading(si, ji));
                end
            end
            fprintf('\n');
        end
        fprintf('  fixed L regret, worst cell [dB]:');
        fprintf('  L%g %.1f', [design.loading_factors; level.fixed_regret_worst]);
        fprintf('\n  rule L = c N SNR_port: best 10log10 c = %+d dB, worst regret %.1f dB\n', ...
                level.rule_offset_db, level.rule_worst_regret_db);
        better = level.best_sel_loss_db < level.best_loss_db - 1;
        worse  = level.best_sel_loss_db > level.best_loss_db + 1;
        fprintf(['  selective null (best tau per cell) vs best L: better by >1 dB in %d cells, ' ...
                 'worse in %d, of %d; closed cells: max SINR %d, selective %d\n'], ...
                nnz(better), nnz(worse), numel(better), nnz(level.closed), nnz(level.best_sel_loss_db > 3));
        open = ~level.closed & level.best_sel_loss_db <= 3;
        w_load = log10(level.window_1db(:, :, 2) ./ level.window_1db(:, :, 1));
        w_sel  = log10(level.sel_window_1db(:, :, 2) ./ level.sel_window_1db(:, :, 1));
        fprintf(['  open cells (both <= 3 dB): median best loss L %.2f / tau %.2f dB; ' ...
                 'median 1 dB window L %.1f / tau %.1f decades\n'], ...
                median(level.best_loss_db(open)), median(level.best_sel_loss_db(open)), ...
                median(w_load(open)), median(w_sel(open)));
        fprintf('  one value per SNR row, JNR cells within 3 dB (of 12):  L');
        fprintf(' %d', level.row_cover_loading);
        fprintf('  |  tau');
        fprintf(' %d', level.row_cover_selective);
        fprintf('\n');
    end
end
end

function p = percentile_dim1(x, percent)
% Percentile along dimension 1, linear interpolation between order statistics
% (base MATLAB: prctile is in the Statistics Toolbox).
x = sort(x, 1);
n = size(x, 1);
position = 1 + (n - 1) * percent / 100;
lo = floor(position);
hi = min(lo + 1, n);
fraction = position - lo;
p = x(lo, :, :, :) * (1 - fraction) + x(hi, :, :, :) * fraction;
end
