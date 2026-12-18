function [loading, eps2] = loading_rule(n_elements, element_spread, assumed, snr_top_db)
% ══════════════════════════════════════════════════════════════════
% LOADING_RULE
% Max SINR's diagonal loading from the calibration error and the highest
% SNR the link expects: L = eps N SNR_top.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [loading, eps2] = LOADING_RULE(n_elements, element_spread, assumed, snr_top_db)
%
%   WHY THIS L. Max SINR cancels the part of the signal that its steering
%   e_s gets wrong. That part's power, relative to the signal, is the
%   steering mismatch
%       eps^2 = 1 - |e_s' t|^2 / (|e_s|^2 |t|^2),    t the true steering.
%   With y = N SNR / (1 + L), the signal's leak through that mismatch costs
%   about eps^2 (2y + y^2) noise floors at the output. L = eps N SNR_top is
%   where y = 1/eps and the leak reaches the noise: the lower edge of the
%   loading window. Below it max SINR cancels the signal; above it more
%   loading only lets more jammer through. The best L sits inside the window
%   and moves up with the JNR, which the rule cannot see: in the loading
%   study's packet runs (2026-11) the rule was
%   below the best L in 23 of 24 cells on irregular_array_4 (median regret
%   1.3 dB) and centred on patchs_with_monopoles (0.1 dB). Kept because it
%   is explained by the physics, with no fitted constant.
%
%   THE MISMATCH FROM THE CALIBRATION ERROR (expected value, per direction):
%       v     = (pi/180 phase_rms_deg)^2 + (ln10/20 gain_rms_db)^2 + 10^(pattern_noise_db/10)
%       eps^2 = (1 - s/N) v
%   s the element spread toward the signal (array_profile): an error common
%   to all elements is no mismatch, and the more unequal the elements, the
%   less of the error is independent. Per direction it is within 0.13-0.51 dB
%   (median) and 0.35-0.76 dB (p90) of the Monte-Carlo mismatch averaged over
%   20 hardware builds, on 7 arrays at 1/2x, 1x and 2x the errors.
%
%   Inputs:
%       n_elements     : N.
%       element_spread : s, in [1, N].
%       assumed        : struct with fields phase_rms_deg, gain_rms_db,
%                        pattern_noise_db (-Inf for none). The errors the
%                        rule assumes, not necessarily the simulated ones.
%       snr_top_db     : the highest per-element SNR the link expects. Units: dB.
%
%   Outputs:
%       loading : L, 0 when no error is assumed (bench_loading refuses it). Units: noise floor.
%       eps2    : the expected steering mismatch eps^2. Units: none.

variance = deg2rad(assumed.phase_rms_deg) ^ 2 + (log(10) / 20 * assumed.gain_rms_db) ^ 2 ...
           + 10 ^ (assumed.pattern_noise_db / 10);
eps2 = (1 - element_spread / n_elements) * variance;
loading = sqrt(eps2) * n_elements * 10 ^ (snr_top_db / 10);
if ~(isfinite(loading) && loading >= 0)
    error('loading_rule:NotFinite', 'The rule gives L = %g: check the assumed errors.', loading);
end
end
