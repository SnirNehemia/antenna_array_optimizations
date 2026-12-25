function result = score_packet(weights, scorer, packet_mask, jammer_samples)
% ══════════════════════════════════════════════════════════════════
% SCORE_PACKET
% One packet's MER, output SINR and rate, for one or more weight vectors.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   result = SCORE_PACKET(weights, scorer, packet_mask)
%   result = SCORE_PACKET(weights, scorer, packet_mask, jammer_samples)     % a chirp
%
%   Per cell c (data subcarrier x data symbol) the error-to-signal ratio
%   r_c = (noise + jammer) / signal (score_prepare). Then
%       MER  = -10 log10( mean_c r_c )                (what an EVM meter reads)
%       SINR = 10 log10( 2^(mean_c log2(1 + 1/r_c)) - 1 )
%   SINR is the capacity-equivalent: the flat SINR with the same Shannon
%   rate as the cells. They differ when the cells differ: a CW tone that
%   ruins a few subcarriers lowers the MER (the mean of r) much more than
%   the SINR. The rate is rate_table(MER) with the link's table.
%
%   A packet the jammer misses entirely (no on-sample) is scored without it.
%
%   Inputs:
%       weights     : (n_el x M) complex, M weight vectors scored together.
%       scorer      : struct from score_prepare.
%       packet_mask : (1 x packet_length) logical, the jammer transmitting.
%       jammer_samples : a chirp's (n_el x packet_length) samples at the
%                     elements (link.packet_jammer); [] or absent for a jammer
%                     made of steady lines.
%
%   Outputs:
%       result : struct with fields mer_db, sinr_db, rate_mbps (each 1 x M).

if ~islogical(packet_mask) || numel(packet_mask) ~= scorer.packet_length
    error('score_packet:Mask', 'packet_mask must be a logical of %d samples.', scorer.packet_length);
end
n_w = size(weights, 2);
n_k = scorer.n_bins;
signal = scorer.signal_scale * abs(weights' * scorer.signal_response) .^ 2;     % (M x 48)
noise = scorer.noise_power * sum(abs(weights) .^ 2, 1).';                        % (M x 1)
if ~any(packet_mask)
    ratio = noise ./ signal;                                                     % (M x 48)
    ratio = reshape(ratio.', n_k, 1, n_w);
elseif nargin > 3 && ~isempty(jammer_samples)
    output = weights' * jammer_samples;                                          % (M x P)
    ratio = zeros(n_k, size(scorer.window_index, 2), n_w);
    for m = 1:n_w
        row = output(m, :);
        spectrum = fft(row(scorer.window_index));                                % (N x n_data)
        jam = abs(spectrum(scorer.bin_rows, :)) .^ 2 / scorer.n_fft;             % (48 x n_data)
        ratio(:, :, m) = (noise(m) + jam) ./ signal(m, :).';
    end
else
    gain = scorer.line_power .* abs(scorer.jammer_response' * weights) .^ 2;     % (n_lines x M)
    if all(packet_mask)
        leakage = scorer.ungated;                                                % (1 x 48 n_lines)
    else
        gate = packet_mask(scorer.window_index);                                 % (N x n_data)
        leakage = gated_leakage(gate, scorer);                                   % (n_data x n_bins n_lines)
    end
    n_rows = size(leakage, 1);
    jam = reshape(leakage, n_rows * n_k, scorer.n_lines) * gain / scorer.n_fft;  % (n_rows 48 x M)
    jam = reshape(jam, n_rows, n_k, n_w);
    ratio = (reshape(noise, 1, 1, n_w) + jam) ./ reshape(signal.', 1, n_k, n_w);
    ratio = permute(ratio, [2, 1, 3]);                                           % (48 x n_rows x M)
end
cells = reshape(ratio, [], n_w);
mer = -10 * log10(mean(cells, 1));
sinr = 10 * log10(2 .^ mean(log2(1 + 1 ./ cells), 1) - 1);
if ~all(isfinite(mer)) || ~all(isfinite(sinr))
    error('score_packet:NonFinite', 'Non-finite MER or SINR.');
end
result = struct('mer_db', mer, 'sinr_db', sinr, 'rate_mbps', rate_table(mer, scorer.rate_table));
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function leakage = gated_leakage(gate, scorer)
% |D|^2 per data symbol: the leakage of the on-runs of the jammer inside
% each FFT window (score_prepare, closed form). A window the jammer fills
% is the ungated leakage; one it misses leaks nothing.
n_rows = size(gate, 2);
leakage = zeros(n_rows, numel(scorer.delta));
for w = 1:n_rows
    on = gate(:, w);
    if ~any(on)
        continue
    end
    if all(on)
        leakage(w, :) = scorer.ungated;
        continue
    end
    edges = diff([false; on; false]);
    first = find(edges == 1) - 1;                    % 0-based sample of each run
    last = find(edges == -1) - 2;
    sum_runs = zeros(1, numel(scorer.delta));
    for r = 1:numel(first)
        sum_runs = sum_runs + window_leakage(scorer.delta, first(r), last(r), scorer.n_fft);
    end
    leakage(w, :) = abs(sum_runs) .^ 2;
end
end
