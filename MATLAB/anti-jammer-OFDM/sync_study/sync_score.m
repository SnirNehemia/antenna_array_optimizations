function [mer_db, oracle_db] = sync_score(stream, k, weights)
% ══════════════════════════════════════════════════════════════════
% SYNC_SCORE
% [SYNC] Packet k's MER with each weight vector, and the oracle's, by the
% shipped scorer.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   [mer_db, oracle_db] = SYNC_SCORE(stream, k, weights)
%
%   As bench_run: the oracle is the jammer-on optimum on a packet the jammer
%   touches, the jammer-off optimum on one it misses.
%
%   Inputs:
%       stream  : struct from sync_stream.
%       k       : packet index.
%       weights : (n_el x M).
%
%   Outputs:
%       mer_db    : (1 x M). Units: dB.
%       oracle_db : scalar. Units: dB.

mask = stream.masks(k, :);
if any(mask)
    oracle = stream.oracle_on;
else
    oracle = stream.oracle_off;
end
scores = score_packet([weights, oracle], stream.scorer, mask);
mer_db = scores.mer_db(1:end - 1);
oracle_db = scores.mer_db(end);
end
