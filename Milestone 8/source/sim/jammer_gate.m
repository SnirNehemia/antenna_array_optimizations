function on = jammer_gate(sample_index, gate)
% ══════════════════════════════════════════════════════════════════
% JAMMER_GATE
% Whether the jammer transmits at each absolute sample of the link's clock.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   on = JAMMER_GATE(sample_index, gate)
%
%   on(s) = [ T infinite, or mod(s - phase, T) < duty T ]  and  t_on <= s < t_off
%
%   with T = gate.period_samples (Inf: a continuous jammer). The pulse length
%   duty T is rounded to a whole number of samples when it is one to within
%   floating-point error (0.1 x 320), so float error cannot add or drop a
%   sample.
%
%   Inputs:
%       sample_index : absolute samples s = 0, 1, 2, ... (any shape).
%       gate         : struct with fields period_samples (Inf or > 0), duty
%                      (0, 1], phase_samples, window_samples [t_on, t_off]
%                      (t_off may be Inf). Units: samples.
%
%   Outputs:
%       on : logical, the shape of sample_index.

if isinf(gate.period_samples)
    on = true(size(sample_index));
else
    on_samples = gate.duty * gate.period_samples;
    if abs(on_samples - round(on_samples)) < 1e-9
        on_samples = round(on_samples);
    end
    on = mod(sample_index - gate.phase_samples, gate.period_samples) < on_samples;
end
on = on & sample_index >= gate.window_samples(1) & sample_index < gate.window_samples(2);
end
