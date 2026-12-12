function [weights, n_nulled] = selective_null_weights(covariance, array, threshold)
% ══════════════════════════════════════════════════════════════════
% SELECTIVE_NULL_WEIGHTS
% E4: null at full depth every direction above a power threshold; leave the
% rest at the quiescent beam.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   [weights, n_nulled] = SELECTIVE_NULL_WEIGHTS(covariance, array, threshold)
%
%   WHY. Diagonal loading couples two things: WHICH directions are suppressed
%   (those above (1 + L) sigma^2) and HOW DEEP (depth ~ (1 + L) / (N JNR)).
%   This beamformer decouples them: a threshold picks the directions, and each
%   picked direction gets a full null.
%
%   HOW.
%     1. PICK. P = I - e_s e_s' / ||e_s||^2 removes the look direction (as in
%        refine_jammer_direction), so the signal's own eigenvalue can never be
%        picked. Eigen-decompose P R P and pick every eigenvector whose EXCESS
%        over the noise floor, lambda - sigma^2, is above threshold * sigma^2.
%        sigma^2 = noise_floor_power(R), the floor max_sinr_weights scales its
%        loading by, so threshold and loading_factor are on the same scale.
%        A mismatched signal leaks its off-look part into P R P; the threshold
%        is what keeps that leak from being picked, exactly as the loading does.
%     2. RECOVER THE FULL JAMMER VECTORS. A picked v_k is P a_j, the jammer
%        with its on-look part removed. Nulling v_k alone leaves that part
%        (the quiescent sidelobe) untouched -- caught by test 3, 32 dB lost.
%        The jammers lie in span{e_s, v_1..v_m}. In an orthonormal basis B of
%        that span, Q = B' R B - sigma^2 I = S e e' + (jammer part), e = B' e_s.
%        The signal is removed by its Capon power in the span,
%        S_hat = 1 / (e' Q^-1 e), the largest S that keeps Q - S e e' >= 0;
%        the m dominant eigenvectors of Q - S_hat e e', mapped back by B, are
%        the jammer vectors.
%     3. null_constraint_weights(e_s, jammers): unit gain on e_s, exact zeros on
%        the jammer vectors, minimum norm otherwise.
%
%   The threshold is fixed per deployment, like the loading. It is NOT set
%   from the data: data-driven adaptive loading is closed (brief section 3.1).
%
%   Inputs:
%       covariance : (n_el x n_el) Hermitian. Units: power.
%       array      : struct from make_array (patterns, grids, .profile).
%       threshold  : excess eigenvalue over the noise floor, linear, > 0.
%
%   Outputs:
%       weights  : (n_el x 1) complex, unit gain on the assumed signal direction.
%       n_nulled : number of directions nulled (0 = quiescent beam).

if ~(threshold > 0)
    error('selective_null_weights:BadThreshold', 'threshold must be positive; got %g.', threshold);
end

signal_steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                  array.profile.signal_theta_deg, array.profile.signal_phi_deg);
n_el = size(covariance, 1);
noise_power = noise_floor_power(covariance);

projector = eye(n_el) - signal_steering * signal_steering' / (signal_steering' * signal_steering);
projected = projector * covariance * projector;
[eigenvectors, eigenvalues] = eig((projected + projected') / 2);
excess = real(diag(eigenvalues)) - noise_power;
picked = eigenvectors(:, excess > threshold * noise_power);

% P R P has rank <= n_el - 1 (e_s is in its null space), so at most n_el - 1
% can be picked; null_constraint_weights' limit holds by construction.
n_nulled = size(picked, 2);
if n_nulled == 0
    weights = signal_steering / (signal_steering' * signal_steering);
    return
end

% ── recover the full jammer vectors in span{e_s, picked} ──
basis = [signal_steering / norm(signal_steering), picked];     % orthonormal: picked is in range(P)
reduced = basis' * covariance * basis;
reduced = (reduced + reduced') / 2 - noise_power * eye(n_nulled + 1);
[u, d] = eig(reduced);
reduced = u * diag(max(real(diag(d)), 0)) * u';                 % clamp rounding below zero
e = basis' * signal_steering;
% A tiny ridge makes 1 / (e' Q^-1 e) -> 0 when e is outside range(Q) (no signal)
% instead of blowing up. Relative to trace(Q); it is far below any source.
RIDGE = 1e-12 * max(trace(reduced), eps);
signal_power = 1 / real(e' * ((reduced + RIDGE * eye(n_nulled + 1)) \ e));
remainder = reduced - signal_power * (e * e');
[u, d] = eig((remainder + remainder') / 2);
[~, order] = sort(real(diag(d)), 'descend');
jammers = basis * u(:, order(1:n_nulled));

weights = null_constraint_weights(signal_steering, jammers);
end
