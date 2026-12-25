function score = chirp_score(weights, scorer, jammer_samples)
% ══════════════════════════════════════════════════════════════════
% CHIRP_SCORE
% [CHIRP] One packet's MER, output SINR and rate from the jammer's actual
% samples: the shipped score_packet for a jammer that is not a list of
% fixed lines.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   score = CHIRP_SCORE(weights, scorer, jammer_samples)
%
%   Signal and noise as score_packet. The jammer in subcarrier k of a data
%   symbol is the receiver's own FFT of the beamformed jammer over that
%   symbol's window, |FFT(w' J)|^2 / N, which is exact for any waveform.
%   For a CW tone it equals score_packet (test_chirp T2).
%
%   Inputs:
%       weights        : (n_el x M) complex.
%       scorer         : struct from the shipped score_prepare.
%       jammer_samples : (n_el x packet_length) the jammer alone at the elements.
%
%   Outputs:
%       score : struct with fields mer_db, sinr_db, rate_mbps (each 1 x M).

n_w = size(weights, 2);
signal = scorer.signal_scale * abs(weights' * scorer.signal_response) .^ 2;      % (M x n_bins)
noise = scorer.noise_power * sum(abs(weights) .^ 2, 1).';                         % (M x 1)
output = weights' * jammer_samples;                                               % (M x P)
mer = zeros(1, n_w);
sinr = zeros(1, n_w);
for m = 1:n_w
    row = output(m, :);
    spectrum = fft(row(scorer.window_index));                                     % (N x n_data)
    jam = abs(spectrum(scorer.bin_rows, :)) .^ 2 / scorer.n_fft;                  % (n_bins x n_data)
    cells = (noise(m) + jam) ./ signal(m, :).';
    mer(m) = -10 * log10(mean(cells(:)));
    sinr(m) = 10 * log10(2 ^ mean(log2(1 + 1 ./ cells(:))) - 1);
end
if ~all(isfinite([mer, sinr]))
    error('chirp_score:NonFinite', 'Non-finite MER or SINR.');
end
score = struct('mer_db', mer, 'sinr_db', sinr, 'rate_mbps', rate_table(mer, scorer.rate_table));
end
