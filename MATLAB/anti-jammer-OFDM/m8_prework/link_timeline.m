function timeline = link_timeline(scenario, truth_array, ofdm, gap_samples, gate, gap_seed)
% ══════════════════════════════════════════════════════════════════
% LINK_TIMELINE
% The link on one continuous sample clock: [idle gap | packet] repeated,
% with a jammer of any spectrum gated by a pulse train on the same clock.
% [M8-PRE W3]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   timeline = LINK_TIMELINE(scenario, truth_array, ofdm, gap_samples, gate, gap_seed)
%
%   THE CLOCK. Absolute sample s = 0, 1, 2, ... Step k (one packet) occupies
%       gap    s = (k-1)(G+P) + (0 .. G-1)
%       packet s = (k-1)(G+P) + G + (0 .. P-1)
%   with G = gap_samples (0: a continuous link, no gap) and P = ofdm.packet_length.
%
%   THE JAMMER = spectrum x gate. The spectrum is the scenario's
%   (make_ofdm_scenario: CW at any offset, partial band, barrage). The gate:
%       on(s) = [ isinf(T) or mod(s - phase, T) < duty T ]  and  t_on <= s < t_off
%   T = gate.period_samples (Inf: always on), phase = gate.phase_samples,
%   [t_on, t_off) = gate.window_samples (switch-on / switch-off).
%   The scenario's per-step jammer_on is NOT used: the gate alone decides.
%
%   RANDOM STREAMS (paired). Packets draw from scenario.random_stream, gaps
%   from their own stream (gap_seed), each segment exactly as
%   simulate_ofdm_packet / gap_source draw (timeline_segment), so a steady
%   jammer reproduces E2's packets and gap_source's gaps to the bit.
%
%   Inputs:
%       scenario    : struct from make_ofdm_scenario (or make_pulsed_scenario:
%                     only its geometry, powers and spectrum are used). TRUTH.
%                     random_stream must be set.
%       truth_array : the hardware.
%       ofdm        : struct from wifi_numerology (the packets').
%       gap_samples : G, integer >= 0. Units: samples.
%       gate        : struct with fields (no defaults)
%           period_samples : T > 0, or Inf for a continuous jammer.
%           duty           : in (0, 1]. Ignored when T is Inf.
%           phase_samples  : the pulse train's start. Units: samples.
%           window_samples : [t_on, t_off], t_off may be Inf. Units: samples.
%       gap_seed    : seed of the gaps' random stream (unused when G = 0).
%
%   Outputs:
%       timeline : struct with fields
%           next     : handle, step = next() -> struct
%                        gap          (n_el x G) samples   } what an algorithm
%                        packet       (n_el x P) samples   } may see
%                        data_symbols (48 x n_data), data_bits   (truth)
%                        gap_mask, packet_mask (1 x G), (1 x P)   (truth)
%                        step_index
%           masks    : handle, [gap_mask, packet_mask] = masks(k): the gate of
%                      step k without drawing anything (scorers).
%           gap_samples, packet_samples, n_steps.

require_gate(gate);
if ~(gap_samples >= 0 && gap_samples == round(gap_samples))
    error('link_timeline:Gap', 'gap_samples must be an integer >= 0; got %g.', gap_samples);
end
if ~isfield(scenario, 'random_stream') || ~isa(scenario.random_stream, 'RandStream')
    error('link_timeline:Stream', 'scenario.random_stream must be set (paired streams).');
end
P = ofdm.packet_length;
G = gap_samples;
n_steps = scenario.n_steps;

% Pulse length in samples. A duty that should give a whole number of samples
% (0.1 x 320) is rounded to it, so float error cannot add or drop a sample.
on_samples = gate.duty * gate.period_samples;
if abs(on_samples - round(on_samples)) < 1e-9
    on_samples = round(on_samples);
end

gap_scenario = scenario;
gap_scenario.signal_power = 0;
gap_ofdm = [];
if G > 0
    gap_scenario.random_stream = RandStream('mt19937ar', 'Seed', gap_seed);
    % The gap's "signal" numerology, as gap_source: enough symbols for G samples.
    gap_ofdm = wifi_numerology(ofdm.modulation_order, ...
                               max(1, ceil(G / ofdm.symbol_length) - ofdm.n_ltf_symbols));
end
step = 0;

timeline = struct('next', @next_step, 'masks', @step_masks, 'gap_samples', G, ...
                  'packet_samples', P, 'n_steps', n_steps);

    function out = next_step()
        step = step + 1;              % [MATLAB] nested function: keeps the counter
        if step > n_steps
            error('link_timeline:End', 'The timeline has %d steps.', n_steps);
        end
        [gap_mask, packet_mask] = step_masks(step);
        if G > 0
            gap = timeline_segment(gap_scenario, step, truth_array, gap_ofdm, G, gap_mask);
            gap_samples_out = gap.samples;
        else
            gap_samples_out = zeros(truth_array.n_elements, 0);
        end
        packet = timeline_segment(scenario, step, truth_array, ofdm, P, packet_mask);
        out = struct('gap', gap_samples_out, 'packet', packet.samples, ...
                     'data_symbols', packet.data_symbols, 'data_bits', packet.data_bits, ...
                     'gap_mask', gap_mask, 'packet_mask', packet_mask, 'step_index', step);
    end

    function [gap_mask, packet_mask] = step_masks(k)
        first = (k - 1) * (G + P);
        gap_mask = gate_on(first + (0:G - 1));
        packet_mask = gate_on(first + G + (0:P - 1));
    end

    function on = gate_on(s)
        if isinf(gate.period_samples)
            on = true(size(s));
        else
            on = mod(s - gate.phase_samples, gate.period_samples) < on_samples;
        end
        on = on & s >= gate.window_samples(1) & s < gate.window_samples(2);
    end
end

% ────────────────────────── HELPERS ───────────────────────────────

function require_gate(gate)
% No silent defaults: every gate field is required.
for name = {'period_samples', 'duty', 'phase_samples', 'window_samples'}
    if ~isfield(gate, name{1}) || isempty(gate.(name{1}))
        error('link_timeline:Gate', 'gate.%s is required.', name{1});
    end
end
if ~(gate.period_samples > 0)
    error('link_timeline:Period', 'gate.period_samples must be positive or Inf.');
end
if ~isinf(gate.period_samples) && ~(gate.duty > 0 && gate.duty <= 1)
    error('link_timeline:Duty', 'gate.duty must be in (0, 1]; got %g.', gate.duty);
end
if numel(gate.window_samples) ~= 2 || ~(gate.window_samples(1) < gate.window_samples(2))
    error('link_timeline:Window', 'gate.window_samples must be [t_on, t_off] with t_on < t_off.');
end
end
