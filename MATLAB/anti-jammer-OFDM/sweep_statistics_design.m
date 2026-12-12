function [design, seeds, arrays, jsr_db, grid_axes] = sweep_statistics_design(guard_deg)
% ══════════════════════════════════════════════════════════════════
% SWEEP_STATISTICS_DESIGN
% The fixed experimental design of the measured-band statistics study.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [design, seeds, arrays, jsr_db, grid_axes] = SWEEP_STATISTICS_DESIGN(guard_deg)
%
%   One place that says which cases exist, so every shard and the analysis
%   agree on them. Deterministic: the random pairs come from their own seeded
%   stream, never the global one.
%
%   TWO SETS OF ANGLE PAIRS (signal theta, jammer theta; phi = 0 cut, integer
%   degrees, so every direction is on the CST 1-degree grid):
%     grid   : signal in {0,15,30,45,60}, jammer every 5 deg over 0..90.
%              For heatmaps; contains the published 30/75 and 30/90 cases.
%     random : signal uniform on 0..60, jammer uniform on 0..90.
%              For population statistics that do not depend on a grid.
%   Both keep only pairs make_scenario accepts: |jammer - signal| greater
%   than the array's guard sector at that signal angle (half its wider 3 dB
%   beamwidth; antijam_clear's scope rule) and at least MIN_SEPARATION_DEG.
%   The design is therefore per array. The random pairs are drawn from each
%   array's own in-scope region (rejection sampling), so every array gets
%   N_RANDOM_PAIRS of them; the grid simply loses its out-of-scope cells.
%
%   Called with no argument it returns only seeds, arrays and jsr_db (design
%   and grid_axes empty), for callers that have not loaded an array yet.
%
%   Input:
%       guard_deg : (1 x 61) the array's guard half-sector for signal theta
%                   0..60 deg, from array_profile; Inf where the signal
%                   direction is not illuminated. Units: degrees.
%
%   Outputs:
%       design : (n_pairs x 3) [set, signal_theta_deg, jammer_theta_deg],
%                set = 1 grid, 2 random.
%       seeds  : (1 x n_seeds) RandStream seeds. Each changes the noise, the
%                data bits and the tone's start phase, hence the covariance
%                estimates and every adaptive method's weights.
%       arrays : (n_arrays x 3) cell {array folder, sweep folder, component}.
%       jsr_db : (1 x n_jsr) jammer-to-signal ratio at the element ports. Units: dB.
%       grid_axes : struct, signal_deg and jammer_deg of the full grid.

GRID_SIGNAL_DEG    = 0:15:60;
GRID_JAMMER_DEG    = 0:5:90;
RANDOM_SIGNAL_DEG  = [0, 60];
RANDOM_JAMMER_DEG  = [0, 90];
N_RANDOM_PAIRS     = 100;
MIN_SEPARATION_DEG = 10;
DESIGN_SEED        = 20261101;

seeds  = [20260912, 7, 101, 1009, 4242];
arrays = {'irregular_array_4',     'Sparse_sweep',                'Copol';
          'patchs_with_monopoles', 'patchs_with_monopoles_sweep', 'Cross'};
jsr_db = [20, 40];

grid_axes = struct('signal_deg', GRID_SIGNAL_DEG, 'jammer_deg', GRID_JAMMER_DEG);
design = [];
if nargin < 1
    return
end
if numel(guard_deg) ~= RANDOM_SIGNAL_DEG(2) + 1
    error('sweep_statistics_design:Guard', ...
        'guard_deg must hold one value per signal angle 0..%d deg.', RANDOM_SIGNAL_DEG(2));
end
in_scope = @(s, j) abs(j - s) >= MIN_SEPARATION_DEG & abs(j - s) > reshape(guard_deg(s + 1), size(s));

[signal, jammer] = meshgrid(GRID_SIGNAL_DEG, GRID_JAMMER_DEG);
keep = in_scope(signal(:), jammer(:));
grid_pairs = [signal(keep), jammer(keep)];

stream = RandStream('mt19937ar', 'Seed', DESIGN_SEED);
random_pairs = zeros(N_RANDOM_PAIRS, 2);
n = 0;
while n < N_RANDOM_PAIRS
    candidate = [randi(stream, RANDOM_SIGNAL_DEG), randi(stream, RANDOM_JAMMER_DEG)];
    if in_scope(candidate(1), candidate(2))
        n = n + 1;
        random_pairs(n, :) = candidate;
    end
end

design = [ones(size(grid_pairs, 1), 1), grid_pairs;
          2 * ones(N_RANDOM_PAIRS, 1),  random_pairs];
end
