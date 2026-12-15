function step_scenario = scenario_at_step(scenario, step_index)
% ══════════════════════════════════════════════════════════════════
% SCENARIO_AT_STEP
% The scenario a step-level function must see when the jammer's power
% changes with time (make_hop_scenario). [C4]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   step_scenario = SCENARIO_AT_STEP(scenario, step_index)
%
%   simulate_ofdm_packet, wideband_oracles and predict_gated_cw_mer_db read
%   one scalar jammer_power (and jammer_line_power). A hop scenario carries
%   one per step in jammer_power_step; this copies that step's value into
%   both. A scenario without jammer_power_step is returned unchanged. The
%   random stream is a handle, so the copy draws from the same stream.
%
%   Inputs:
%       scenario   : from make_hop_scenario (or any OFDM scenario). TRUTH.
%       step_index : step. Units: packets.
%
%   Outputs:
%       step_scenario : scenario with jammer_power / jammer_line_power set.

step_scenario = scenario;
if ~isfield(scenario, 'jammer_power_step')
    return
end
power = scenario.jammer_power_step(step_index);
step_scenario.jammer_line_power = scenario.jammer_line_power * (power / scenario.jammer_power);
step_scenario.jammer_power = power;
end
