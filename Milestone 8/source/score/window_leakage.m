function leak = window_leakage(delta, first, last, n_fft)
% ══════════════════════════════════════════════════════════════════
% WINDOW_LEAKAGE
% A spectral line's leakage into an FFT bin when it is on for part of the
% window: the closed form of a geometric sum.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   leak = WINDOW_LEAKAGE(delta, first, last, n_fft)
%
%       leak = sum_{n=first}^{last} exp(i 2 pi n delta / n_fft)
%            = exp(i pi delta (first + last) / n_fft)
%              sin(pi delta L / n_fft) / sin(pi delta / n_fft),  L = last - first + 1
%   and L where delta = 0 (the line on the bin). |delta| < n_fft: a line and
%   a bin inside the band.
%
%   Inputs:
%       delta : (any shape) the line's offset from the bin. Units: bins.
%       first : the first sample the line is on (0-based, in the window).
%       last  : the last one. first <= last < n_fft.
%       n_fft : the window's length. Units: samples.
%
%   Outputs:
%       leak : the shape of delta, complex.

ON_BIN = 1e-12;                       % |delta| below this: the line sits on the bin

run_length = last - first + 1;
denominator = sin(pi * delta / n_fft);
ratio = sin(pi * delta * run_length / n_fft) ./ denominator;
ratio(abs(delta) < ON_BIN) = run_length;
leak = exp(1i * pi * delta * (first + last) / n_fft) .* ratio;
end
