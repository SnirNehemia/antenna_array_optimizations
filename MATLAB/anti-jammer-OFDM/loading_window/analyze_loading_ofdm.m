function summary = analyze_loading_ofdm()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_LOADING_OFDM
% Pool E2's shards: the loading window and the selective null on packets,
% and how well E1's analytic map predicts them.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_LOADING_OFDM()
%
%   A CELL is (array, hardware, port SNR, port JNR); hardware is clean or the
%   C2 combined point. Its population is 12 pairs x 3 (noise seeds on clean
%   hardware, builds on the combined point) = 36 cases. LOSS is the oracle's
%   closed-form MER minus the approach's, on the truth array. Per cell and per
%   setting the MEDIAN loss is taken (p90 alongside).
%
%   Per cell, as E1: best L / tau, best loss, 1 dB window, closed (> 3 dB).
%   Plus:
%     agreement     : median over cases of |packet loss - E1 analytic loss of
%                     the same case|, per L and per tau (paired, same pair,
%                     hardware and powers; E1's map is trustworthy where small).
%     best_agrees   : E1's best L for the cell's own cases (median analytic)
%                     is within one grid step of the packet best.
%     rate_16       : share of cases at >= 16 dB MER (24 Mb/s) for the best L,
%                     the best tau and the oracle.
%     toggle        : per tau, the share of cases in which the number of
%                     nulled directions changed between scored packets.
%   Per (array, hardware):
%     fixed-setting regret, the rule L = c N SNR_port fitted on E2, and E1's
%     fitted c (loading_window.json, 1x or clean) scored on E2.
%
%   Output:
%       summary : struct, also saved to results/loading_ofdm.{mat,json}.

this_folder = fileparts(mfilename('fullpath'));
addpath(fileparts(this_folder));                  % sweep_statistics_design
results_dir = fullfile(this_folder, 'results');
shard_dir   = fullfile(results_dir, 'ofdm');
design = loading_ofdm_design();
RULE_OFFSETS_DB = -30:1:10;
WITHIN_DB = 3;
loads = design.loading_factors;
taus  = design.thresholds;
n_snr = numel(design.snr_port_db);
n_jnr = numel(design.jnr_port_db);
n_load = numel(loads);
n_tau  = numel(taus);
log_loads = 10 * log10(loads);

e1 = [];
e1_file = fullfile(results_dir, 'loading_window.mat');
if exist(e1_file, 'file')
    e1 = load(e1_file);
    e1 = e1.summary;
end

summary = struct('design', design, 'arrays', {{}}, 'rule_offsets_db', RULE_OFFSETS_DB);
for a = 1:size(design.arrays, 1)
    name = design.arrays{a, 1};
    packet = [];  analytic_l = [];  analytic_t = [];  meta = [];  toggle = [];  nulled = [];
    found = 0;
    for si = 1:n_snr
        file = fullfile(shard_dir, sprintf('%s_snr%d.mat', name, design.snr_port_db(si)));
        if ~exist(file, 'file')
            fprintf('MISSING %s\n', file);
            continue
        end
        r = load(file);
        if r.row ~= size(r.meta, 1)
            fprintf('PARTIAL %s (%d of %d cases) -- skipped\n', file, r.row, size(r.meta, 1));
            continue
        end
        found = found + 1;
        loss = r.meta(:, end) - r.mer;                  % oracle - approach, dB
        packet     = [packet; loss(:, [r.loading_columns, r.selective_columns, 1, 2])]; %#ok<AGROW>
        analytic_l = [analytic_l; r.analytic_loading]; %#ok<AGROW>
        analytic_t = [analytic_t; r.analytic_selective]; %#ok<AGROW>
        meta       = [meta; r.meta]; %#ok<AGROW>
        toggle     = [toggle; r.nulled_toggle]; %#ok<AGROW>
        nulled     = [nulled; r.nulled_mean]; %#ok<AGROW>
        n_el = r.n_el;
        oracle_col = numel(r.meta_columns);
    end
    if found == 0
        continue
    end
    entry = struct('name', name, 'n_el', n_el, 'n_cases', size(meta, 1), 'hardware', []);
    snr_col = 9; jnr_col = 10; scale_col = 6;
    for h = [0, 1]
        hw = struct('scale', h);
        median_l = nan(n_snr, n_jnr, n_load);  median_t = nan(n_snr, n_jnr, n_tau);
        p90_l = median_l;  p90_t = median_t;
        analytic_median_l = median_l;  analytic_median_t = median_t;
        agree_l = median_l;  agree_t = median_t;
        median_quiescent = nan(n_snr, n_jnr);  median_dn = median_quiescent;
        toggle_share = nan(n_snr, n_jnr, n_tau);
        nulled_median = toggle_share;
        rate_best_l = nan(n_snr, n_jnr);  rate_best_t = rate_best_l;  rate_oracle = rate_best_l;
        for si = 1:n_snr
            for ji = 1:n_jnr
                in = meta(:, scale_col) == h & meta(:, snr_col) == design.snr_port_db(si) & ...
                     meta(:, jnr_col) == design.jnr_port_db(ji);
                if ~any(in), continue, end
                pl = packet(in, 1:n_load);
                pt = packet(in, n_load + (1:n_tau));
                median_l(si, ji, :) = median(pl, 1);
                median_t(si, ji, :) = median(pt, 1);
                p90_l(si, ji, :) = percentile_dim1(pl, 90);
                p90_t(si, ji, :) = percentile_dim1(pt, 90);
                analytic_median_l(si, ji, :) = median(analytic_l(in, :), 1);
                analytic_median_t(si, ji, :) = median(analytic_t(in, :), 1);
                agree_l(si, ji, :) = median(abs(pl - analytic_l(in, :)), 1);
                agree_t(si, ji, :) = median(abs(pt - analytic_t(in, :)), 1);
                median_quiescent(si, ji) = median(packet(in, end - 1));
                median_dn(si, ji)        = median(packet(in, end));
                toggle_share(si, ji, :)  = mean(toggle(in, :) > 0, 1);
                nulled_median(si, ji, :) = median(nulled(in, :), 1);
                [~, bl] = min(median(pl, 1));
                [~, bt] = min(median(pt, 1));
                mer_cases = meta(in, oracle_col) - [pl(:, bl), pt(:, bt)];
                rate_best_l(si, ji) = mean(mer_cases(:, 1) >= 16);
                rate_best_t(si, ji) = mean(mer_cases(:, 2) >= 16);
                rate_oracle(si, ji) = mean(meta(in, oracle_col) >= 16);
            end
        end
        hw.median_loading = median_l;   hw.p90_loading = p90_l;
        hw.median_selective = median_t; hw.p90_selective = p90_t;
        hw.analytic_median_loading = analytic_median_l;
        hw.analytic_median_selective = analytic_median_t;
        hw.agreement_loading = agree_l; hw.agreement_selective = agree_t;
        hw.median_quiescent = median_quiescent; hw.median_detect_and_null = median_dn;
        hw.toggle_share = toggle_share; hw.nulled_median = nulled_median;
        hw.rate16_best_loading = rate_best_l; hw.rate16_best_selective = rate_best_t;
        hw.rate16_oracle = rate_oracle;

        [hw.best_loss_db, best_l] = min(median_l, [], 3);
        [hw.best_sel_loss_db, best_t] = min(median_t, [], 3);
        has = ~isnan(hw.best_loss_db);                   % cells with data
        hw.has_data = has;
        hw.best_loading = loads(best_l);
        hw.best_threshold = taus(best_t);
        hw.best_loading(~has) = NaN;
        hw.best_threshold(~has) = NaN;
        hw.closed = hw.best_loss_db > WITHIN_DB;
        hw.sel_closed = hw.best_sel_loss_db > WITHIN_DB;
        hw.window_1db = window_bounds(median_l, best_l, 1, loads);
        hw.sel_window_1db = window_bounds(median_t, best_t, 1, taus);
        [~, analytic_best] = min(analytic_median_l, [], 3);
        hw.analytic_best_loading = loads(analytic_best);
        hw.analytic_best_loading(~has) = NaN;
        hw.best_agrees = abs(analytic_best - best_l) <= 1 & has;
        [hw.row_cover_loading, hw.row_best_loading] = row_cover(median_l, loads, WITHIN_DB);
        [hw.row_cover_selective, hw.row_best_threshold] = row_cover(median_t, taus, WITHIN_DB);

        regret = median_l - hw.best_loss_db;
        hw.fixed_regret_worst = squeeze(max(reshape(regret, [], n_load), [], 1));
        regret_t = median_t - hw.best_sel_loss_db;
        hw.fixed_sel_regret_worst = squeeze(max(reshape(regret_t, [], n_tau), [], 1));

        worst_rule = zeros(size(RULE_OFFSETS_DB));
        for c = 1:numel(RULE_OFFSETS_DB)
            worst_rule(c) = rule_regret(RULE_OFFSETS_DB(c), n_el, design.snr_port_db, ...
                                        median_l, hw.best_loss_db, log_loads);
        end
        [hw.rule_worst_regret_db, best_c] = min(worst_rule);
        hw.rule_offset_db = RULE_OFFSETS_DB(best_c);
        hw.rule_curve_db = worst_rule;

        hw.e1_rule_offset_db = NaN;
        hw.e1_rule_regret_db = NaN;
        if ~isempty(e1)
            for k = 1:numel(e1.arrays)
                if strcmp(e1.arrays{k}.name, name)
                    level = e1.arrays{k}.levels([e1.arrays{k}.levels.scale] == h);
                    hw.e1_rule_offset_db = level.rule_offset_db;
                    hw.e1_rule_regret_db = rule_regret(level.rule_offset_db, n_el, ...
                        design.snr_port_db, median_l, hw.best_loss_db, log_loads);
                end
            end
        end
        entry.hardware = [entry.hardware, hw];
    end
    summary.arrays{end + 1} = entry;
end

save(fullfile(results_dir, 'loading_ofdm.mat'), 'summary', '-v7');
fid = fopen(fullfile(results_dir, 'loading_ofdm.json'), 'w');
fwrite(fid, jsonencode(summary), 'char');
fclose(fid);
print_summary(summary);
end

% ══════════════════════════════════════════════════════════════════

function worst = rule_regret(offset_db, n_el, snr_port_db, curves, best_loss_db, log_loads)
% Worst regret over cells of L = c N SNR_port (interpolated in log L, clamped).
worst = 0;
for si = 1:numel(snr_port_db)
    target_db = offset_db + 10 * log10(n_el) + snr_port_db(si);
    target_db = min(max(target_db, log_loads(1)), log_loads(end));
    for ji = 1:size(curves, 2)
        curve = squeeze(curves(si, ji, :)).';
        if any(isnan(curve)), continue, end
        worst = max(worst, interp1(log_loads, curve, target_db) - best_loss_db(si, ji));
    end
end
end

function bounds = window_bounds(curves, best_index, margin_db, values)
% [lo hi] values, contiguous around the best, within margin of the best.
[n_snr, n_jnr, n_val] = size(curves);
bounds = nan(n_snr, n_jnr, 2);
for si = 1:n_snr
    for ji = 1:n_jnr
        curve = squeeze(curves(si, ji, :));
        if any(isnan(curve)), continue, end
        b = best_index(si, ji);
        ok = curve <= curve(b) + margin_db;
        lo = b; while lo > 1 && ok(lo - 1), lo = lo - 1; end
        hi = b; while hi < n_val && ok(hi + 1), hi = hi + 1; end
        bounds(si, ji, :) = [values(lo), values(hi)];
    end
end
end

function [cover, best_value] = row_cover(curves, values, within_db)
% Per SNR row: the one value keeping the most JNR cells within within_db of the oracle.
counts = squeeze(sum(curves <= within_db, 2));        % snr x value
[cover, index] = max(counts, [], 2);
best_value = values(index);
cover = cover(:).';
best_value = best_value(:).';
end

function p = percentile_dim1(x, percent)
% Percentile along dimension 1 (base MATLAB: prctile is in the Statistics Toolbox).
x = sort(x, 1);
n = size(x, 1);
position = 1 + (n - 1) * percent / 100;
lo = floor(position);
hi = min(lo + 1, n);
fraction = position - lo;
p = x(lo, :) * (1 - fraction) + x(hi, :) * fraction;
end

function print_summary(summary)
design = summary.design;
fprintf('\n=== E2 loading window on Wi-Fi packets (median over 12 pairs x 3) ===\n');
for a = 1:numel(summary.arrays)
    entry = summary.arrays{a};
    for h = 1:numel(entry.hardware)
        hw = entry.hardware(h);
        labels = {'clean', 'combined point (1 deg / 0.5 dB / -30 dB)'};
        fprintf('\n%s (%d el), hardware: %s\n', entry.name, entry.n_el, labels{hw.scale + 1});
        print_grid('best L (packets; "." closed)', hw.best_loading, hw.closed, design);
        print_grid('best L (E1 analytic, same cases)', hw.analytic_best_loading, ...
                   false(size(hw.closed)), design);
        print_grid('best tau (packets; "." closed)', hw.best_threshold, hw.sel_closed, design);
        fprintf('  best loss, L / tau [dB]:\n');
        for si = 1:numel(design.snr_port_db)
            if ~any(hw.has_data(si, :)), continue, end
            fprintf('  %6d ', design.snr_port_db(si));
            fprintf('  %5.1f/%-5.1f', [hw.best_loss_db(si, :); hw.best_sel_loss_db(si, :)]);
            fprintf('\n');
        end
        agree_l = hw.agreement_loading(~isnan(hw.agreement_loading));
        agree_t = hw.agreement_selective(~isnan(hw.agreement_selective));
        fprintf(['  E1 vs E2, paired |packet - analytic|: median %.2f / p90 %.2f dB (L), ' ...
                 '%.2f / %.2f dB (tau); best L within one step in %d of %d cells\n'], ...
                median(agree_l), percentile_dim1(agree_l, 90), median(agree_t), ...
                percentile_dim1(agree_t, 90), nnz(hw.best_agrees), nnz(hw.has_data));
        fprintf('  fixed L worst regret [dB]:  ');
        fprintf(' L%g %.1f', [design.loading_factors; hw.fixed_regret_worst]);
        fprintf('\n  fixed tau worst regret [dB]:');
        fprintf(' t%g %.1f', [design.thresholds; hw.fixed_sel_regret_worst]);
        fprintf(['\n  rule L = c N SNR_port fitted on E2: %+d dB, worst regret %.1f dB; ' ...
                 'E1''s c (%+d dB) on E2: worst regret %.1f dB\n'], hw.rule_offset_db, ...
                hw.rule_worst_regret_db, hw.e1_rule_offset_db, hw.e1_rule_regret_db);
        fprintf('  one value per SNR row, JNR cells within 3 dB (of %d): L', numel(design.jnr_port_db));
        fprintf(' %d', hw.row_cover_loading);
        fprintf(' (L'); fprintf(' %g', hw.row_best_loading);
        fprintf(')  | tau'); fprintf(' %d', hw.row_cover_selective);
        fprintf(' (t'); fprintf(' %g', hw.row_best_threshold);
        fprintf(')\n');
        better = hw.best_sel_loss_db < hw.best_loss_db - 1;
        worse  = hw.best_sel_loss_db > hw.best_loss_db + 1;
        fprintf('  selective vs loading, best each: better >1 dB in %d cells, worse in %d; closed %d / %d\n', ...
                nnz(better), nnz(worse), nnz(hw.closed), nnz(hw.sel_closed));
        fprintf('  toggling: share of cases with any change in n_nulled, max over cells per tau:');
        fprintf(' %.2f', squeeze(max(max(hw.toggle_share, [], 1), [], 2)));
        fprintf('\n  rate >= 16 dB, mean over cells: best L %.2f, best tau %.2f, oracle %.2f\n', ...
                mean(hw.rate16_best_loading(:), 'omitnan'), mean(hw.rate16_best_selective(:), 'omitnan'), ...
                mean(hw.rate16_oracle(:), 'omitnan'));
    end
end
end

function print_grid(title, values, closed, design)
fprintf('  %s\n  SNR\\JNR', title);
fprintf('%6d', design.jnr_port_db);
fprintf('\n');
for si = 1:numel(design.snr_port_db)
    fprintf('  %6d ', design.snr_port_db(si));
    for ji = 1:numel(design.jnr_port_db)
        if isnan(values(si, ji))
            fprintf('%6s', '-');
        elseif closed(si, ji)
            fprintf('%6s', '.');
        else
            fprintf('%6g', values(si, ji));
        end
    end
    fprintf('\n');
end
end
