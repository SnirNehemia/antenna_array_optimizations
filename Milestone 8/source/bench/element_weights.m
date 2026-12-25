function [amplitude_db, phase_deg] = element_weights(weights)
% ══════════════════════════════════════════════════════════════════
% ELEMENT_WEIGHTS
% What each element is set to: the amplitude and phase its received signal
% is multiplied by before the elements are summed.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [amplitude_db, phase_deg] = ELEMENT_WEIGHTS(weights)
%
%   The beamformer's output is y = w' x = sum_n conj(w_n) x_n, so element n
%   is multiplied by conj(w_n): its phase setting is MINUS the phase of w_n.
%   A common gain and phase on all elements changes nothing at the output, so
%   the amplitudes are given from the strongest element (0 dB) and the phases
%   from element 1 (0 deg).
%
%   Inputs:
%       weights : (n_el x ...) complex, one weight vector per column.
%
%   Outputs:
%       amplitude_db : the size of weights, <= 0. Units: dB.
%       phase_deg    : the size of weights, in [-180, 180), 0 at element 1.
%                      Units: degrees.

applied = conj(weights);
magnitude = abs(applied);
amplitude_db = 20 * log10(magnitude ./ max(magnitude, [], 1));
phase_deg = (angle(applied) - angle(applied(1, :, :, :))) * 180 / pi;
phase_deg = mod(phase_deg + 180, 360) - 180;
end
