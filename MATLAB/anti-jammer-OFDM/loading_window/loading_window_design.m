function design = loading_window_design()
% ══════════════════════════════════════════════════════════════════
% LOADING_WINDOW_DESIGN
% The fixed design of E1, the analytic loading-window map.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   design = LOADING_WINDOW_DESIGN()
%
%   One place that says which cases exist, so the shards and the analysis
%   agree. Decisions D1-D4 of the plan, confirmed 2026-11-25:
%
%     D1 mismatch : clean, 1/2x, 1x, 2x the [C2] combined point
%                   (1 deg phase RMS, 0.5 dB gain RMS, sigma -30 dB, l = 20 deg).
%                   "k x" scales both bias spreads by k and sigma by k
%                   (sigma_db + 20 log10 k). Same build seeds at every level,
%                   so a level sweep scales one fixed hardware shape.
%     D2 arrays   : 7 multi-element arrays (the two swept ones + 5 others).
%                   Dipole (1 el) and patch_back2back (2 el, dual-pol) are
%                   left out: they cannot null, so a loading has nothing to set.
%     D3 loading  : 1, 3, 10, 30, 100, 300, 1000, 3000 x noise floor.
%     D4 E4       : the selective full-depth null runs here, on the same grid
%                   of thresholds.
%
%   Angle pairs: the random pairs of sweep_statistics_design (phi = 0 cut,
%   signal theta 0..60, jammer 0..90, in each array's own scope), so E1 lines
%   up with the OFDM studies on the two swept arrays.
%
%   Outputs:
%       design : struct with fields
%           arrays            : (n_arrays x 2) cell {data folder, component}.
%           snr_port_db       : (1 x n) signal at the element port. Units: dB.
%           jnr_port_db       : (1 x n) jammer at the element port. Units: dB.
%           loading_factors   : (1 x n) max_sinr_weights loading_factor.
%           thresholds        : (1 x n) selective-null threshold, excess
%                               eigenvalue over the noise floor, linear.
%           mismatch_scale    : (1 x n) multiples of the combined point.
%           combined          : struct, the 1x knobs for perturb_array_patterns.
%           hardware_seeds    : (1 x n_builds) perturb_array_patterns seeds.
%           phi_deg           : the azimuth cut. Units: deg.
%           pair_set          : which sweep_statistics_design set to use (2 = random).

design.arrays = {'irregular_array_4',     'Copol';
                 'patchs_with_monopoles', 'Cross';
                 'irregular_array_3',     'Copol';
                 'spacing0.6',            'Cross';
                 'spacing0.6_disturbed3', 'Cross';
                 'Monopoles',             'Theta';
                 'ManyDipoles',           'Theta'};

design.snr_port_db     = -5:5:30;
design.jnr_port_db     = -5:5:50;
design.loading_factors = [1, 3, 10, 30, 100, 300, 1000, 3000];
design.thresholds      = design.loading_factors;

design.mismatch_scale = [0, 0.5, 1, 2];
design.combined = struct('phase_rms_deg', 1, 'gain_rms_db', 0.5, ...
                         'sigma_db', -30, 'correlation_deg', 20);
% The first three [C2] build seeds: the 1x level here is C2's combined point
% on the same hardware shapes.
design.hardware_seeds = 20261103 + (1:3);

design.phi_deg  = 0;
design.pair_set = 2;
end
