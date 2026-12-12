function sinr_db = subcarrier_sinr_db(weights, scenario, step_index, array, ofdm)
% ══════════════════════════════════════════════════════════════════
% SUBCARRIER_SINR_DB
% output_sinr_db, once per subcarrier.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   sinr_db = SUBCARRIER_SINR_DB(weights, scenario, step_index, array, ofdm)
%
%   The antijam_clear scorer evaluates one frequency. After the receiver's FFT
%   each subcarrier is its own channel with its own SINR, so the score becomes
%   a curve across the band:
%
%       SINR_k = S |w_k' e_s(f_k)|^2 / ( sum_{lines in bin k} J_l |w_k' e_j(f_l)|^2
%                                        + N ||w_k||^2 )
%
%   with every power scaled to a per-bin density (a white process of sample
%   power P has power P in each of the 64 bins): S = signal_power * 64/52, a
%   jammer line of power p contributes 64 * p to the bin it falls in, N =
%   noise_power. A jammer line is counted only in its own bin -- FFT leakage of
%   a tone between bins is NOT modelled here (the demodulator measures it).
%
%   PATTERN-LEVEL, as in antijam_clear: true directions and powers, no
%   estimation noise of its own. It SEES THE TRUTH -- scoring only.
%
%   Inputs:
%       weights    : (n_elements x 1) one weight set for the whole band, or
%                    (n_elements x 52) one per used subcarrier.
%       scenario   : struct from make_ofdm_scenario. TRUTH.
%       step_index : 1-based step.
%       array      : struct from make_array + add_wideband_geometry.
%       ofdm       : struct from wifi_numerology.
%
%   Outputs:
%       sinr_db : (52 x 1) SINR per used subcarrier, in used_bins order. Units: dB.

n_used  = numel(ofdm.used_bins);
bin_hz  = ofdm.used_bins(:).' * ofdm.subcarrier_spacing_hz;
if size(weights, 2) == 1
    weights = repmat(weights, 1, n_used);
end

signal_steering = wideband_steering(array, scenario.signal_theta_deg, ...
                                    scenario.signal_phi_deg, bin_hz);
signal_density  = scenario.signal_power * ofdm.fft_size / n_used;

signal_power = signal_density * abs(sum(conj(weights) .* signal_steering, 1)) .^ 2;
noise_power  = scenario.noise_power * sum(abs(weights) .^ 2, 1);
jammer_power = zeros(1, n_used);

if scenario.jammer_on(step_index)
    [line_steering, line_bin] = jammer_lines_by_bin(scenario, step_index, array, ofdm);
    for k = 1:n_used
        in_bin = line_bin == ofdm.used_bins(k);
        if any(in_bin)
            gains = abs(weights(:, k)' * line_steering(:, in_bin)) .^ 2;
            jammer_power(k) = ofdm.fft_size * sum(scenario.jammer_line_power(in_bin) .* gains);
        end
    end
end

sinr_db = 10 * log10(signal_power ./ (jammer_power + noise_power)).';
end


% ────────────────────────── HELPERS ───────────────────────────────

function [line_steering, line_bin] = jammer_lines_by_bin(scenario, step_index, array, ofdm)
% Steering vector of every jammer line, and the subcarrier each falls in.
line_steering = wideband_steering(array, scenario.jammer_theta_deg(step_index), ...
                                  scenario.jammer_phi_deg(step_index), scenario.jammer_line_hz);
line_bin = round(scenario.jammer_line_hz / ofdm.subcarrier_spacing_hz);
end
