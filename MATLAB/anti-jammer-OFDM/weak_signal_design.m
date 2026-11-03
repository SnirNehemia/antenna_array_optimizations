function [pairs, seeds, arrays, snr_port_db, jnr_port_db] = weak_signal_design(guard_deg)
% ══════════════════════════════════════════════════════════════════
% WEAK_SIGNAL_DESIGN
% The fixed experimental design of the weak-signal / weak-jammer study [C1].
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [pairs, seeds, arrays, snr_port_db, jnr_port_db] = WEAK_SIGNAL_DESIGN(guard_deg)
%
%   Client question (meeting 2026-11-02): how do the leading methods do at
%   5 dB SNR and 5 dB JNR? Decided with the user (plan, point 1): both powers
%   are quoted AT THE ELEMENT PORT, and 5/5 is one cell of a grid.
%
%   ANGLE PAIRS (signal theta, jammer theta; phi = 0 cut):
%     the two published pairs 30/75 and 30/90, which tie back to every
%     earlier report, then the first N_RANDOM_PAIRS random pairs of
%     sweep_statistics_design -- same seeded stream, same scope rule, so they
%     are a subset of the 11-02 statistics study's pairs.
%
%   Called with no argument it returns only seeds, arrays and the power axes
%   (pairs empty), for callers that have not loaded an array yet.
%
%   Input:
%       guard_deg : (1 x 61) the array's guard half-sector for signal theta
%                   0..60 deg (as sweep_statistics_design). Units: degrees.
%
%   Outputs:
%       pairs       : (n_pairs x 3) [set, signal_deg, jammer_deg],
%                     set = 1 published, 2 random.
%       seeds       : (1 x n_seeds) RandStream seeds.
%       arrays      : (n_arrays x 3) cell {array folder, sweep folder, component}.
%       snr_port_db : (1 x n_snr) signal power over noise at the element port,
%                     mean over elements. Units: dB.
%       jnr_port_db : (1 x n_jnr) jammer power over noise at the element port,
%                     mean over elements, over the whole 20 MHz. Units: dB.

PUBLISHED_PAIRS = [30, 75;
                   30, 90];
N_RANDOM_PAIRS  = 20;
N_SEEDS         = 3;

snr_port_db = [0, 5, 10, 20];
jnr_port_db = [-5, 0, 5, 10, 20];

[~, statistics_seeds, arrays] = sweep_statistics_design();
seeds = statistics_seeds(1:N_SEEDS);

pairs = [];
if nargin < 1
    return
end

statistics_design = sweep_statistics_design(guard_deg);
random_pairs = statistics_design(statistics_design(:, 1) == 2, 2:3);
random_pairs = random_pairs(1:N_RANDOM_PAIRS, :);

for p = 1:size(PUBLISHED_PAIRS, 1)
    separation = abs(diff(PUBLISHED_PAIRS(p, :)));
    if ~(separation > guard_deg(PUBLISHED_PAIRS(p, 1) + 1))
        error('weak_signal_design:PublishedOutOfScope', ...
            'Published pair %d -> %d deg lies inside this array''s guard (%.1f deg).', ...
            PUBLISHED_PAIRS(p, 1), PUBLISHED_PAIRS(p, 2), guard_deg(PUBLISHED_PAIRS(p, 1) + 1));
    end
end

pairs = [ones(size(PUBLISHED_PAIRS, 1), 1), PUBLISHED_PAIRS;
         2 * ones(N_RANDOM_PAIRS, 1),       random_pairs];
end
