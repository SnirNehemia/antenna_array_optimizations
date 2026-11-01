function waveform = ofdm_modulate(bin_values, ofdm)
% ══════════════════════════════════════════════════════════════════
% OFDM_MODULATE
% Subcarrier values -> time samples with cyclic prefix.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   waveform = OFDM_MODULATE(bin_values, ofdm)
%
%   Places each column on the 52 used subcarriers, inverse-FFTs it, prepends
%   the last cp_length samples, and concatenates the symbols. Scaled so that
%   unit-power subcarrier values give UNIT MEAN SAMPLE POWER -- the convention
%   every power in the scenario is quoted in.
%
%   Inputs:
%       bin_values : (52 x n_symbols) complex, aligned with ofdm.used_bins.
%       ofdm       : struct from wifi_numerology.
%
%   Outputs:
%       waveform : (1 x n_symbols * symbol_length) complex time samples.

n_fft     = ofdm.fft_size;
n_symbols = size(bin_values, 2);

spectrum = zeros(n_fft, n_symbols);
spectrum(fft_index(ofdm.used_bins, n_fft), :) = bin_values;

% ifft divides by n_fft; mean |x|^2 is then n_used / n_fft^2 for unit bins.
symbols = ifft(spectrum) * n_fft / sqrt(numel(ofdm.used_bins));
symbols = [symbols(end - ofdm.cp_length + 1:end, :); symbols];
waveform = symbols(:).';
end


% ────────────────────────── HELPERS ───────────────────────────────

function index = fft_index(bins, n_fft)
% Signed subcarrier number -> 1-based FFT row (negative bins wrap to the top).
index = mod(bins, n_fft) + 1;
end
