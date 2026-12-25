function picture = spectrogram_db(samples, sample_rate_hz, detail, range)
% ══════════════════════════════════════════════════════════════════
% SPECTROGRAM_DB
% Power over time and frequency, in dB over the receiver noise.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   picture = SPECTROGRAM_DB(samples, sample_rate_hz, detail[, range])
%
%   Short FFTs of Hann-windowed stretches, scaled so that white noise of
%   power 1 averages 0 dB in every cell. A steady tone of power P stands
%   10 log10(W / 1.5) above P: 13 dB with the short window (W = 32 samples),
%   16 dB with the long one (W = 64).
%     'fine'   : 32-sample windows, one every 4 samples: for one packet,
%                where a chirp's sweeps show one by one.
%     'coarse' : 64-sample windows, one every 16, averaged to at most
%                MAX_COLUMNS columns: for a whole run.
%
%   Inputs:
%       samples        : (1 x N) complex, noise power 1.
%       sample_rate_hz : Units: Hz.
%       detail         : 'fine' | 'coarse'.
%       range          : [first, last] samples to show, the windows at its ends
%                        reaching into the samples around it; default all.
%
%   Outputs:
%       picture : struct with fields db (N_FFT x n_columns), time_us (1 x n_columns)
%                 the columns' centres from the first sample, frequency_mhz
%                 (1 x N_FFT) from the carrier.

N_FFT = 64;
MAX_COLUMNS = 900;
FLOOR = 1e-3;                                 % -30 dB: an empty cell is not -Inf
if strcmp(detail, 'fine')
    n_window = 32;
    hop = 4;
elseif strcmp(detail, 'coarse')
    n_window = 64;
    hop = 16;
else
    error('spectrogram_db:Detail', 'detail must be ''fine'' or ''coarse''; got ''%s''.', detail);
end
if nargin < 4
    range = [1, numel(samples)];
end
reach = range(1) - n_window / 2:range(2) + n_window / 2;    % columns centred on the range's first to last sample
inside = reach >= 1 & reach <= numel(samples);
stretch = zeros(1, numel(reach), 'like', samples);
stretch(inside) = samples(reach(inside));
samples = stretch;
starts = 1:hop:numel(samples) - n_window + 1;
group = 1;
if strcmp(detail, 'coarse')
    group = ceil(numel(starts) / MAX_COLUMNS);
end
n_columns = floor(numel(starts) / group);
window = 0.5 - 0.5 * cos(2 * pi * ((0:n_window - 1).' + 0.5) / n_window);   % Hann
offsets = (0:n_window - 1).';
BLOCK = 100;                                  % columns at a time: a long run would not fit in memory at once
power = zeros(N_FFT, n_columns);
for first = 1:BLOCK:n_columns
    columns = first:min(first + BLOCK - 1, n_columns);
    mine = starts((columns(1) - 1) * group + 1:columns(end) * group);
    cells = abs(fft(samples(offsets + mine) .* window, N_FFT, 1)) .^ 2 / sum(window .^ 2);
    power(:, columns) = reshape(mean(reshape(cells, N_FFT, group, []), 2), N_FFT, []);
end
centres = reshape(starts(1:n_columns * group), group, []);
half = N_FFT / 2;
picture = struct('db', 10 * log10(power([half + 1:N_FFT, 1:half], :) + FLOOR), ...
    'time_us', (mean(centres, 1) - 1) / sample_rate_hz * 1e6, ...
    'frequency_mhz', (-half:half - 1) * sample_rate_hz / N_FFT / 1e6);
end
