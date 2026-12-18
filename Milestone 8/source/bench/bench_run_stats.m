function stats = bench_run_stats(run, cfg)
% ══════════════════════════════════════════════════════════════════
% BENCH_RUN_STATS
% One run's numbers over its scored packets, as every study reported them.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   stats = BENCH_RUN_STATS(run, cfg)
%
%   PER RUN, over the scored packets (after the settle), per column
%   (each method, the oracle, the plain beam), as the studies reported them:
%     MER   = -10 log10( mean over packets of 10^(-MER_k/10) )   (error powers averaged)
%     SINR  = the capacity-equivalent over packets: 2^mean(log2(1 + SINR_k)) - 1, in dB
%     rate  = the mean of the per-packet rates; and the rate at the median packet MER
%     gap to the oracle   = MER_oracle - MER   (and the same in SINR)
%     gap to no jammer    = MER_nojam  - MER   (and the same in SINR)
%   TIME TO NULL, per method: from the jammer's switch-on to the end of the
%   first packet from which the gap to the oracle stays at or below 1 dB for
%   5 packets in a row (1 dB: the line at which the studies failed a cell). A pulse that
%   first hits a packet later than the switch-on is timed from the start of
%   that packet's step (its gap), so the wait for the first pulse is not
%   counted. Counted over every packet, the settle included; NaN with the
%   reason when it never happens in the run.
%
%   Inputs:
%       run : struct from bench_run (or bench_preview, one packet: no time to null).
%       cfg : struct from validate_config.
%
%   Outputs:
%       stats : struct with fields (1 x columns each) mer_db, sinr_db,
%               rate_mean, rate_median_mer, gap_oracle_mer, gap_nojam_mer,
%               gap_oracle_sinr, gap_nojam_sinr; time_to_null_us and
%               time_to_null_packets (1 x m methods), null_reason (1 x m cell).

NULL_GAP_DB = 1;
NULL_HOLD_PACKETS = 5;

n = size(run.mer_db, 1);
if n == 1
    scored = 1;
else
    scored = cfg.run.settle_packets + 1:n;
end
mer = run.mer_db(scored, :);
sinr = 10 .^ (run.sinr_db(scored, :) / 10);
o = strcmp(run.methods, 'oracle');
stats.mer_db = -10 * log10(mean(10 .^ (-mer / 10), 1));
stats.sinr_db = 10 * log10(2 .^ mean(log2(1 + sinr), 1) - 1);
stats.rate_mean = mean(run.rate_mbps(scored, :), 1);
stats.rate_median_mer = rate_table(median(mer, 1), cfg.link.rate_table);
stats.gap_oracle_mer = stats.mer_db(o) - stats.mer_db;
stats.gap_nojam_mer = run.nojam_mer_db - stats.mer_db;
stats.gap_oracle_sinr = stats.sinr_db(o) - stats.sinr_db;
stats.gap_nojam_sinr = run.nojam_sinr_db - stats.sinr_db;
if ~all(isfinite([stats.mer_db, stats.sinr_db]))
    error('bench_run_stats:NonFinite', 'A run statistic is not finite.');
end

% ────────────────────────── TIME TO NULL ──────────────────────────

m = numel(run.methods) - 2;
stats.time_to_null_us = nan(1, m);
stats.time_to_null_packets = nan(1, m);
stats.null_reason = repmat({''}, 1, m);
if n == 1
    stats.null_reason(:) = {'a preview has no time'};
    return
end
first_jammed = find(run.jammed_share > 0, 1);
if isempty(first_jammed)
    stats.null_reason(:) = {'the jammer never transmits during a packet of the run'};
    return
end
step = cfg.link.step_samples;
for c = 1:m
    within = run.mer_db(:, o) - run.mer_db(:, c) <= NULL_GAP_DB;
    k = first_jammed;
    while k + NULL_HOLD_PACKETS - 1 <= n && ~all(within(k:k + NULL_HOLD_PACKETS - 1))
        k = k + 1;
    end
    if k + NULL_HOLD_PACKETS - 1 > n
        stats.null_reason{c} = sprintf('never within %g dB of the oracle for %d packets in a row', ...
                                       NULL_GAP_DB, NULL_HOLD_PACKETS);
    else
        end_of_packet = k * step;                                   % samples, from the run's start
        stats.time_to_null_us(c) = (end_of_packet - max(cfg.jammer.window_samples(1), ...
                                   (first_jammed - 1) * step)) / cfg.link.samples_per_us;
        stats.time_to_null_packets(c) = k - first_jammed + 1;
    end
end
end
