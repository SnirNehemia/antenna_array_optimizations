function values = range_values(low, high, mode, amount)
% ══════════════════════════════════════════════════════════════════
% RANGE_VALUES
% A sweep list from a range: from min to max by a step, or in a number
% of evenly spaced points (both ends included).
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (GUI)
% ══════════════════════════════════════════════════════════════════
%
%   values = RANGE_VALUES(low, high, 'step', step)
%   values = RANGE_VALUES(low, high, 'points', n)
%
%   Inputs:
%       low, high : the first and the last value, low <= high. Units: dB.
%       mode      : 'step'   - amount is the spacing (> 0); the list stops
%                              at the last value not above high;
%                   'points' - amount is how many values (a whole number,
%                              1 only when low equals high).
%       amount    : the step (dB) or the number of points.
%
%   Outputs:
%       values : row vector, rounded to 1e-6 (no 0.30000000000000004).
%
%   At most MAX_POINTS values: each one is a row or a column of the maps,
%   and a mistyped step must not start a sweep of thousands of cells.

MAX_POINTS = 50;
if ~(isnumeric(low) && isnumeric(high) && isscalar(low) && isscalar(high) && isfinite(low) && isfinite(high))
    error('range_values:Ends', 'The min and the max must be numbers.');
end
if high < low
    error('range_values:Order', 'The max (%g) is below the min (%g).', high, low);
end
switch mode
    case 'step'
        if ~(isnumeric(amount) && isscalar(amount) && isfinite(amount) && amount > 0)
            error('range_values:Step', 'The step must be a positive number.');
        end
        n = floor((high - low) / amount + 1e-9) + 1;
    case 'points'
        if ~(isnumeric(amount) && isscalar(amount) && isfinite(amount) && amount >= 1 && amount == round(amount))
            error('range_values:Points', 'The number of points must be a whole number, 1 or more.');
        end
        if amount == 1 && high ~= low
            error('range_values:One', 'One point needs the min equal to the max: ask for 2 or more.');
        end
        n = amount;
    otherwise
        error('range_values:Mode', 'The mode is ''step'' or ''points'', not ''%s''.', mode);
end
if n > MAX_POINTS
    error('range_values:Many', 'That makes %d values; at most %d (each is a row or a column of the maps).', ...
          n, MAX_POINTS);
end
if strcmp(mode, 'step')
    values = low + (0:n - 1) * amount;
elseif n == 1
    values = low;
else
    values = linspace(low, high, n);
end
values = round(values * 1e6) / 1e6;
end
