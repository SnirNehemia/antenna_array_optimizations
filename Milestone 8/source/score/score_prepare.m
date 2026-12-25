function scorer = score_prepare(truth, link)
% ══════════════════════════════════════════════════════════════════
% SCORE_PREPARE
% Everything the scorer needs about one run that does not change from
% packet to packet, computed once.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   scorer = SCORE_PREPARE(truth, link)
%
%   THE SCORE IS ANALYTIC, from the weights and the truth, not measured on
%   the demodulated samples: per data subcarrier k of each data symbol
%   (Wi-Fi 20 MHz: N = 64, 52 used subcarriers),
%       signal  = (N / n_used) P_s |w' t_s(f_k)|^2
%       noise   = sigma^2 ||w||^2
%       jammer  = sum_lines P_line |w' t_j(f_line)|^2 |D(line, k)|^2 / N
%   D the line's leakage into subcarrier k through the receiver's N-sample
%   FFT window, with the jammer's gate inside that window: a pulse that
%   covers part of a window leaks into every subcarrier. N / n_used: the
%   OFDM signal's power sits in n_used of the N bins.
%
%   THE LEAKAGE IN CLOSED FORM. A line delta = nu - k bins from subcarrier k,
%   on for the samples a..b of the window (L = b - a + 1), leaks
%       D = sum_{n=a}^{b} exp(i 2 pi n delta / N)
%         = exp(i pi delta (a + b) / N) sin(pi delta L / N) / sin(pi delta / N)
%   (L at delta = 0); a gated window sums its on-runs. The memory is one
%   value per subcarrier and line, whatever the FFT size.
%
%   A CHIRP is not a list of steady lines: score_packet takes the jammer's own
%   samples in the packet instead, and its leakage into subcarrier k is the
%   receiver's FFT of the beamformed jammer over each data window.
%
%   Inputs:
%       truth : the hardware (hardware_build).
%       link  : struct from link_timeline (its scenario and numerology).
%
%   Outputs:
%       scorer : struct for score_packet.

scenario = link.scenario;
ofdm = link.ofdm;
n_fft = ofdm.fft_size;
bins = ofdm.data_bins(:).';
bin_hz = bins * ofdm.subcarrier_spacing_hz;
nu = scenario.jammer_line_hz(:) / ofdm.subcarrier_spacing_hz;            % (n_lines x 1)
n = (0:n_fft - 1).';
delta = reshape(nu.' - bins.', 1, []);                                   % (1 x n_bins n_lines), k fastest
window_start = (ofdm.n_ltf_symbols + (0:ofdm.n_data_symbols - 1)) * ofdm.symbol_length ...
               + ofdm.cp_length;                                         % 0-based

scorer = struct( ...
    'signal_response', band_steering(truth, scenario.signal_theta_deg, scenario.signal_phi_deg, bin_hz), ...
    'signal_scale', (n_fft / numel(ofdm.used_bins)) * scenario.signal_power, ...
    'noise_power', scenario.noise_power, ...
    'jammer_response', band_steering(truth, scenario.jammer_theta_deg, scenario.jammer_phi_deg, ...
                                     scenario.jammer_line_hz), ...
    'line_power', scenario.jammer_line_power(:), ...
    'n_lines', numel(nu), ...
    'n_bins', numel(bins), ...
    'n_fft', n_fft, ...
    'delta', delta, ...
    'ungated', abs(window_leakage(delta, 0, n_fft - 1, n_fft)) .^ 2, ...   % |D|^2, (1 x n_bins n_lines)
    'window_index', window_start + n + 1, ...                            % (N x n_data), 1-based
    'bin_rows', mod(bins(:), n_fft) + 1, ...                             % the bins' rows in an FFT
    'packet_length', ofdm.packet_length, ...
    'rate_table', link.rate_table);
end
