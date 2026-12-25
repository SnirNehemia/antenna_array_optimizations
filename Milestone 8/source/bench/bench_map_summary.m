function summary = bench_map_summary(values, weights, include, kind, top_rate)
% ══════════════════════════════════════════════════════════════════
% BENCH_MAP_SUMMARY
% One number per question for a jammer map: how much of the sky is safe,
% and how bad is the rest. Weighted by solid angle.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   summary = BENCH_MAP_SUMMARY(values, weights, include, kind[, top_rate])
%
%   Every direction counts by its patch of sky (bench_jammer_map's
%   weights), so the poles' many grid points do not outweigh the horizon.
%   A direction left out (include false) or not computed (NaN: a cancelled
%   map) counts for nothing.
%
%   kind 'loss' (a loss in dB, lower is better):
%       share_1db, share_3db : the share of the area with a loss of at most
%                              1 dB, 3 dB (1 dB: the line at which the
%                              studies failed a cell);
%       median, p90          : the loss half the area stays under, and 90 %.
%   kind 'level' (MER or output SINR in dB, higher is better):
%       median, p10          : the level half the area reaches, and 90 %.
%   kind 'rate' (Mb/s, higher is better):
%       mean                 : the area-weighted mean rate;
%       share_top            : the share of the area at the link's top rate;
%       median, p10          : the rate half the area reaches, and 90 %.
%
%   Inputs:
%       values  : (T x F) the map of one column.
%       weights : (T x F) solid angles. Units: sr.
%       include : (T x F) logical, the directions counted.
%       kind    : 'loss' | 'level' | 'rate'.
%       top_rate : the link's top rate, for kind 'rate'. Units: Mb/s.
%
%   Outputs:
%       summary : struct, the fields above plus area_sr (the area counted)
%                 and share_counted (of the whole map's area).

ok = include & ~isnan(values);
v = values(ok);
w = weights(ok);
total = sum(weights(:));
summary = struct('area_sr', sum(w), 'share_counted', sum(w) / total);
if isempty(v) || sum(w) <= 0
    if strcmp(kind, 'loss')
        [summary.share_1db, summary.share_3db, summary.median, summary.p90] = deal(NaN);
    elseif strcmp(kind, 'level')
        [summary.median, summary.p10] = deal(NaN);
    else
        [summary.mean, summary.share_top, summary.median, summary.p10] = deal(NaN);
    end
    return
end
w = w / sum(w);
switch kind
    case 'loss'
        summary.share_1db = sum(w(v <= 1));
        summary.share_3db = sum(w(v <= 3));
        summary.median = weighted_quantile(v, w, 0.5);
        summary.p90 = weighted_quantile(v, w, 0.9);
    case 'level'
        summary.median = weighted_quantile(v, w, 0.5);
        summary.p10 = weighted_quantile(v, w, 0.1);
    case 'rate'
        summary.mean = sum(w .* v);
        summary.share_top = sum(w(v >= top_rate - 1e-9));
        summary.median = weighted_quantile(v, w, 0.5);
        summary.p10 = weighted_quantile(v, w, 0.1);
    otherwise
        error('bench_map_summary:Kind', 'kind must be ''loss'', ''level'' or ''rate''.');
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function value = weighted_quantile(v, w, q)
% The smallest value whose cumulative weight reaches q.
[v, order] = sort(v(:));
c = cumsum(w(order));
value = v(find(c >= q - 1e-12, 1));
end
