function gap_fn = scheduled_gap_source(scenario, truth_array, ofdm, gap_samples, seed, gap_on)
% ══════════════════════════════════════════════════════════════════
% SCHEDULED_GAP_SOURCE
% The silence before each packet, when the jammer's schedule in the gap is not
% the packet's: a jammer that is absent from some gaps, or that pulses
% faster than a gap. [2026-12-13, gating study]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   gap_fn = SCHEDULED_GAP_SOURCE(scenario, truth_array, ofdm, gap_samples, seed, gap_on)
%
%   SIMULATOR SIDE of the truth boundary, as gap_source: gap_fn() returns
%   samples only. Call k returns the gap that precedes packet k.
%
%   TWO SCHEDULES
%     gap_on (n_steps x 1 logical): the jammer is in gap k only if gap_on(k).
%         gap_on = scenario.jammer_on gives gap_source's behaviour.
%     scenario.jammer_gate (make_pulsed_scenario 'sample_pulse'): pulses
%         shorter than a packet. The packets are gated on the PACKET clock
%         (jammer_gate_mask: s = (k-1) P + n). The physical time line is
%         [gap 1, packet 1, gap 2, packet 2, ...]; it agrees with the packet
%         clock modulo the pulse period if and only if the period divides
%         gap_samples (then k G = 0 mod period). This is required, and gap
%         sample m of step k is gated as packet-clock sample (k-1) P + m - G:
%         the gap is the period just before the packet, in the same pulse phase.
%
%   Inputs:
%       scenario    : struct from make_ofdm_scenario / make_pulsed_scenario. TRUTH.
%       truth_array : the hardware the packets come from.
%       ofdm        : struct from wifi_numerology (the packets').
%       gap_samples : gap length; a multiple of ofdm.symbol_length. 320 = 16 us.
%       seed        : random seed of the gap noise and jammer phase.
%       gap_on      : (n_steps x 1) logical, the jammer present in gap k.
%
%   Outputs:
%       gap_fn : handle, gap_fn() -> (n_el x gap_samples) complex.

if mod(gap_samples, ofdm.symbol_length) ~= 0 || gap_samples < ofdm.n_ltf_symbols * ofdm.symbol_length
    error('scheduled_gap_source:Length', 'gap_samples must be a multiple of %d and at least %d; got %d.', ...
          ofdm.symbol_length, ofdm.n_ltf_symbols * ofdm.symbol_length, gap_samples);
end
if ~islogical(gap_on) || numel(gap_on) ~= scenario.n_steps
    error('scheduled_gap_source:Schedule', 'gap_on must be a logical vector of %d steps.', scenario.n_steps);
end
gated = isfield(scenario, 'jammer_gate') && ~isempty(scenario.jammer_gate);
if gated && mod(gap_samples, scenario.jammer_gate.period_samples) ~= 0
    error('scheduled_gap_source:Period', ...
          'The pulse period (%d) must divide the gap (%d) to keep one time line.', ...
          scenario.jammer_gate.period_samples, gap_samples);
end
gap_ofdm = wifi_numerology(ofdm.modulation_order, gap_samples / ofdm.symbol_length - ofdm.n_ltf_symbols);
silent = scenario;
silent.signal_power = 0;
silent.jammer_on = gap_on(:);
silent.random_stream = RandStream('mt19937ar', 'Seed', seed);
step = 0;

gap_fn = @next_gap;       % [MATLAB] nested-function handle keeps the counter

    function samples = next_gap()
        step = step + 1;
        this = silent;
        if gated
            % jammer_gate_mask on the gap's own clock is (step-1) G + m; shift
            % the offset so that it equals the packet clock (step-1) P + m - G.
            % mod(.) keeps the offset in one period. [MATLAB] same in MATLAB.
            period = this.jammer_gate.period_samples;
            shift = (step - 1) * gap_samples - ((step - 1) * ofdm.packet_length - gap_samples);
            this.jammer_gate.offset_samples = mod(this.jammer_gate.offset_samples + shift, period);
        end
        packet = simulate_ofdm_packet(this, step, truth_array, gap_ofdm);
        samples = packet.samples;
    end
end
