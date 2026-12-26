function link = link_timeline(cfg, model, truth, pair, seed)
% ══════════════════════════════════════════════════════════════════
% LINK_TIMELINE
% The link on one continuous sample clock: [idle gap | packet] repeated,
% with the jammer (spectrum x gate) on the same clock.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   link = LINK_TIMELINE(cfg, model, truth, pair, seed)
%
%   THE CLOCK. Absolute sample s = 0, 1, 2, ... Step k (one packet) occupies
%       gap    s = (k-1)(G+P) + (0 .. G-1)
%       packet s = (k-1)(G+P) + G + (0 .. P-1)
%   with G = cfg.link.gap_samples (0: a continuous link) and P the packet.
%
%   THE JAMMER: its spectrum as lines (jammer_lines), its power from the
%   JNR (link_powers, as power.reference says), its gate from cfg.jammer's period, duty and
%   switch-on / off window (jammer_gate). A 'random' pulse phase is drawn
%   once per run, uniform over the period, from its own stream.
%   A CHIRP (chirp_waveform) is centred on the carrier; where its sweep
%   starts and the tone's phase are drawn once per run, from their own
%   stream. The jammer counts as transmitting while the gate is open AND the
%   tone is inside the channel.
%
%   RANDOM STREAMS, one run = one seed (as every study since September):
%       packets     : RandStream('mt19937ar', seed)
%       gaps        : RandStream('mt19937ar', seed + 7919)
%       pulse phase : RandStream('mt19937ar', seed + 104729)
%       chirp start : RandStream('mt19937ar', seed + 224737)
%   Each segment draws as the research timeline did, so a seed reproduces
%   the research packets and gaps to the bit.
%
%   Inputs:
%       cfg   : struct from validate_config (link, power, jammer, run). The
%               bench sets cfg.power per sweep cell.
%       model : the clean model (array_load), for the powers (link_powers).
%       truth : the hardware (hardware_build), which the samples come from.
%       pair  : (1 x 4) [theta_s, phi_s, theta_j, phi_j]. Units: degrees.
%       seed  : the run's seed.
%
%   Outputs:
%       link : struct with fields
%           next     : handle, step = next(): struct with
%                        buffer (n_el x (G + P))      -- what a method may see
%                        gap_mask (1 x G), packet_mask (1 x P), data_symbols,
%                        data_bits, step_index         -- the scorer's
%                        jammer (n_el x (G + P))       -- the jammer's part of
%                        the buffer, for the spectrogram (replay_signals)
%           masks    : handle, [gap_mask, packet_mask] = masks(k), drawing nothing.
%           packet_jammer : handle, samples = packet_jammer(k), the jammer alone
%                      at the elements in packet k (n_el x P), drawing nothing:
%                      for the scorer and the oracle. [] unless a chirp.
%           scenario : the truth about the link (directions, powers, lines),
%                      for the scorer and the oracle. Never for a method.
%           ofdm, gap_samples, packet_samples, n_steps,
%           phase_samples : the gate's phase used. Units: samples.
%           rate_table : the link's MER-to-rate table, for the scorer.

% ────────────────────────── CONSTANTS ─────────────────────────────

GAP_SEED_OFFSET = 7919;        % as the pilot
PHASE_SEED_OFFSET = 104729;    % as the studies
CHIRP_SEED_OFFSET = 224737;    % as the chirp study
NOISE_POWER = 1;

% ────────────────────────── THE SCENARIO (truth) ──────────────────

ofdm = ofdm_numerology(cfg.link);
[signal_power, jammer_power] = link_powers(model, pair, cfg.power.snr_port_db, cfg.power.jnr_port_db, ...
                                           cfg.power.reference);
[line_hz, line_power] = jammer_lines(cfg.jammer.spectrum, cfg.jammer.spec_hz, jammer_power, ofdm);
simulator_name = struct('cw', 'cw', 'partial_band', 'partial', 'barrage', 'barrage', 'chirp', 'chirp');
scenario = struct('signal_theta_deg', pair(1), 'signal_phi_deg', pair(2), ...
    'jammer_theta_deg', pair(3), 'jammer_phi_deg', pair(4), ...
    'signal_power', signal_power, 'jammer_power', jammer_power, 'noise_power', NOISE_POWER, ...
    'jammer_type', simulator_name.(cfg.jammer.spectrum), 'jammer_spec_hz', cfg.jammer.spec_hz, ...
    'jammer_line_hz', line_hz, 'jammer_line_power', line_power, ...
    'snr_port_db', cfg.power.snr_port_db, 'jnr_port_db', cfg.power.jnr_port_db);

% ────────────────────────── THE CLOCK AND THE GATE ────────────────

P = ofdm.packet_length;
G = cfg.link.gap_samples;
n_steps = cfg.run.n_steps;
gate = struct('period_samples', cfg.jammer.period_samples, 'duty', cfg.jammer.duty, ...
              'phase_samples', cfg.jammer.phase_samples, 'window_samples', cfg.jammer.window_samples);
if cfg.jammer.phase_random && ~isinf(gate.period_samples)
    phase_stream = RandStream('mt19937ar', 'Seed', seed + PHASE_SEED_OFFSET);
    gate.phase_samples = floor(rand(phase_stream) * gate.period_samples);
end
is_chirp = strcmp(scenario.jammer_type, 'chirp');
packet_jammer = [];
if is_chirp
    chirp_stream = RandStream('mt19937ar', 'Seed', seed + CHIRP_SEED_OFFSET);
    scenario.chirp = struct('band_hz', cfg.jammer.spec_hz, 'period_samples', cfg.jammer.chirp_period_samples, ...
        'start_sample', rand(chirp_stream) * cfg.jammer.chirp_period_samples, ...
        'start_phase_rad', 2 * pi * rand(chirp_stream));
    scenario.gate = gate;
    packet_jammer = @(k) chirp_samples(scenario, truth, ofdm, (k - 1) * (G + P) + G, P);
end
packet_stream = RandStream('mt19937ar', 'Seed', seed);
gap_ofdm = [];
gap_stream = [];
if G > 0
    gap_stream = RandStream('mt19937ar', 'Seed', seed + GAP_SEED_OFFSET);
    % The gap's segment numerology: enough symbols to cover G samples (its
    % signal is drawn and scaled by zero, as the research gaps were).
    gap_ofdm = ofdm_numerology(cfg.link, max(1, ceil(G / ofdm.symbol_length) - ofdm.n_ltf_symbols));
end
step = 0;

link = struct('next', @next_step, 'masks', @step_masks, 'packet_jammer', packet_jammer, 'scenario', scenario, 'ofdm', ofdm, ...
              'gap_samples', G, 'packet_samples', P, 'n_steps', n_steps, ...
              'phase_samples', gate.phase_samples, 'rate_table', cfg.link.rate_table);

    function out = next_step()
        step = step + 1;              % [MATLAB] nested function: keeps the counter
        if step > n_steps
            error('link_timeline:End', 'The link has %d steps.', n_steps);
        end
        [gap_mask, packet_mask] = step_masks(step);
        first = (step - 1) * (G + P);
        if G > 0
            gap = link_segment(scenario, truth, gap_ofdm, G, gap_mask, false, gap_stream, first);
            gap_samples = gap.samples;
            gap_jammer = gap.jammer;
        else
            gap_samples = zeros(truth.n_elements, 0);
            gap_jammer = gap_samples;
        end
        packet = link_segment(scenario, truth, ofdm, P, packet_mask, true, packet_stream, first + G);
        out = struct('buffer', [gap_samples, packet.samples], 'gap_mask', gap_mask, ...
                     'packet_mask', packet_mask, 'data_symbols', packet.data_symbols, ...
                     'data_bits', packet.data_bits, 'step_index', step, ...
                     'jammer', [gap_jammer, packet.jammer]);
    end

    function [gap_mask, packet_mask] = step_masks(k)
        first = (k - 1) * (G + P);
        gap_mask = jammer_gate(first + (0:G - 1), gate);
        packet_mask = jammer_gate(first + G + (0:P - 1), gate);
        if is_chirp
            [~, in_gap] = chirp_waveform(first + (0:G - 1), scenario.chirp, ofdm.sample_rate_hz);
            [~, in_packet] = chirp_waveform(first + G + (0:P - 1), scenario.chirp, ofdm.sample_rate_hz);
            gap_mask = gap_mask & in_gap;
            packet_mask = packet_mask & in_packet;
        end
    end
end
