function check = loading_check_mc(model, signal_deg, assumed, progress_fn)
% ══════════════════════════════════════════════════════════════════
% LOADING_CHECK_MC
% The calculator's eps^2 checked by Monte Carlo: simulated hardware builds
% with the assumed errors, the steering mismatch measured on each.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   check = LOADING_CHECK_MC(model, signal_deg, assumed)
%
%   Per build (hardware_build with the assumed errors, correlation length
%   included):
%       eps^2 = 1 - |c' t|^2 / (|c|^2 |t|^2)
%   c the model's steering toward the signal, t the build's. The formula is
%   an expected value, so it is compared with the mean over the builds; one
%   build's eps^2 spreads widely (its p90 is 2-6 dB above the median on
%   patchs_with_monopoles). The 20 builds are those of the calibration
%   accuracy study (20261104-06 and 20261216-32), so the check repeats its
%   per-direction comparison.
%
%   Inputs:
%       model      : struct from array_load.
%       signal_deg : [theta, phi]. Units: degrees.
%       assumed    : struct with fields phase_rms_deg, gain_rms_db,
%                    pattern_noise_db, correlation_deg.
%
%       progress_fn : optional handle, keep_going = progress_fn(done, total),
%                    after each build; false stops the check.
%
%   Outputs:
%       check : [] if stopped, else struct with fields eps2_builds (1 x 20), eps2_mean,
%               eps2_formula, difference_db (formula over the mean, dB),
%               seeds.

SEEDS = [20261104, 20261105, 20261106, 20261215 + (1:17)];      % the accuracy study's builds

if nargin < 4
    progress_fn = @(done, total) true;
end
check = [];
c = steering(model, signal_deg(1), signal_deg(2));
eps2 = zeros(1, numel(SEEDS));
for b = 1:numel(SEEDS)
    truth = hardware_build(model, assumed, SEEDS(b));
    t = steering(truth, signal_deg(1), signal_deg(2));
    eps2(b) = 1 - abs(c' * t) ^ 2 / (norm(c) ^ 2 * norm(t) ^ 2);
    if ~progress_fn(b, numel(SEEDS))
        return
    end
end
profile = array_profile(model, signal_deg(1), signal_deg(2));
[~, formula] = loading_rule(model.n_elements, profile.element_spread, assumed, 0);
check = struct('eps2_builds', eps2, 'eps2_mean', mean(eps2), 'eps2_formula', formula, ...
               'difference_db', 10 * log10(formula / mean(eps2)), 'seeds', SEEDS);
end
