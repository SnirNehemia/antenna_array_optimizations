function [weights, diagnostic] = band_null(array, jammer_state, covariance, ofdm)
% ══════════════════════════════════════════════════════════════════
% BAND_NULL
% Improvement 2: detect & null with a null that is wide in frequency, so the
% jammer's frequency (or bandwidth) does not need to be known.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [weights, diagnostic] = BAND_NULL(array, jammer_state, covariance, ofdm)
%
%   Instead of one constraint w' e_j(f0) = 0, demand w' e_j(f) ~ 0 for every f
%   in the receiver's band. The vectors e_j(theta_hat, f) across 20 MHz are
%   highly correlated, so they span only a few dimensions; null those:
%
%     0. Re-aim: near endfire the detector's f0 scan lands one grid step off
%        a jammer away from f0. Redo it locally against the whole band
%        (refine_jammer_direction) -- still without knowing the frequency.
%     1. A = [e_j(f_1) ... e_j(f_M)], M frequencies across +-fs/2.
%     2. SVD: A = U S V'. The first r columns of U carry all but a fraction
%        rho_r of the worst-case per-frequency energy.
%     3. Choose the smallest r that puts the leftover jammer 10 dB under the
%        noise, using the MEASURED jammer-to-noise ratio:
%            rho_r * (lambda_max / sigma^2 - 1)  <=  LEAKAGE_BELOW_NOISE
%        (lambda_max: largest covariance eigenvalue; sigma^2: noise floor,
%        noise_floor_power). By Cauchy-Schwarz, |w' e_j(f)|^2 <= ||w||^2 *
%        rho_r ||e_j(f)||^2, so the bound holds at every f in the band.
%     4. Null U(:, 1:r), capped at n_el - 2 so one degree of freedom is left
%        beyond the signal constraint (on a small array the cap is what binds).
%
%   r = 1 nulls the band-average jammer direction; r = 2 adds the derivative
%   in frequency, and so on -- the SVD picks the best basis.
%
%   Inputs:
%       array        : make_array + add_wideband_geometry.
%       jammer_state : from detect_jammer (is_present, theta_deg, phi_deg).
%       covariance   : (n_el x n_el) sample covariance, as fed to detect_jammer.
%       ofdm         : from wifi_numerology (sample_rate_hz).
%
%   Outputs:
%       weights    : (n_el x 1) complex, unit gain on the signal at f0.
%       diagnostic : [r, theta_deg] -- the number of null columns used
%                    (0 = quiescent) and the refined null direction (deg).

% ────────────────────────── CONSTANTS ─────────────────────────────

% Frequencies sampled across the band. The span ~ (D/lambda) * (B/f0) radians
% of phase is at most 0.1 rad here, so 33 points oversample it greatly.
N_BAND_FREQUENCIES = 33;

% Leftover jammer power, as a fraction of the noise, that the null must reach
% at the worst frequency in the band. 0.1 = 10 dB under the noise.
LEAKAGE_BELOW_NOISE = 0.1;

signal_steering = wideband_steering(array, array.profile.signal_theta_deg, ...
                                    array.profile.signal_phi_deg, 0);

if ~jammer_state.is_present || ~isfinite(jammer_state.theta_deg)
    weights = quiescent_weights(signal_steering);
    diagnostic = [0, NaN];
    return
end

% ── 0. re-aim, against the whole band ──
band_hz = linspace(-ofdm.sample_rate_hz / 2, ofdm.sample_rate_hz / 2, N_BAND_FREQUENCIES);
[theta_deg, phi_deg] = refine_jammer_direction(array, jammer_state, covariance, band_hz);

% ── 1-2. the jammer's response across the band, and its basis ──
band = wideband_steering(array, theta_deg, phi_deg, band_hz);
[basis, ~, ~] = svd(band, 'econ');

% ── 3. how deep the null has to be: the measured jammer-to-noise ratio ──
noise_power = noise_floor_power(covariance);
jammer_to_noise = max(real(eig(covariance))) / noise_power - 1;

max_constraints = array.n_elements - 2;
n_constraints = max_constraints;
column_energy = sum(abs(band) .^ 2, 1);
for r = 1:max_constraints
    leftover = band - basis(:, 1:r) * (basis(:, 1:r)' * band);
    worst_fraction = max(sum(abs(leftover) .^ 2, 1) ./ column_energy);
    if worst_fraction * jammer_to_noise <= LEAKAGE_BELOW_NOISE
        n_constraints = r;
        break
    end
end
n_constraints = max(n_constraints, 1);

% ── 4. the solve ──
[weights, is_constrained] = null_constraint_weights(signal_steering, basis(:, 1:n_constraints));
if ~is_constrained
    n_constraints = 0;
end
diagnostic = [n_constraints, theta_deg];
end
