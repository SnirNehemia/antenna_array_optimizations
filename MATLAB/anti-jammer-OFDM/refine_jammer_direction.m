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
%   frequencies best matches the jammer's spatial signature, the dominant
%   eigenvector v of the covariance:
%
%       score(theta, phi) = max_f |v' e(theta, phi, f)|^2 / ||e(theta, phi, f)||^2
%
%   With one frequency (frequency_aware_null) this is the detector's scan
%   redone at f_hat; with a set spanning the band (band_null) it finds the
%   direction regardless of where in the band the jammer is.
%
%   Inputs:
%       array                : make_array + add_wideband_geometry.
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

[eigenvectors, eigenvalues] = eig((covariance + covariance') / 2);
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
        response = wideband_steering(array, theta_candidates(i), phi_candidates(k), ...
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
