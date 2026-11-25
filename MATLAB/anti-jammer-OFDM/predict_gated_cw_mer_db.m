function [mer_db, error_ratio] = predict_gated_cw_mer_db(weights, scenario, step_index, array, ofdm)
% ══════════════════════════════════════════════════════════════════
% PREDICT_GATED_CW_MER_DB
% predict_cw_mer_db for a CW jammer that may be on for only part of a
% packet. [C3]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [mer_db, error_ratio] = PREDICT_GATED_CW_MER_DB(weights, scenario, ...
%                                                   step_index, array, ofdm)
%
%   predict_cw_mer_db writes the jammer's leakage into subcarrier k as
%   J |c|^2 |D(nu - k)|^2 / 64, where D is the 64-point FFT of a tone that is
%   on for the whole FFT window. A gated tone is on for only part of some
%   windows, so its leakage into data symbol m is the FFT of the GATED tone
%   over that symbol's window:
%
%       L_m(k) = | sum_{n in window m} g(n) exp(j 2 pi (nu - k) n / 64) |^2
%
%   (g = jammer_gate_mask; with g = 1 this is exactly |D|^2). The error on
%   (m, k) is then  N ||w||^2 + J |c|^2 L_m(k) / 64 , and the MER is the
%   error-to-signal ratio averaged over every data symbol and data
%   subcarrier, as predict_cw_mer_db averages over subcarriers.
%
%   Like predict_cw_mer_db this is the IDEAL-CHANNEL MER (the beamformer's
%   effect alone): a pulse that hits the L-LTF also spoils a real receiver's
%   channel estimate, which this does not model. run_ofdm_closed_loop's
%   LTF-equalised error_power measures that.
%
%   Without a jammer_gate it returns predict_cw_mer_db's answer (to rounding),
%   which is the check that the two agree.
%
%   SEES THE TRUTH (directions, powers, gate): scoring only.
%
%   Inputs:
%       weights    : (n_elements x 1) beamformer weights.
%       scenario   : struct from make_ofdm_scenario / make_pulsed_scenario,
%                    jammer_type 'cw'. TRUTH.
%       step_index : 1-based step.
%       array      : struct from make_array + add_wideband_geometry.
%       ofdm       : struct from wifi_numerology.
%
%   Outputs:
%       mer_db      : MER over all data symbols and subcarriers. Units: dB.
%       error_ratio : mean error-to-signal power ratio (10^(-mer_db/10)),
%                     returned so callers can average over packets in power.

if ~strcmp(scenario.jammer_type, 'cw')
    error('predict_gated_cw_mer_db:NotCW', ...
        'This prediction is for a CW jammer; scenario has ''%s''.', scenario.jammer_type);
end

n_fft  = ofdm.fft_size;
n_used = numel(ofdm.used_bins);
bins   = ofdm.data_bins(:).';
bin_hz = bins * ofdm.subcarrier_spacing_hz;

signal_gain = abs(weights' * wideband_steering(array, scenario.signal_theta_deg, ...
                                               scenario.signal_phi_deg, bin_hz)) .^ 2;
signal_term = (n_fft / n_used) * scenario.signal_power * signal_gain;      % (1 x 48)
noise_term  = scenario.noise_power * sum(abs(weights) .^ 2);

mask = jammer_gate_mask(scenario, step_index, ofdm);
if ~any(mask)
    error_ratio = mean(noise_term ./ signal_term);
    mer_db = -10 * log10(error_ratio);
    return
end

tone_hz = scenario.jammer_spec_hz;
jammer_gain = abs(weights' * wideband_steering(array, scenario.jammer_theta_deg(step_index), ...
                                               scenario.jammer_phi_deg(step_index), tone_hz)) ^ 2;
nu = tone_hz / ofdm.subcarrier_spacing_hz;

% FFT windows of the data symbols (cyclic prefix removed), as ofdm_demodulate.
first_data = ofdm.n_ltf_symbols;                                            % symbols before data, 0-based
window_start = (first_data + (0:ofdm.n_data_symbols - 1)) * ofdm.symbol_length + ofdm.cp_length;
n = (0:n_fft - 1).';                                                        % (64 x 1)
gate = mask(window_start + n + 1);                                          % (64 x n_data)

% L_m(k): (n_data x 48). The phase of the sum does not matter, only its size.
phasor = exp(1i * 2 * pi * n * (nu - bins) / n_fft);                        % (64 x 48)
leakage = abs(double(gate).' * phasor) .^ 2;

jammer_term = scenario.jammer_power * jammer_gain * leakage / n_fft;        % (n_data x 48)
error_ratio = mean(mean((noise_term + jammer_term) ./ signal_term));
mer_db = -10 * log10(error_ratio);
end
