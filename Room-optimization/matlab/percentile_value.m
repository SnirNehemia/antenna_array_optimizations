function value = percentile_value(samples, percent)
% ══════════════════════════════════════════════════════════════════
% PERCENTILE_VALUE
% Empirical percentile without the Statistics Toolbox.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   value = PERCENTILE_VALUE(samples, percent)
%
%   Linear interpolation between order statistics at rank
%   1 + (n - 1) * percent / 100, numpy's default ("linear") convention.
%   Base MATLAB only: prctile needs the Statistics Toolbox, which this
%   project does not use (Optimization Toolbox only).
%
%   Inputs:
%       samples : vector of finite values.
%       percent : percentile, 0..100. Units: percent.
%
%   Outputs:
%       value : the percentile, in the samples' units.

sorted = sort(samples(:));
n_samples = numel(sorted);
rank = 1 + (n_samples - 1) * percent / 100;
low = floor(rank);
high = min(low + 1, n_samples);
fraction = rank - low;
value = (1 - fraction) * sorted(low) + fraction * sorted(high);
end
