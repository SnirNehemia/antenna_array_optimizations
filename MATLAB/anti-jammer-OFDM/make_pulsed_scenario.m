function scenario = make_pulsed_scenario(base_scenario, spec, ofdm, forgetting_lambda)
% ══════════════════════════════════════════════════════════════════
% MAKE_PULSED_SCENARIO
% When the jammer transmits: switch-on, packet-long pulses, or pulses
% shorter than a packet. [C3]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   scenario = MAKE_PULSED_SCENARIO(base_scenario, spec, ofdm, forgetting_lambda)
%
%   Takes a STEADY CW scenario (make_scenario 'steady' + make_ofdm_scenario):
%   its geometry, powers, tone and guards stay as they are. Only the time
%   behaviour is replaced. One step is one Wi-Fi packet.
%
%   KINDS (spec.kind)
%     'steady'       : unchanged; scored from step pre_steps + 1.
%     'onset'        : off for pre_steps, on for on_steps, off for post_steps.
%                      The response to a jammer appearing, then leaving.
%     'packet_pulse' : off for pre_steps, then n_cycles periods of on_packets
%                      on, (period - on_packets) off, period = on_packets/duty.
%                      Pulses LONGER than a packet, on the per-packet jammer_on.
%     'sample_pulse' : a train of pulse_samples-long pulses, period
%                      pulse_samples/duty, on a sample clock continuous across
%                      packets (jammer_gate_mask). Pulses SHORTER than a packet.
%                      jammer_on is true throughout; the gate does the rest.
%
%   RUN LENGTH IS DERIVED (trap 2). pre_steps must cover three covariance
%   horizons (the classifier's whole window), and a pulsed run must hold
%   at least MIN_CYCLES periods so every per-pulse statistic has that many
%   samples. The caller derives post_steps for 'onset' from the predicted
%   null-hold time; it must be at least three horizons.
%
%   SCORING MASKS (returned, truth, for scorers only):
%     score_on  : steps on which the jammer transmits and that are scored --
%                 cycles 2..n for packet pulses (cycle 1 is a cold start),
%                 every step after pre_steps for steady and sample pulses
%                 that the gate touches.
%     score_off : silent steps scored for the cost of a held null (cycles
%                 2..n of packet pulses; the post segment of an onset).
%     pulse_index : (n_steps x 1) which pulse a step belongs to, 0 if none.
%
%   Inputs:
%       base_scenario     : steady CW scenario. TRUTH.
%       spec              : struct, fields by kind:
%           kind            : as above.
%           pre_steps       : all kinds. Units: steps.
%           on_steps, post_steps            : 'onset'.
%           on_packets, duty, n_cycles      : 'packet_pulse'.
%           pulse_samples, duty, n_cycles, offset_samples : 'sample_pulse'.
%       ofdm              : struct from wifi_numerology.
%       forgetting_lambda : covariance memory factor the run will use.
%
%   Outputs:
%       scenario : base_scenario with n_steps, jammer_theta_deg,
%                  jammer_phi_deg, jammer_on replaced; plus jammer_gate (empty
%                  unless 'sample_pulse'), score_on, score_off, pulse_index,
%                  pulse_spec (= spec), step_seconds (one packet).

MIN_CYCLES = 8;

horizon = round(1 / (1 - forgetting_lambda));
if ~strcmp(base_scenario.behaviour, 'steady') || ~strcmp(base_scenario.jammer_type, 'cw')
    error('make_pulsed_scenario:Base', 'The base scenario must be a steady CW scenario.');
end
require(spec, {'kind', 'pre_steps'});
if spec.pre_steps < 3 * horizon
    error('make_pulsed_scenario:ShortSettle', ...
        'pre_steps = %d is shorter than three covariance horizons (%d steps).', ...
        spec.pre_steps, 3 * horizon);
end

jammer_gate = [];
switch spec.kind
    case 'steady'
        n_steps   = base_scenario.n_steps;
        jammer_on = true(n_steps, 1);
        score_on  = (1:n_steps).' > spec.pre_steps;
        score_off = false(n_steps, 1);
        pulse_index = double(jammer_on);

    case 'onset'
        require(spec, {'on_steps', 'post_steps'});
        if spec.post_steps < 3 * horizon
            error('make_pulsed_scenario:ShortPost', ...
                'post_steps = %d is shorter than three covariance horizons.', spec.post_steps);
        end
        n_steps   = spec.pre_steps + spec.on_steps + spec.post_steps;
        step      = (1:n_steps).';
        jammer_on = step > spec.pre_steps & step <= spec.pre_steps + spec.on_steps;
        score_on  = jammer_on;
        score_off = step > spec.pre_steps + spec.on_steps;
        pulse_index = double(jammer_on);

    case 'packet_pulse'
        require(spec, {'on_packets', 'duty', 'n_cycles'});
        period = spec.on_packets / spec.duty;
        if abs(period - round(period)) > 1e-9 || period < spec.on_packets
            error('make_pulsed_scenario:Period', ...
                'on_packets / duty = %g must be a whole number of packets >= on_packets.', period);
        end
        period = round(period);
        check_cycles(spec.n_cycles, MIN_CYCLES);
        n_steps = spec.pre_steps + spec.n_cycles * period;
        step    = (1:n_steps).';
        phase   = step - spec.pre_steps - 1;                         % 0-based after the settle
        cycle   = floor(phase / period) + 1;
        jammer_on = phase >= 0 & mod(phase, period) < spec.on_packets;
        score_on  = jammer_on & cycle >= 2;
        score_off = phase >= 0 & ~jammer_on & cycle >= 2;
        pulse_index = cycle .* jammer_on;

    case 'sample_pulse'
        require(spec, {'pulse_samples', 'duty', 'n_cycles', 'offset_samples'});
        period_samples = spec.pulse_samples / spec.duty;
        if abs(period_samples - round(period_samples)) > 1e-9
            error('make_pulsed_scenario:Period', ...
                'pulse_samples / duty = %g must be a whole number of samples.', period_samples);
        end
        check_cycles(spec.n_cycles, MIN_CYCLES);
        jammer_gate = struct('pulse_samples', spec.pulse_samples, ...
                             'period_samples', round(period_samples), ...
                             'offset_samples', spec.offset_samples);
        scored_steps = max(3 * horizon, ceil(spec.n_cycles * period_samples / ofdm.packet_length));
        n_steps   = spec.pre_steps + scored_steps;
        jammer_on = true(n_steps, 1);
        score_on  = false(n_steps, 1);
        pulse_index = zeros(n_steps, 1);
        probe = base_scenario;
        probe.jammer_on = jammer_on;
        probe.jammer_gate = jammer_gate;
        for s = 1:n_steps
            touched = any(jammer_gate_mask(probe, s, ofdm));
            pulse_index(s) = touched;
            score_on(s) = touched && s > spec.pre_steps;
        end
        score_off = (1:n_steps).' > spec.pre_steps & ~score_on;

    otherwise
        error('make_pulsed_scenario:Kind', ...
            'Unknown kind ''%s''. Expected steady, onset, packet_pulse or sample_pulse.', spec.kind);
end

scenario = base_scenario;
scenario.n_steps          = n_steps;
scenario.jammer_theta_deg = repmat(base_scenario.jammer_theta_deg(1), n_steps, 1);
scenario.jammer_phi_deg   = repmat(base_scenario.jammer_phi_deg(1), n_steps, 1);
scenario.jammer_on        = jammer_on;
scenario.jammer_gate      = jammer_gate;
scenario.score_on         = score_on;
scenario.score_off        = score_off;
scenario.pulse_index      = pulse_index;
scenario.pulse_spec       = spec;
scenario.step_seconds     = ofdm.packet_length / ofdm.sample_rate_hz;
scenario.behaviour        = spec.kind;
end


% ────────────────────────── HELPERS ───────────────────────────────

function require(spec, names)
% No silent defaults: every field the kind needs must be given.
for k = 1:numel(names)
    if ~isfield(spec, names{k}) || isempty(spec.(names{k}))
        error('make_pulsed_scenario:MissingField', 'spec.%s is required for kind ''%s''.', ...
              names{k}, spec.kind);
    end
end
end

function check_cycles(n_cycles, min_cycles)
if n_cycles < min_cycles
    error('make_pulsed_scenario:FewCycles', ...
        'n_cycles = %d; per-pulse statistics need at least %d (trap 2).', n_cycles, min_cycles);
end
end
