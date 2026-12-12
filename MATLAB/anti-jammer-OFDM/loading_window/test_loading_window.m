% ══════════════════════════════════════════════════════════════════
% TEST_LOADING_WINDOW
% Checks for E1 of the loading ablation, on a synthetic 8-element lambda/2
% line array (isotropic elements), where the answers are known in closed form.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   1. max_sinr_weights' null depth follows -20 log10(1 + N JNR / (1 + L))
%      (no signal in R; the depth rule of the plan, section 1).
%   2. selective_null_weights with a huge threshold is the quiescent beam.
%   3. selective_null_weights against a strong jammer, clean steering, is within
%      0.05 dB of the oracle, and nulls exactly one direction.
%   4. selective_null_weights never picks the look direction: with only the
%      signal in R (no jammer, clean steering) it nulls nothing.
%   5. With the jammer but no signal in R, the signal-power estimate goes to
%      zero (the ridge) and the null is still exact.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fileparts(this_folder));
addpath(fullfile(fileparts(this_folder), '..', 'antijam_clear'));
addpath(fullfile(fileparts(this_folder), '..', 'matlab_utils'));

N = 8;
theta_deg = (0:180)';
phi_deg   = (0:359)';
[theta_grid, phi_grid] = ndgrid(theta_deg, phi_deg);
u = sind(theta_grid) .* cosd(phi_grid);                 % along the line (x axis)
element_patterns = zeros(N, numel(theta_deg), numel(phi_deg));
for n = 1:N
    element_patterns(n, :, :) = reshape(exp(1j * pi * (n - 1) * u), [1, size(u)]);
end
array = struct('element_patterns', element_patterns, 'theta_deg', theta_deg, ...
               'phi_deg', phi_deg, 'n_elements', N);
array.profile = struct('signal_theta_deg', 0, 'signal_phi_deg', 0);
steer = @(t) steering_vector(element_patterns, theta_deg, phi_deg, t, 0);
e_s = steer(0);
e_j = steer(40);
n_fail = 0;

% ── 1. depth rule ──
worst = 0;
for jnr_db = [5, 20, 40]
    P = 10 ^ (jnr_db / 10);
    R = eye(N) + P * (e_j * e_j');
    for L = [1, 3, 10, 30, 100, 300, 1000]
        w = max_sinr_weights(R, array, L);
        depth = 20 * log10(abs(w' * e_j) / abs(e_s' * e_j / N));
        rule  = -20 * log10(1 + N * P / (1 + L));
        worst = max(worst, abs(depth - rule));
    end
end
n_fail = n_fail + report(worst < 0.3, sprintf('depth rule, worst deviation %.3f dB (< 0.3)', worst));

% ── 2. huge threshold = quiescent ──
R = eye(N) + 1e4 * (e_j * e_j') + 100 * (e_s * e_s');
[w, k] = selective_null_weights(R, array, 1e12);
deviation = norm(w - e_s / N);
n_fail = n_fail + report(k == 0 && deviation < 1e-12, ...
    sprintf('huge threshold: %d nulls, |w - quiescent| = %.1e', k, deviation));

% ── 3. strong jammer, clean steering ──
S = 100;
R_in = eye(N) + 1e4 * (e_j * e_j');
R = R_in + S * (e_s * e_s');
[w, k] = selective_null_weights(R, array, 10);
oracle = S * real(e_s' * (R_in \ e_s));
achieved = S * abs(w' * e_s) ^ 2 / real(w' * R_in * w);
loss = 10 * log10(oracle / achieved);
n_fail = n_fail + report(k == 1 && loss < 0.05, ...
    sprintf('JNR 40 dB: %d null(s), loss %.4f dB (< 0.05)', k, loss));

% ── 4. never the look direction ──
R = eye(N) + 1e4 * (e_s * e_s');
[~, k] = selective_null_weights(R, array, 1);
n_fail = n_fail + report(k == 0, sprintf('signal only (SNR 40): %d nulls (0)', k));

% ── 5. jammer but no signal in R (the ridge path) ──
R = R_in;
[w, k] = selective_null_weights(R, array, 10);
achieved = S * abs(w' * e_s) ^ 2 / real(w' * R_in * w);
loss = 10 * log10(oracle / achieved);
n_fail = n_fail + report(k == 1 && loss < 0.05, ...
    sprintf('no signal in R: %d null(s), loss %.4f dB (< 0.05)', k, loss));

if n_fail > 0
    error('test_loading_window:Failed', '%d check(s) failed.', n_fail);
end
fprintf('test_loading_window: all checks PASS\n');

function failed = report(passed, message)
if passed
    fprintf('  PASS  %s\n', message);
    failed = 0;
else
    fprintf('  FAIL  %s\n', message);
    failed = 1;
end
end
