function weights = known_noise_max_sinr(covariance, array, loading_factor, noise_power)
% ══════════════════════════════════════════════════════════════════
% KNOWN_NOISE_MAX_SINR
% max_sinr_weights with the loading scaled to a CALIBRATED noise power
% instead of one estimated from the covariance. A what-if for [C3] E3.1.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   weights = KNOWN_NOISE_MAX_SINR(covariance, array, loading_factor, noise_power)
%
%   antijam_clear/max_sinr_weights sets delta = loading_factor x
%   noise_floor_power(covariance), the median of the lower half of the
%   covariance eigenvalues. From a short block that floor is biased low (the
%   Marchenko-Pastur spread), and from fewer samples than elements it is
%   ~zero: the covariance is rank-deficient. This variant takes the noise
%   power as the receiver would know it from calibration (a measurement with
%   no signal and no jammer), and is otherwise the same one line:
%
%       w = (R + delta I) \ e_s,  normalised to w' e_s = 1,  delta = L * noise_power
%
%   It answers one question: is the short-block limit physics (loaded SMI
%   needs ~2 x interference rank samples) or the delivered noise-floor
%   estimator? It is NOT a delivered method; max_sinr_weights is unchanged.
%
%   noise_power is a calibration constant, not the scenario: the per-element
%   receiver noise is a property of the hardware the receiver can measure.
%
%   Inputs:
%       covariance     : (n_elements x n_elements) Hermitian. Units: power.
%       array          : struct from make_array (patterns, profile).
%       loading_factor : delta as a multiple of noise_power. Must be > 0.
%       noise_power    : calibrated per-element noise power. Units: power.
%
%   Outputs:
%       weights : (n_elements x 1) complex, unit gain on the assumed signal.

if ~(loading_factor > 0) || ~(noise_power > 0)
    error('known_noise_max_sinr:BadInput', ...
        'loading_factor and noise_power must be positive; got %g and %g.', ...
        loading_factor, noise_power);
end
profile = array.profile;
signal_steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                  profile.signal_theta_deg, profile.signal_phi_deg);
loaded = covariance + loading_factor * noise_power * eye(size(covariance, 1));
whitened = loaded \ signal_steering;
weights = whitened / conj(signal_steering' * whitened);
if ~all(isfinite(weights))
    error('known_noise_max_sinr:NonFiniteWeights', 'The loaded solve produced non-finite weights.');
end
end
