function [theta_deg, phi_deg] = refine_jammer_direction(array, jammer_state, covariance, frequency_offsets_hz)
% ══════════════════════════════════════════════════════════════════
% REFINE_JAMMER_DIRECTION
% Re-aim the detector's angle with the steering vector at the jammer's own
% frequency (or frequencies).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [theta_deg, phi_deg] = REFINE_JAMMER_DIRECTION(array, jammer_state, ...
%                                                  covariance, frequency_offsets_hz)
%
%   WHY. detect_jammer scans e(theta, f0). A jammer at f_t ~= f0 is matched
%   best by the direction it appears to come from AT f0 -- its squinted
%   direction, sin(theta') = sin(theta) f_t / f0. Off broadside that is a
%   fraction of a degree and the 1-degree grid absorbs it; near endfire the
%   squinted direction does not exist (sin > 1) and the scan settles on a
%   neighbour, typically one grid step off -- too far for a large array's null.
%
%   HOW. Around the detector's answer (+-NEIGHBOURHOOD_STEPS grid steps in
%   theta and phi), pick the grid direction whose response at the given
%   frequencies best matches the jammer's spatial signature. Both are taken
%   with the look direction projected out, P = I - e_s e_s' / ||e_s||^2
%   (e_s = signal steering at f0): v is the dominant eigenvector of P R P, and
%
%       score(theta, phi) = max_f |v' P e(theta, phi, f)|^2 / ||P e(theta, phi, f)||^2
%
%   WHY THE PROJECTION [C1]. Unprojected, v is the dominant eigenvector of R.
%   When the signal is not far weaker than the jammer, the two eigenvectors of
%   a correlated pair are both mixtures of e_s and e_j, and v pulls the null
%   toward the signal (irregular_array_4, 26 -> 13 deg, port SNR 20 / JNR 20:
%   refined to 15 deg, 14.7 dB below the oracle). With e_s removed, P R P
%   holds the jammer alone and v = P e_j exactly. Against a strong jammer
%   both give the same angle (checked on 236 sweep_statistics cases).
%   The signal direction is the receiver's own look direction, not truth.
%
%   With one frequency (frequency_aware_null) this is the detector's scan
%   redone at f_hat; with a set spanning the band (band_null) it finds the
%   direction regardless of where in the band the jammer is.
%
%   Inputs:
%       array                : make_array + add_wideband_geometry, with
%                              .profile (signal_theta_deg, signal_phi_deg).
%       jammer_state         : from detect_jammer (theta_deg, phi_deg).
%       covariance           : (n_el x n_el) sample covariance.
%       frequency_offsets_hz : (1 x n_f) where to evaluate e. Units: Hz.
%
%   Outputs:
%       theta_deg, phi_deg : refined direction, on the pattern grid. Units: deg.

% ────────────────────────── CONSTANTS ─────────────────────────────

% Search half-width, in grid steps. The squint at the band edge moves a
% direction by under 0.5 deg except within a few degrees of endfire, where the
% detector lands one step off; two steps cover both with margin.
NEIGHBOURHOOD_STEPS = 2;

signal_steering = wideband_steering(array, array.profile.signal_theta_deg, ...
                                    array.profile.signal_phi_deg, 0);
projector = eye(size(covariance, 1)) - signal_steering * signal_steering' / (signal_steering' * signal_steering);
projected = projector * covariance * projector;

[eigenvectors, eigenvalues] = eig((projected + projected') / 2);
[~, largest] = max(real(diag(eigenvalues)));
signature = eigenvectors(:, largest);

theta_step = median(diff(array.theta_deg(:)));
phi_step   = median(diff(array.phi_deg(:)));
theta_candidates = array.theta_deg(abs(array.theta_deg - jammer_state.theta_deg) ...
                                   <= NEIGHBOURHOOD_STEPS * theta_step + 1e-9);
phi_distance = abs(mod(array.phi_deg - jammer_state.phi_deg + 180, 360) - 180);
phi_candidates = array.phi_deg(phi_distance <= NEIGHBOURHOOD_STEPS * phi_step + 1e-9);

best_score = -Inf;
theta_deg = jammer_state.theta_deg;
phi_deg   = jammer_state.phi_deg;
for i = 1:numel(theta_candidates)
    for k = 1:numel(phi_candidates)
        response = projector * wideband_steering(array, theta_candidates(i), phi_candidates(k), ...
                                                 frequency_offsets_hz);
        score = max(abs(signature' * response) .^ 2 ./ sum(abs(response) .^ 2, 1));
        if score > best_score
            best_score = score;
            theta_deg = theta_candidates(i);
            phi_deg   = phi_candidates(k);
        end
    end
end
end
