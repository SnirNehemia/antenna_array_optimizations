function design = w5_design()
% ══════════════════════════════════════════════════════════════════
% W5_DESIGN
% [M8-PRE W5] The validation grid for the new jammer settings (approved
% 2026-12-15): spectrum, timing, a locked period and a longer gap.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   design = W5_DESIGN()
%
%   One shard = array x setting x port SNR; inside, 3 port JNRs x E3's 8
%   pairs x 6 variants (clean: 3 seeds; C2-combined 1x: 3 builds).
%
%   SETTINGS (21)
%     spectrum (continuous jammer): CW +3.28 MHz (10.5 subcarriers, between:
%       the reference), CW +3.125 MHz (on data subcarrier 10), CW +9.0 MHz
%       (outside the occupied +-8.125 MHz, inside +-10), partial band
%       [-2.5, +2.5] MHz, partial band [+5, +10] MHz (channel edge), barrage.
%     timing (CW +3.28 MHz): period 160 / 2000 / 20000 / 200000 samples
%       (8 us / 100 us / 1 ms / 10 ms) x duty 0.1 / 0.5 / 0.9, start phase
%       uniform per seed. 2000 is not the step (2080): pulses drift by 80
%       samples per step through gap and packet.
%     locked: period 2080 = the step exactly, duty 0.1 / 0.5: the pulse
%       keeps its place in the frame and may never visit the gap.
%     longgap: steady CW +3.28 MHz, actual gap 640 = 2x the configured 320.
%   RUN: settle_steps (30) + max(60, 3 periods) packets; scored after the settle.
%
%   Outputs:
%       design : struct with fields settings (struct array: name, family,
%                jammer_type, spec_hz, period_samples, duty, gap_samples),
%                snr_port_db, jnr_port_db, min_idle_samples, contrast_db,
%                settle_steps, scored_steps_min, periods_scored, phase_seed_offset,
%                gap_seed_offset, methods, references.

w12 = w12_design();
SUB = 312.5e3;
design = struct();
design.snr_port_db       = [5, 20];
design.jnr_port_db       = [10, 20, 40];
design.min_idle_samples  = w12.min_idle_samples;     % 320, configured
design.contrast_db       = w12.contrast_db;          % fallback threshold (W2)
design.settle_steps      = 30;
design.scored_steps_min  = 60;
design.periods_scored    = 3;
design.phase_seed_offset = 104729;
design.gap_seed_offset   = w12.gap_seed_offset;
design.methods           = w12.methods;
design.references        = {'oracle', 'plain'};

s = struct('name', {}, 'family', {}, 'jammer_type', {}, 'spec_hz', {}, 'period_samples', {}, ...
           'duty', {}, 'gap_samples', {});
s(end + 1) = setting('cw_between', 'spectrum', 'cw', 10.5 * SUB, Inf, 1, 320);
s(end + 1) = setting('cw_on_bin', 'spectrum', 'cw', 10 * SUB, Inf, 1, 320);
s(end + 1) = setting('cw_outside', 'spectrum', 'cw', 9.0e6, Inf, 1, 320);
s(end + 1) = setting('partial_centre', 'spectrum', 'partial', [-2.5e6, 2.5e6], Inf, 1, 320);
s(end + 1) = setting('partial_edge', 'spectrum', 'partial', [5e6, 10e6], Inf, 1, 320);
s(end + 1) = setting('barrage', 'spectrum', 'barrage', [], Inf, 1, 320);
for period = [160, 2000, 20000, 200000]
    for duty = [0.1, 0.5, 0.9]
        s(end + 1) = setting(sprintf('p%d_d%02d', period, round(100 * duty)), 'timing', 'cw', ...
                             10.5 * SUB, period, duty, 320); %#ok<AGROW>
    end
end
for duty = [0.1, 0.5]
    s(end + 1) = setting(sprintf('locked2080_d%02d', round(100 * duty)), 'locked', 'cw', ...
                         10.5 * SUB, 2080, duty, 320); %#ok<AGROW>
end
s(end + 1) = setting('gap640', 'longgap', 'cw', 10.5 * SUB, Inf, 1, 640);
design.settings = s;
end

function s = setting(name, family, jammer_type, spec_hz, period_samples, duty, gap_samples)
s = struct('name', name, 'family', family, 'jammer_type', jammer_type, 'spec_hz', spec_hz, ...
           'period_samples', period_samples, 'duty', duty, 'gap_samples', gap_samples);
end
