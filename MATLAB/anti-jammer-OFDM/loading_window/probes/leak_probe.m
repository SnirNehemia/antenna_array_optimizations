function T = leak_probe()
% Effective steering mismatch eps^2 per array at the 1x combined point,
% over E1's pairs and builds, split into its causes.
root = 'D:\python\anetnna_array_optimizations\MATLAB\anti-jammer-OFDM';
addpath(fullfile(root, 'loading_window')); addpath(root);
addpath(fullfile(root, '..', 'antijam_clear')); addpath(fullfile(root, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
data_dir = fullfile(root, '..', '..', 'data');
design = loading_window_design();
knob_sets = struct('name', {'combined', 'bias_only', 'ripple_only'}, ...
    'phase', {1, 1, 0}, 'gain', {0.5, 0.5, 0}, 'sigma', {-30, -Inf, -30});
T = {};
for a = 1:size(design.arrays, 1)
    base = make_array(fullfile(data_dir, design.arrays{a, 1}), design.arrays{a, 2}, 0, design.phi_deg);
    guard_deg = zeros(1, 61);
    for sd = 0:60
        pr = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, sd, design.phi_deg);
        guard_deg(sd + 1) = pr.guard_deg; if ~pr.is_target_illuminated, guard_deg(sd + 1) = Inf; end
    end
    rows = sweep_statistics_design(guard_deg);
    pairs = rows(rows(:, 1) == design.pair_set, 2:3);
    N = base.n_elements;
    for k = 1:numel(knob_sets)
        ks = knob_sets(k);
        e2 = []; spread = []; g_j = [];
        for seed = design.hardware_seeds
            knobs = design.combined; knobs.phase_rms_deg = ks.phase; knobs.gain_rms_db = ks.gain; knobs.sigma_db = ks.sigma;
            tr = perturb_array_patterns(base, knobs, seed);
            for p = 1:size(pairs, 1)
                c = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, pairs(p, 1), design.phi_deg);
                t = steering_vector(tr.element_patterns, base.theta_deg, base.phi_deg, pairs(p, 1), design.phi_deg);
                cj = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, pairs(p, 2), design.phi_deg);
                e2(end + 1) = 1 - abs(c' * t) ^ 2 / (norm(c) ^ 2 * norm(t) ^ 2); %#ok<AGROW>
                % element power spread toward the signal: N * sum|c|^4 / (sum|c|^2)^2 (1 = equal)
                spread(end + 1) = N * sum(abs(c) .^ 4) / sum(abs(c) .^ 2) ^ 2; %#ok<AGROW>
                g_j(end + 1) = abs(c' * cj) ^ 2 / (norm(c) ^ 2 * norm(cj) ^ 2); %#ok<AGROW>
            end
        end
        T(end + 1, :) = {design.arrays{a, 1}, N, ks.name, 10 * log10(median(e2)), 10 * log10(p90(e2)), ...
                         median(spread), 10 * log10(median(g_j))}; %#ok<AGROW>
        fprintf('%-24s N=%d %-12s eps2 med %6.1f dB p90 %6.1f dB | el. power spread %.2f | jammer sidelobe med %6.1f dB\n', T{end, :});
    end
end
end

function v = p90(x)
x = sort(x); v = x(max(1, round(0.9 * numel(x))));
end
