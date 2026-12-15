function gap_fn = gap_source(scenario, truth_array, ofdm, gap_samples, seed)
% ══════════════════════════════════════════════════════════════════
% GAP_SOURCE
% The silence before each packet, as the elements receive it: the jammer
% (if on) and noise, no wanted signal.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   gap_fn = GAP_SOURCE(scenario, truth_array, ofdm, gap_samples, seed)
%
%   SIMULATOR SIDE of the truth boundary, like simulate_ofdm_packet: it holds
%   the scenario and the hardware, and gap_fn() returns samples only. Call k
%   returns the gap that precedes packet k, with packet k's jammer state (a
%   jammer that switches does so at the start of a gap).
%
%   It is simulate_ofdm_packet on a copy of the scenario with the signal's
%   power set to zero and a packet exactly gap_samples long, drawing from ITS
%   OWN random stream (seed), so the packets of the run are untouched and stay
%   paired with the stored E2 / E3 runs.
%
%   Inputs:
%       scenario    : struct from make_ofdm_scenario / make_pulsed_scenario. TRUTH.
%       truth_array : the hardware the packets come from.
%       ofdm        : struct from wifi_numerology (the packets').
%       gap_samples : gap length; a multiple of ofdm.symbol_length. 320 = 16 us.
%       seed        : random seed of the gap noise and jammer phase.
%
%   Outputs:
%       gap_fn : handle, gap_fn() -> (n_el x gap_samples) complex.

if mod(gap_samples, ofdm.symbol_length) ~= 0 || gap_samples < ofdm.n_ltf_symbols * ofdm.symbol_length
    error('gap_source:Length', 'gap_samples must be a multiple of %d and at least %d; got %d.', ...
          ofdm.symbol_length, ofdm.n_ltf_symbols * ofdm.symbol_length, gap_samples);
end
gap_ofdm = wifi_numerology(ofdm.modulation_order, gap_samples / ofdm.symbol_length - ofdm.n_ltf_symbols);
silent = scenario;
silent.signal_power = 0;
silent.random_stream = RandStream('mt19937ar', 'Seed', seed);
step = 0;

gap_fn = @next_gap;       % [MATLAB] nested-function handle keeps the counter

    function samples = next_gap()
        step = step + 1;
        packet = simulate_ofdm_packet(silent, step, truth_array, gap_ofdm);
        samples = packet.samples;
    end
end
