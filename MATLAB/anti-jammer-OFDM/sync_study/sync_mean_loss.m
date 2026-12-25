function loss_db = sync_mean_loss(mer_db, oracle_db)
% ══════════════════════════════════════════════════════════════════
% SYNC_MEAN_LOSS
% [SYNC] A run's loss to the oracle over its packets, as bench_run_stats:
% the error powers averaged first, then the difference.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   loss_db = SYNC_MEAN_LOSS(mer_db, oracle_db)
%
%   Inputs:
%       mer_db    : (packets x M). Units: dB.
%       oracle_db : (packets x 1). Units: dB.
%
%   Outputs:
%       loss_db : (1 x M). Units: dB.

loss_db = 10 * log10(mean(10 .^ (-mer_db / 10), 1)) - 10 * log10(mean(10 .^ (-oracle_db / 10), 1));
end
