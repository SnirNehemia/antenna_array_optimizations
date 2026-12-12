function bits = qam_demap(symbols, modulation_order)
% ══════════════════════════════════════════════════════════════════
% QAM_DEMAP
% Hard-decision inverse of qam_map.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   bits = QAM_DEMAP(symbols, modulation_order)
%
%   Nearest level on each axis, then binary -> Gray. Uncoded: no soft
%   information, no Viterbi, so the bit error rate it yields is the raw channel
%   BER, the honest input to whatever code the link runs.
%
%   Inputs:
%       symbols          : (n x 1) complex equalised symbols, unit power scale.
%       modulation_order : M, 4 | 16 | 64.
%
%   Outputs:
%       bits : (n * log2(M) x 1) of 0/1, in qam_map's order.

bits_per_axis = log2(modulation_order) / 2;
n_levels      = 2 ^ bits_per_axis;
scaled        = symbols(:) * sqrt(2 * (n_levels ^ 2 - 1) / 3);

in_phase_bits   = level_to_gray_bits(real(scaled), n_levels, bits_per_axis);
quadrature_bits = level_to_gray_bits(imag(scaled), n_levels, bits_per_axis);

bits = reshape([in_phase_bits, quadrature_bits].', [], 1);
end


% ────────────────────────── HELPERS ───────────────────────────────

function gray_bits = level_to_gray_bits(value, n_levels, bits_per_axis)
% Nearest odd-integer level -> binary index -> Gray bits (MSB first).
index  = round((value + (n_levels - 1)) / 2);
index  = min(max(index, 0), n_levels - 1);
binary = zeros(numel(index), bits_per_axis);
for b = 1:bits_per_axis
    binary(:, b) = bitget(index, bits_per_axis - b + 1);
end
gray_bits = binary;
gray_bits(:, 2:end) = xor(binary(:, 1:end - 1), binary(:, 2:end));
end
