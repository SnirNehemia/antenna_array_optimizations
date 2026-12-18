function T = w6_eps_table(n_extra_builds)
% ══════════════════════════════════════════════════════════════════
% W6_EPS_TABLE
% [M8-PRE W6] The loading calculator's accuracy: the formula
%     eps^2 = (1 - s/N) (phase^2 + gain^2 + sigma^2)
% against the Monte-Carlo eps^2 of loading_window/probes/leak_probe.m, on
% the 7 arrays at 1/2x, 1x and 2x the combined calibration point.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   T = W6_EPS_TABLE()                % leak_probe's 3 builds
%   T = W6_EPS_TABLE(n_extra_builds)  % plus more builds for the per-direction check
%
%   MONTE CARLO (as leak_probe): per array, E1's pairs (loading_window_design
%   pair set), hardware builds perturb_array_patterns(base, knobs, seed):
%       eps^2 = 1 - |c' t|^2 / (|c|^2 |t|^2)
%   c the clean steering vector toward the signal, t the build's.
%   FORMULA (what the calculator computes from three knobs and the array):
%       v     = (pi/180 phase_rms_deg)^2 + (ln10/20 gain_rms_db)^2 + 10^(sigma_db/10)
%       s     = N sum|c|^4 / (sum|c|^2)^2        (element power spread, 1 = equal)
%       eps^2 = (1 - s/N) v                      (expected value, per direction)
%   Scales: phase and gain x scale, sigma_db + 20 log10(scale), as E1.
%
%   REPORTED per array x scale: the formula's mean and median over the
%   directions, the Monte Carlo's mean, median and p90 over directions x
%   builds, and formula - MC (mean vs mean, median vs median). With
%   n_extra_builds, also the per-direction error: per pair, formula vs the MC
%   mean over all builds; median and p90 of |difference| over the pairs.
%
%   Output:
%       T : table; also printed and saved to results/w6_eps_table.mat.

if nargin < 1
    n_extra_builds = 0;
end
this_folder = fileparts(mfilename('fullpath'));
root = fileparts(this_folder);
addpath(fullfile(root, 'loading_window')); addpath(root);
addpath(fullfile(root, '..', 'antijam_clear')); addpath(fullfile(root, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
data_dir = fullfile(root, '..', '..', 'data');
design = loading_window_design();
SCALES = [0.5, 1, 2];
seeds = [design.hardware_seeds, 20261215 + (1:n_extra_builds)];

rows = {};
for a = 1:size(design.arrays, 1)
    base = make_array(fullfile(data_dir, design.arrays{a, 1}), design.arrays{a, 2}, 0, design.phi_deg);
    guard_deg = zeros(1, 61);
    for sd = 0:60
        pr = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, sd, design.phi_deg);
        guard_deg(sd + 1) = pr.guard_deg;
        if ~pr.is_target_illuminated, guard_deg(sd + 1) = Inf; end
    end
    all_pairs = sweep_statistics_design(guard_deg);
    pairs = all_pairs(all_pairs(:, 1) == design.pair_set, 2:3);
    N = base.n_elements;
    n_p = size(pairs, 1);
    clean = zeros(N, n_p);
    spread = zeros(1, n_p);
    for p = 1:n_p
        clean(:, p) = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, pairs(p, 1), design.phi_deg);
        spread(p) = N * sum(abs(clean(:, p)) .^ 4) / sum(abs(clean(:, p)) .^ 2) ^ 2;
    end
    for scale = SCALES
        knobs = design.combined;
        knobs.phase_rms_deg = scale * knobs.phase_rms_deg;
        knobs.gain_rms_db   = scale * knobs.gain_rms_db;
        knobs.sigma_db      = knobs.sigma_db + 20 * log10(scale);
        v = deg2rad(knobs.phase_rms_deg) ^ 2 + (log(10) / 20 * knobs.gain_rms_db) ^ 2 + 10 ^ (knobs.sigma_db / 10);
        formula = (1 - spread / N) * v;                                   % (1 x n_p)
        mc = zeros(numel(seeds), n_p);
        for b = 1:numel(seeds)
            tr = perturb_array_patterns(base, knobs, seeds(b));
            for p = 1:n_p
                c = clean(:, p);
                t = steering_vector(tr.element_patterns, base.theta_deg, base.phi_deg, pairs(p, 1), design.phi_deg);
                mc(b, p) = 1 - abs(c' * t) ^ 2 / (norm(c) ^ 2 * norm(t) ^ 2);
            end
        end
        probe = mc(1:numel(design.hardware_seeds), :);                  % leak_probe's own builds
        db = @(x) 10 * log10(x);
        per_direction = abs(db(formula) - db(mean(mc, 1)));
        rows(end + 1, :) = {design.arrays{a, 1}, N, scale, median(spread), ...
            db(mean(formula)), db(median(formula)), db(mean(probe(:))), db(median(probe(:))), ...
            db(p90(probe(:))), db(mean(formula)) - db(mean(probe(:))), ...
            db(median(formula)) - db(median(probe(:))), numel(seeds), ...
            median(per_direction), p90(per_direction)}; %#ok<AGROW>
        fprintf(['%-22s N=%2d %3.1fx s %.2f | formula mean %6.1f med %6.1f | MC mean %6.1f med %6.1f ' ...
                 'p90 %6.1f | diff mean %+5.2f med %+5.2f dB | per-dir (%d builds) med %.2f p90 %.2f\n'], rows{end, :});
    end
end
T = cell2table(rows, 'VariableNames', {'array', 'N', 'scale', 's_median', 'formula_mean_db', ...
    'formula_median_db', 'mc_mean_db', 'mc_median_db', 'mc_p90_db', 'diff_mean_db', 'diff_median_db', ...
    'n_builds', 'per_direction_median_db', 'per_direction_p90_db'});
out_dir = fullfile(this_folder, 'results');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end
save(fullfile(out_dir, sprintf('w6_eps_table_b%d.mat', numel(seeds))), 'T', 'design', 'SCALES', 'seeds', '-v7');
end

function v = p90(x)
% 90th percentile as leak_probe (base MATLAB).
x = sort(x(:));
v = x(max(1, round(0.9 * numel(x))));
end
