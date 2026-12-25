function [ends, detail] = detect_packet_ends(power, params)
% ══════════════════════════════════════════════════════════════════
% DETECT_PACKET_ENDS
% [SYNC] Where packets end, from a beamformer's output power alone: the
% starts of the drops that last at least the link's minimum idle time.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   [ends, detail] = DETECT_PACKET_ENDS(power, params)
%
%   1. Smooth the power over smooth_samples and split it, in dB, into a low
%      and a high level (two-means). Closer than min_contrast_db: no packets
%      can be told from the noise, nothing is returned.
%   2. A drop is a run below the levels' midpoint, min_idle_samples long but
%      for the smoothing's edges. One already under way when the stretch
%      starts, or not yet long enough when it ends, is not returned.
%   3. Its start is refined to a sample: the change point that makes the
%      powers on either side likeliest, for complex Gaussian samples of the
%      two levels.
%   It uses the output and the configured idle time: no packet length, no
%   preamble, no protocol.
%
%   Inputs:
%       power  : (1 x n) |w' x|^2.
%       params : struct with fields min_idle_samples, smooth_samples, min_contrast_db.
%
%   Outputs:
%       ends   : (1 x m) the last sample of each packet found, 1-based.
%       detail : struct with fields contrast_db, threshold.

W = params.smooth_samples;
n = numel(power);
total = [0, cumsum(power)];
smooth = (total(W + 1:end) - total(1:end - W)) / W;          % smooth(i): samples i .. i + W - 1
smooth_db = 10 * log10(smooth);
levels = [min(smooth_db), max(smooth_db)];
for iteration = 1:50
    is_low = smooth_db < mean(levels);
    if ~any(is_low) || all(is_low)
        break
    end
    updated = [mean(smooth_db(is_low)), mean(smooth_db(~is_low))];
    if max(abs(updated - levels)) < 1e-6
        break
    end
    levels = updated;
end
detail = struct('contrast_db', diff(levels), 'threshold', 10 ^ (mean(levels) / 10));
ends = zeros(1, 0);
if diff(levels) < params.min_contrast_db
    return
end
low = smooth_db < mean(levels);
edges = diff([false, low, false]);
first = find(edges == 1);
last = find(edges == -1) - 1;
long_enough = last - first + 1 >= params.min_idle_samples - W & first > 1;
first = first(long_enough);
last = last(long_enough);
high_power = mean(smooth(~low));
for d = 1:numel(first)
    low_power = mean(smooth(first(d):last(d)));
    from = max(1, first(d) - W);
    to = min(n, first(d) + 2 * W);
    x = power(from:to);
    gain = (1 / low_power - 1 / high_power) * x - log(high_power / low_power);   % log-likelihood, high minus low
    [~, best] = max(cumsum(gain));
    ends(end + 1) = from + best - 1; %#ok<AGROW>
end
end
