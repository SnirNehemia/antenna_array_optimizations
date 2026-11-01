function [data_equalised, channel] = ofdm_demodulate(output_samples, ofdm, known_channel)
% ══════════════════════════════════════════════════════════════════
% OFDM_DEMODULATE
% A Wi-Fi receiver after the beamformer: FFT, LTF channel estimate, equalise.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [data_equalised, channel] = OFDM_DEMODULATE(output_samples, ofdm)
%   [data_equalised, channel] = OFDM_DEMODULATE(output_samples, ofdm, known_channel)
%
%   The beamformer output y = w' * x is a single stream whose effective channel
%   on subcarrier k is g_k = w' * e_s(f_k) -- frequency-selective, because the
%   weights were chosen at one frequency and the steering vector rotates across
%   the band. A Wi-Fi receiver does not care: it measures g_k from the two
%   known LTF symbols at the start of the packet (averaged) and divides it out.
%
%   It measures g_k ONCE PER PACKET. That is the hook for the stale-equaliser
%   metric: if the weights changed after the LTF, every subcarrier would be
%   divided by the wrong g_k. Here weights are fixed for a whole packet, so the
%   metric is reported separately (see run_ofdm_closed_loop) rather than
%   simulated.
%
%   Timing and frequency are assumed perfectly synchronised.
%
%   IDEAL-CHANNEL MODE. Given known_channel, the LTF is ignored and the data
%   are divided by the true channel instead. The error left is then purely
%   what the beamformer let through (noise, jammer residue, tone leakage),
%   without the receiver's own estimation error on top -- the number the
%   analytic prediction (predict_cw_mer_db) describes.
%
%   Inputs:
%       output_samples : (1 x packet_length) beamformer output.
%       ofdm           : struct from wifi_numerology.
%       known_channel  : optional (52 x 1) true channel on the used
%                        subcarriers, sqrt(signal_power) * w' e_s(f_k).
%
%   Outputs:
%       data_equalised : (48 x n_data_symbols) equalised data-subcarrier values,
%                        on the transmit symbols' scale.
%       channel        : (52 x 1) channel used to equalise: the LTF estimate,
%                        or known_channel when given.

n_fft     = ofdm.fft_size;
n_symbols = ofdm.n_ltf_symbols + ofdm.n_data_symbols;

symbols  = reshape(output_samples(:), ofdm.symbol_length, n_symbols);
spectrum = fft(symbols(ofdm.cp_length + 1:end, :)) * sqrt(numel(ofdm.used_bins)) / n_fft;
used     = spectrum(mod(ofdm.used_bins, n_fft) + 1, :);              % (52 x n_symbols)

% ── channel from the LTF ──
if nargin >= 3
    channel = known_channel(:);
else
    ltf_received = used(:, 1:ofdm.n_ltf_symbols);
    channel      = mean(ltf_received, 2) ./ ofdm.ltf_values;
end

% ── equalise the data symbols ──
data_used      = used(:, ofdm.n_ltf_symbols + 1:end) ./ channel;
[~, data_rows] = ismember(ofdm.data_bins, ofdm.used_bins);
data_equalised = data_used(data_rows, :);
end
