function summary = bench_summary(stats, methods)
% ══════════════════════════════════════════════════════════════════
% BENCH_SUMMARY
% Many runs' numbers in one line per method: medians over the runs, as in
% every report so far.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   summary = BENCH_SUMMARY(stats, methods)
%
%   Over the runs (pairs x seeds, each seed with its hardware build):
%     median : MER, SINR, the gaps to the oracle and to no jammer, the rate
%              at the median MER, the time to null;
%     p90    : the gap to the oracle (the worst runs);
%     mean   : the mean per-packet rate (every run has the same packets).
%   The time to null's median counts a run that never nulls as infinitely
%   late: if half the runs or more never null, it is NaN, with the count.
%
%   Inputs:
%       stats   : struct array from bench_run_stats, one per run.
%       methods : 1 x (m + 2) cell of column names.
%
%   Outputs:
%       summary : struct with fields methods, n_runs, and (1 x columns)
%                 mer_db, sinr_db, gap_oracle_mer, gap_oracle_mer_p90,
%                 gap_nojam_mer, gap_oracle_sinr, gap_nojam_sinr, rate_mean,
%                 rate_median_mer; (1 x m) time_to_null_us, n_never_null.

collect = @(f) reshape([stats.(f)], numel(stats(1).(f)), numel(stats)).';   % runs x columns
summary.methods = methods;
summary.n_runs = numel(stats);
for f = {'mer_db', 'sinr_db', 'gap_oracle_mer', 'gap_nojam_mer', 'gap_oracle_sinr', 'gap_nojam_sinr', ...
         'rate_median_mer'}
    summary.(f{1}) = median(collect(f{1}), 1);
end
summary.gap_oracle_mer_p90 = p90(collect('gap_oracle_mer'));
summary.rate_mean = mean(collect('rate_mean'), 1);
times = collect('time_to_null_us');
times(isnan(times)) = Inf;
summary.time_to_null_us = median(times, 1);
summary.time_to_null_us(isinf(summary.time_to_null_us)) = NaN;
summary.n_never_null = sum(isinf(times), 1);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function v = p90(x)
% 90th percentile per column, as the pre-work (base MATLAB: no prctile).
x = sort(x, 1);
v = x(max(1, round(0.9 * size(x, 1))), :);
end
