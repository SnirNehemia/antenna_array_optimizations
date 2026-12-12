function symbols = qam_map(bits, modulation_order)
% ══════════════════════════════════════════════════════════════════
% QAM_MAP
% Gray-coded square QAM, unit average power. No toolbox.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   symbols = QAM_MAP(bits, modulation_order)
%
%   Half the bits of each symbol pick the in-phase level, half the quadrature
%   level, each Gray-coded on its own axis (as in 802.11). Levels are the odd
%   integers -(L-1)..(L-1), L = sqrt(M), scaled to unit average power.
%   The exact inverse is qam_demap.
%
%   Inputs:
%       bits             : (n_bits x 1) of 0/1, n_bits a multiple of log2(M).
%       modulation_order : M, 4 | 16 | 64.
%
%   Outputs:
%       symbols : (n_bits/log2(M) x 1) complex. Units: unit average power.

bits_per_axis = log2(modulation_order) / 2;
n_levels      = 2 ^ bits_per_axis;
grouped       = reshape(bits(:), 2 * bits_per_axis, []).';     % one row per symbol

in_phase   = gray_bits_to_level(grouped(:, 1:bits_per_axis), n_levels);
quadrature = gray_bits_to_level(grouped(:, bits_per_axis + 1:end), n_levels);

% Mean of level^2 over the odd integers is (L^2 - 1)/3 per axis.
symbols = (in_phase + 1i * quadrature) / sqrt(2 * (n_levels ^ 2 - 1) / 3);
end


% ────────────────────────── HELPERS ───────────────────────────────

function level = gray_bits_to_level(gray_bits, n_levels)
% Gray bits (MSB first) -> binary index -> odd-integer level.
binary = gray_bits;
for b = 2:size(gray_bits, 2)
    binary(:, b) = xor(binary(:, b - 1), gray_bits(:, b));
end
index = binary * (2 .^ (size(binary, 2) - 1:-1:0)).';
level = 2 * index - (n_levels - 1);
end
