function [pairs, design] = reaction_time_design(guard_deg)
% ══════════════════════════════════════════════════════════════════
% REACTION_TIME_DESIGN
% The fixed experimental design of the reaction-time study [C3].
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [pairs, design] = REACTION_TIME_DESIGN(guard_deg)
%
%   Client question (meeting 2026-11-02, point 3): how fast does the
%   covariance settle on a jammer, in samples and in time, and does a
%   low-duty jammer give it time to? Decided with the user (2026-11-23):
%     - 20 MHz Wi-Fi, one weight update per 88 us packet; 40/80 MHz as a
%       scaling column. Every method is scored at two latencies: weights
%       applied to the packet they were formed from (buffered, as every
%       published number) and to the NEXT packet (causal hardware).
%     - duty d in {1, 0.5, 0.1, 0.01}; long pulses 4 packets (352 us),
%       short pulses 100 samples (5 us).
%     - E3.1 runs the delivered algorithms unmodified plus a known-noise
%       what-if for max SINR.
%     - cells: port SNR 20 at port JNR 5 / 20 / 40, and the client's 5/5;
%       E3.1 adds a jammer-off cell for the false-alarm rate.
%     - loading 30 (delivered) and 300 ([C2]'s value for irr4).
%     - pairs: the 2 published + the first 6 random pairs of the statistics
%       design (the first 8 of weak_signal_design); 3 seeds, 2 for E3.3.
%
%   Called with no argument it returns only the design struct (pairs empty).
%
%   Input:
%       guard_deg : (1 x 61) as weak_signal_design. Units: degrees.
%
%   Outputs:
%       pairs  : (8 x 3) [set, signal_deg, jammer_deg], set 1 published, 2 random.
%       design : struct with fields
%           arrays          : (2 x 3) cell, as sweep_statistics_design.
%           cells           : struct array, name / snr_port_db / jnr_port_db
%                             (jnr_port_db = -Inf: jammer off).
%           seeds           : (1 x 3) for E3.1 and E3.2.
%           pulse_seeds     : (1 x 2) for E3.3.
%           block_lengths   : (1 x n_k) E3.1 block lengths K. Units: samples.
%           blocks_per_seed : E3.1 independent blocks per K per seed.
%           duty            : (1 x 3) duty cycles below 1.
%           long_on_packets : long-pulse on time. Units: packets.
%           short_pulse_samples : short-pulse length. Units: samples.
%           n_cycles        : pulses per run (trap 2: >= 8).
%           loadings        : (1 x 2) max SINR loading factors.
%           onset_on_steps  : on time of the onset run. Units: packets.

N_PAIRS = 8;

design = struct();
[~, design.seeds_all, design.arrays] = sweep_statistics_design();
design.seeds       = design.seeds_all(1:3);
design.pulse_seeds = design.seeds_all(1:2);
design.cells = struct('name',        {'s20_j5', 's20_j20', 's20_j40', 's5_j5', 's20_off'}, ...
                      'snr_port_db', {20,       20,        20,        5,       20}, ...
                      'jnr_port_db', {5,        20,        40,        5,       -Inf});
design.block_lengths   = [2, 3, 4, 6, 8, 10, 12, 16, 24, 32, 48, 64, 96, 128, 192, 256, ...
                          384, 512, 768, 1024, 1760];
design.blocks_per_seed = 20;
design.duty            = [0.5, 0.1, 0.01];
design.long_on_packets = 4;
design.short_pulse_samples = 100;
design.n_cycles        = 8;
design.loadings        = [30, 300];
design.onset_on_steps  = 60;

pairs = [];
if nargin < 1
    return
end
all_pairs = weak_signal_design(guard_deg);
pairs = all_pairs(1:N_PAIRS, :);
end
