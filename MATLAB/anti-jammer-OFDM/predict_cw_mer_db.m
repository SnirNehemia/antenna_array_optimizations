function [mer_db, subcarrier_mer_db] = predict_cw_mer_db(weights, scenario, step_index, array, ofdm)
% ══════════════════════════════════════════════════════════════════
% PREDICT_CW_MER_DB
% MER under a CW jammer, from the beam pattern alone -- no simulation.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [mer_db, subcarrier_mer_db] = PREDICT_CW_MER_DB(weights, scenario, ...
%                                                   step_index, array, ofdm)
%
%   Everything a CW jammer does to an OFDM constellation follows from three
%   numbers per subcarrier, so the MER can be written down directly:
%
%       MER_k = (64/52) S |g_k|^2  /  ( N ||w||^2  +  J |c|^2 |D(nu - k)|^2 / 64 )
%
%     g_k = w' e_s(f_k)       the beam's gain to the signal on subcarrier k,
%     c   = w' e_j(f_tone)    the beam's gain to the jammer at its frequency,
%     D(x)= sin(pi x)/sin(pi x/64)   the 64-point FFT's response to a tone
%                             x subcarriers away (Dirichlet kernel), with
%     nu  = f_tone / 312.5 kHz       the tone's position in subcarriers.
%
%   READ IT AS: the beamformer sets |c|^2 (how deep the null is at the tone);
%   the FFT sets |D|^2 (how much of what is left leaks into each subcarrier).
%   A tone exactly ON a subcarrier (nu integer) has D = 0 everywhere else -- it
%   destroys one subcarrier and the rest stay orthogonal. A tone BETWEEN
%   subcarriers leaks into all of them, falling off as 1/(pi x)^2: 40% of its
%   power on each of the two nearest, 4.5% on the next pair, 0.1% ten away.
%   That leakage is why a CW jammer that misses every subcarrier can still
%   raise the EVM of the whole band.
%
%   This is the ideal-channel MER (true g_k used to equalise). The Wi-Fi
%   receiver's LTF estimate adds its own error on top; run_ofdm_closed_loop
%   measures both, and the ideal one must agree with this prediction.
%
%   SEES THE TRUTH (directions, powers): scoring only.
%
%   Inputs:
%       weights    : (n_elements x 1) beamformer weights.
%       scenario   : struct from make_ofdm_scenario, jammer_type 'cw'. TRUTH.
%       step_index : 1-based step.
%       array      : struct from make_array + add_wideband_geometry.
%       ofdm       : struct from wifi_numerology.
%
%   Outputs:
%       mer_db            : MER over all data subcarriers (error powers
%                           averaged, as 802.11 RMS EVM does). Units: dB.
%       subcarrier_mer_db : (48 x 1) per data subcarrier. Units: dB.

if ~strcmp(scenario.jammer_type, 'cw')
    error('predict_cw_mer_db:NotCW', ...
        'This prediction is for a CW jammer; scenario has ''%s''.', scenario.jammer_type);
end

n_fft  = ofdm.fft_size;
n_used = numel(ofdm.used_bins);
bins   = ofdm.data_bins(:).';
bin_hz = bins * ofdm.subcarrier_spacing_hz;

signal_gain = abs(weights' * wideband_steering(array, scenario.signal_theta_deg, ...
                                               scenario.signal_phi_deg, bin_hz)) .^ 2;
signal_term = (n_fft / n_used) * scenario.signal_power * signal_gain;
noise_term  = scenario.noise_power * sum(abs(weights) .^ 2);

jammer_term = zeros(size(bins));
if scenario.jammer_on(step_index)
    tone_hz = scenario.jammer_spec_hz;
    jammer_gain = abs(weights' * wideband_steering(array, scenario.jammer_theta_deg(step_index), ...
                                                   scenario.jammer_phi_deg(step_index), tone_hz)) ^ 2;
    offset = tone_hz / ofdm.subcarrier_spacing_hz - bins;
    jammer_term = scenario.jammer_power * jammer_gain * dirichlet_power(offset, n_fft) / n_fft;
end

per_subcarrier = signal_term ./ (noise_term + jammer_term);
subcarrier_mer_db = 10 * log10(per_subcarrier(:));
mer_db = -10 * log10(mean(1 ./ per_subcarrier));
end


% ────────────────────────── HELPERS ───────────────────────────────

function power = dirichlet_power(offset, n_fft)
% |sin(pi x) / sin(pi x / n)|^2, with its limit n^2 at x = 0 (mod n).
power = (sin(pi * offset) ./ sin(pi * offset / n_fft)) .^ 2;
on_bin = abs(sin(pi * offset / n_fft)) < 1e-12;
power(on_bin) = n_fft ^ 2;
end
