function weights = plain_beam(signal_steering)
% ══════════════════════════════════════════════════════════════════
% PLAIN_BEAM
% The quiescent beam toward the signal: no nulling, the reference that
% shows what the jammer costs without mitigation.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   weights = PLAIN_BEAM(signal_steering)
%
%   w = e_s / (e_s' e_s): the matched filter, normalised so that w' e_s = 1
%   like every other weight in the bench.
%
%   Inputs:
%       signal_steering : (n_elements x 1) complex, the steering toward the signal.
%
%   Outputs:
%       weights : (n_elements x 1) complex.

signal_steering = signal_steering(:);
signal_power = real(signal_steering' * signal_steering);
if signal_power <= 0
    error('plain_beam:DeadDirection', ['The array receives nothing from the signal direction, ' ...
          'so no beam can be formed there. Check the signal direction against the patterns.']);
end
weights = signal_steering / signal_power;
end
