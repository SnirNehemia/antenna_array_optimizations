function mask = jammer_gate_mask(scenario, step_index, ofdm)
% ══════════════════════════════════════════════════════════════════
% JAMMER_GATE_MASK
% Which samples of one packet a pulsed jammer is transmitting on. [C3]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   mask = JAMMER_GATE_MASK(scenario, step_index, ofdm)
%
%   A jammer whose pulses are SHORTER than a packet cannot be described by the
%   per-packet jammer_on flag. scenario.jammer_gate (make_pulsed_scenario)
%   describes it instead, on the absolute sample clock that runs across
%   packets back to back:
%
%       s = (step_index - 1) * packet_length + n,   n = 0 .. packet_length - 1
%       on(s) = mod(s - offset_samples, period_samples) < pulse_samples
%
%   so a pulse that straddles two packets is split between them, and the
%   pulse train keeps its phase from one packet to the next.
%
%   The mask is the same for the simulator (simulate_ofdm_packet) and the
%   scorer (predict_gated_cw_mer_db): one definition, no way to disagree.
%   Without a jammer_gate field (every scenario before [C3]) it is all ones,
%   so the jammer is on for the whole packet whenever jammer_on says so.
%
%   SEES THE TRUTH: simulator and scorers only.
%
%   Inputs:
%       scenario   : struct from make_ofdm_scenario / make_pulsed_scenario. TRUTH.
%       step_index : 1-based step (one packet per step).
%       ofdm       : struct from wifi_numerology.
%
%   Outputs:
%       mask : (1 x packet_length) logical, jammer transmitting. All false
%              when jammer_on(step_index) is false.

n_samples = ofdm.packet_length;

if ~scenario.jammer_on(step_index)
    mask = false(1, n_samples);
    return
end
if ~isfield(scenario, 'jammer_gate') || isempty(scenario.jammer_gate)
    mask = true(1, n_samples);
    return
end

gate = scenario.jammer_gate;
absolute = (step_index - 1) * n_samples + (0:n_samples - 1);
mask = mod(absolute - gate.offset_samples, gate.period_samples) < gate.pulse_samples;
end
