function weights = best_element_weights(snapshots)
% ══════════════════════════════════════════════════════════════════
% BEST_ELEMENT_WEIGHTS
% Selection diversity: listen to the element that receives the most power.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   weights = BEST_ELEMENT_WEIGHTS(snapshots)
%
%   The cheapest use of several antennas: measure each element's received
%   power over the samples and switch to the strongest. It needs one receive
%   chain, not one per element, and no combining.
%
%   Inputs:
%       snapshots : (n_elements x n_snapshots) complex.
%
%   Outputs:
%       weights : (n_elements x 1), a unit vector on the chosen element.

received_power = mean(abs(snapshots) .^ 2, 2);
[~, chosen] = max(received_power);
weights = zeros(size(snapshots, 1), 1);
weights(chosen) = 1;
end
