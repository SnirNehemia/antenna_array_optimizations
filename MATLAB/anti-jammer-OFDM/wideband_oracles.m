function [one_weight, per_subcarrier] = wideband_oracles(scenario, step_index, array, ofdm)
% ══════════════════════════════════════════════════════════════════
% WIDEBAND_ORACLES
% The two ceilings that answer "do we have to change the algorithm?"
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [one_weight, per_subcarrier] = WIDEBAND_ORACLES(scenario, step_index, ...
%                                                   array, ofdm)
%
%   Both are told the truth, so neither is deliverable; they are yardsticks.
%
%   ONE WEIGHT -- the best the CURRENT receiver structure (one complex weight
%   per element, applied in the time domain) can do. MVDR on the TRUE wideband
%   interference covariance,
%
%       R = sum_lines J_l e_j(f_l) e_j(f_l)'  +  N I ,    w = R \ e_s(f0)
%
%   A wideband jammer is many lines, so R has more than one large eigenvalue
%   and the array spends several degrees of freedom on what is geometrically
%   one jammer. If this ceiling is close to the per-subcarrier one, the
%   current algorithm structure is enough and only the metrics change.
%
%   PER SUBCARRIER -- the best ANY linear spatial receiver can do: a separate
%   MVDR in every FFT bin (space-frequency adaptive processing), each against
%   only the jammer lines in that bin. The GAP between the two is exactly what
%   an algorithm change could buy, and nothing more.
%
%   Inputs:
%       scenario   : struct from make_ofdm_scenario. TRUTH.
%       step_index : 1-based step.
%       array      : struct from make_array + add_wideband_geometry.
%       ofdm       : struct from wifi_numerology.
%
%   Outputs:
%       one_weight     : (n_elements x 1) weights.
%       per_subcarrier : (n_elements x 52) weights, one column per used bin.

n_elements = array.n_elements;
n_used     = numel(ofdm.used_bins);
bin_hz     = ofdm.used_bins(:).' * ofdm.subcarrier_spacing_hz;

signal_centre   = wideband_steering(array, scenario.signal_theta_deg, scenario.signal_phi_deg, 0);
signal_per_bin  = wideband_steering(array, scenario.signal_theta_deg, scenario.signal_phi_deg, bin_hz);

covariance = scenario.noise_power * eye(n_elements);
per_bin_covariance = repmat(covariance, 1, 1, n_used);

if scenario.jammer_on(step_index)
    lines = wideband_steering(array, scenario.jammer_theta_deg(step_index), ...
                              scenario.jammer_phi_deg(step_index), scenario.jammer_line_hz);
    line_power = scenario.jammer_line_power;
    covariance = covariance + (lines .* line_power) * lines';

    line_bin = round(scenario.jammer_line_hz / ofdm.subcarrier_spacing_hz);
    for k = 1:n_used
        in_bin = line_bin == ofdm.used_bins(k);
        if any(in_bin)
            % Per-bin density: a line of power p is 64 * p within its bin.
            per_bin_covariance(:, :, k) = per_bin_covariance(:, :, k) + ...
                ofdm.fft_size * (lines(:, in_bin) .* line_power(in_bin)) * lines(:, in_bin)';
        end
    end
end

one_weight = covariance \ signal_centre;
one_weight = one_weight / conj(signal_centre' * one_weight);

per_subcarrier = zeros(n_elements, n_used);
for k = 1:n_used
    w = per_bin_covariance(:, :, k) \ signal_per_bin(:, k);
    per_subcarrier(:, k) = w / conj(signal_per_bin(:, k)' * w);
end
end
