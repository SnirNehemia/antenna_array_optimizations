function onset = analyze_loading_onset()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_LOADING_ONSET
% E3's onset cost of the chosen loadings and thresholds (loading_onset_shard).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   onset = ANALYZE_LOADING_ONSET()
%
%   GROUP = (array, cell, hardware clean | combined); 8 pairs x 3 = 24 cases.
%   Per method and latency (same / next), with gap = oracle MER - method MER
%   on each packet and t0 = the first jammed packet:
%     onset_cost_db : the gap over packets t0 .. t0+9 in ERROR POWER (the
%                     MER of the mean error power, oracle minus method), the
%                     price of the first 10 packets (0.9 ms) in one number.
%     recover_3db   : packets after t0 until the gap is <= 3 dB for the rest
%                     of the on segment (NaN = never, counted as Inf).
%     settle_1db    : the same, to within 1 dB of the method's own final level
%                     (median MER of the last 20 on packets).
%     final_gap_db  : the gap at that final level.
%     relax_0p5db   : after switch-off, packets until the gap to the
%                     jammer-free oracle is <= 0.5 dB for good.
%   For the two selective nulls also:
%     false_null    : share of silent pre-onset packets (after the cold-start
%                     window) with any direction nulled -- the low-biased noise
%                     floor of C3, read on the selective null.
%     null_hold     : packets after switch-off until nothing is nulled for good.
%   Recover / settle / relax are C3's definitions (analyze_reaction_time), so
%   the delivered L30 column repeats C3's numbers on clean hardware.
%   Medians and 90th percentiles over cases; 'never' shares alongside.
%
%   Output:
%       onset : struct array, also saved to results/loading_onset.{mat,json}.

this_folder = fileparts(mfilename('fullpath'));
results_dir = fullfile(this_folder, 'results');
in_dir = fullfile(results_dir, 'onset');
ONSET_PACKETS = 10;
FINAL_WINDOW  = 20;
COLD_WINDOW   = 30;          % packet 1's phantom is held this long (C3)
arrays = {'irregular_array_4', 'patchs_with_monopoles'};
cells  = {'s20_j20', 's20_j40'};
latencies = {'same', 'next'};

onset = struct([]);
for a = 1:numel(arrays)
    for c = 1:numel(cells)
        file = fullfile(in_dir, sprintf('%s_%s.mat', arrays{a}, cells{c}));
        if ~exist(file, 'file')
            fprintf('MISSING %s\n', file);
            continue
        end
        r = load(file);
        if r.done_pairs ~= size(r.pairs, 1)
            fprintf('PARTIAL %s (%d of %d pairs) -- skipped\n', file, r.done_pairs, size(r.pairs, 1));
            continue
        end
        methods = r.METHODS(1:end - 1);
        n_m = numel(methods);
        for hw = [0, 1]
            cases = r.runs(([r.runs.build] > 0) == hw);
            n_c = numel(cases);
            g = struct('array', arrays{a}, 'cell', cells{c}, 'hardware', hw, 'n_cases', n_c, ...
                       'methods', {methods}, 'settings', r.settings);
            for L = 1:2
                cost = nan(n_c, n_m); recover = cost; settle = cost; final = cost; relax = cost;
                for i = 1:n_c
                    mer = double(cases(i).(['mer_' latencies{L}]));
                    gap = mer(:, end) - mer(:, 1:n_m);
                    on = find(cases(i).jammer_on);
                    t0 = on(1); t_end = on(end);
                    first = t0:t0 + ONSET_PACKETS - 1;
                    off_after = t_end + 1:numel(cases(i).jammer_on);
                    for j = 1:n_m
                        cost(i, j) = power_mer(mer(first, end)) - power_mer(mer(first, j));
                        recover(i, j) = first_from(gap(on, j) <= 3);
                        level = median(mer(t_end - FINAL_WINDOW + 1:t_end, j));
                        final(i, j) = median(mer(t_end - FINAL_WINDOW + 1:t_end, end)) - level;
                        settle(i, j) = first_from(abs(mer(on, j) - level) <= 1);
                        relax(i, j) = first_from(gap(off_after, j) <= 0.5);
                    end
                end
                g.(latencies{L}) = struct('onset_cost_db', summarize(cost), ...
                    'recover_3db', summarize(recover), 'settle_1db', summarize(settle), ...
                    'final_gap_db', summarize(final), 'relax_0p5db', summarize(relax));
            end
            false_null = nan(n_c, 2); null_hold = nan(n_c, 2);
            for i = 1:n_c
                on = find(cases(i).jammer_on);
                pre = COLD_WINDOW + 1:on(1) - 1;
                off_after = on(end) + 1:numel(cases(i).jammer_on);
                nulled = double(cases(i).n_nulled);
                false_null(i, :) = mean(nulled(pre, :) > 0, 1);
                for k = 1:2
                    null_hold(i, k) = first_from(nulled(off_after, k) == 0);
                end
            end
            g.false_null = summarize(false_null);
            g.null_hold = summarize(null_hold);
            g.hold_predicted = median([cases.hold_predicted]);
            if isempty(onset), onset = g; else, onset(end + 1) = g; end %#ok<AGROW>
        end
    end
end
save(fullfile(results_dir, 'loading_onset.mat'), 'onset', '-v7');
fid = fopen(fullfile(results_dir, 'loading_onset.json'), 'w');
fwrite(fid, jsonencode(onset), 'char');
fclose(fid);
print_onset(onset);
end

% ══════════════════════════════════════════════════════════════════

function k = first_from(ok)
% Packets (0-based) until ok holds for good; NaN if it never does (as C3).
ok = ok(:);
last_bad = find(~ok, 1, 'last');
if isempty(last_bad)
    k = 0;
elseif last_bad == numel(ok)
    k = NaN;
else
    k = last_bad;
end
end

function mer_db = power_mer(mer_db_per_packet)
% The MER of the mean error power over packets. Units: dB.
mer_db = -10 * log10(mean(10 .^ (-mer_db_per_packet / 10)));
end

function s = summarize(values)
% Median and 90th percentile over cases (rows); NaN = never, counted as Inf.
never = mean(isnan(values), 1);
values(isnan(values)) = Inf;
s = struct('median', median(values, 1), 'p90', percentile_dim1(values, 90), 'never', never);
end

function p = percentile_dim1(x, percent)
x = sort(x, 1);
n = size(x, 1);
position = 1 + (n - 1) * percent / 100;
lo = floor(position);
hi = min(lo + 1, n);
fraction = position - lo;
p = x(lo, :) * (1 - fraction) + x(hi, :) * fraction;
if any(isinf(x(hi, :)))                        % Inf * 0 would give NaN
    p(isinf(x(hi, :))) = Inf;
end
end

function print_onset(onset)
labels = {'clean', 'combined'};
for k = 1:numel(onset)
    g = onset(k);
    s = g.settings;
    fprintf(['\n%s %s, %s hardware (%d cases): L_rule %.0f, L_top %.0f, tau_const %g, ' ...
             'tau_rule %.0f\n'], g.array, g.cell, labels{g.hardware + 1}, g.n_cases, s.L_rule, ...
            s.L_top, s.tau_const, s.tau_rule);
    fprintf('  %-34s', '');
    fprintf('%16s', g.methods{:});
    fprintf('\n');
    for L = {'same', 'next'}
        x = g.(L{1});
        row(sprintf('%s onset cost, 10 pk [dB] med/p90', L{1}), x.onset_cost_db, '%7.1f/%-7.1f');
        row(sprintf('%s recover 3 dB [pk] med/p90', L{1}), x.recover_3db, '%7.0f/%-7.0f');
        row(sprintf('%s settle 1 dB [pk] med/p90', L{1}), x.settle_1db, '%7.0f/%-7.0f');
        row(sprintf('%s final gap [dB] med/p90', L{1}), x.final_gap_db, '%7.1f/%-7.1f');
        row(sprintf('%s relax 0.5 dB [pk] med/p90', L{1}), x.relax_0p5db, '%7.0f/%-7.0f');
    end
    fprintf('  selective (tau_const, tau_rule): false-null share pre-onset median %.2f / %.2f, max p90 %.2f / %.2f;\n', ...
            g.false_null.median, g.false_null.p90);
    fprintf('    null hold after switch-off [pk] median %g / %g, p90 %g / %g (d&n decay prediction %g)\n', ...
            g.null_hold.median, g.null_hold.p90, g.hold_predicted);
end
end

function row(title, s, format)
fprintf('  %-34s', title);
for j = 1:numel(s.median)
    fprintf(['%16s'], sprintf(format, s.median(j), s.p90(j)));
end
fprintf('\n');
end
