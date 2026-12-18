function [rate_mbps, table] = rate_table(mer_db, table)
% ══════════════════════════════════════════════════════════════════
% RATE_TABLE
% The rate a packet's MER supports, from the link's rate table.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [rate_mbps, table] = RATE_TABLE(mer_db, table)
%
%   The highest rate of the table whose MER threshold the packet meets; 0
%   below the lowest (the packet is lost). The validated link's table is the
%   802.11a/g rate set (link_presets, first preset):
%       MER (dB) >=  5   8  10  13  16  19  22  25
%       Mb/s         6   9  12  18  24  36  48  54
%   (BPSK 1/2 ... 64-QAM 3/4 in a 20 MHz channel; the thresholds from the
%   standard's EVM limits, plan decision 6.) The MER is the ideal-channel
%   one (score_packet): the receiver's own channel-estimate error is not in it.
%
%   Inputs:
%       mer_db : any shape. Units: dB.
%       table  : struct with fields mer_db and rate_mbps (1 x n each; the
%                thresholds increasing), as cfg.link.rate_table.
%
%   Outputs:
%       rate_mbps : the shape of mer_db. Units: Mb/s.
%       table     : the table, for display.

rate_mbps = zeros(size(mer_db));
for r = 1:numel(table.mer_db)
    rate_mbps(mer_db >= table.mer_db(r)) = table.rate_mbps(r);
end
end
