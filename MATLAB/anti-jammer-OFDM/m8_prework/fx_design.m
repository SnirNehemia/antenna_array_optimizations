function design = fx_design()
% ══════════════════════════════════════════════════════════════════
% FX_DESIGN
% [M8-PRE fixes] F1-F3 for gap_guard: the contestants, the thresholds and
% the two settings added to check F3.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3")
% ══════════════════════════════════════════════════════════════════
%
%   design = FX_DESIGN()
%
%   PASSES (approved 2026-12-16)
%     'measure' : gap_guard (the pairing column) and guard_f3m: gap_guard
%                 with F3 on and F1 / F2 measuring only (thresholds Inf), so
%                 its weights are guard+F3's and its fix log holds every
%                 statistic. F1 and F2 never change R_in, so the variants
%                 +F1 and +F1+F2 are scored exactly from this pass and the
%                 stored max SINR and plain-beam columns.
%     'live'    : gap_guard, guard_f3, guard_f3_f1, guard_f3_f1_f2 with the
%                 switches acting at T1 / T2: a spot check that the offline
%                 selection equals the code, packet for packet.
%
%   THRESHOLDS. t1_db, t2_db and f1_statistic were set ONCE from the
%   measuring pass of 2026-12-16 (analyze_fx('calibrate'), README "F1-F3"):
%     F1 'block_max', T1 = 2 dB: 0.74 dB above the largest of 322k packets
%        that must not switch (1.26 dB; steady replay, W5 spectrum, gap640).
%     T2 = 2 dB: 0.87 dB above the largest clean head (1.13 dB, 310k
%        packets), 0.71 dB below the smallest jammed head (2.71 dB, JNR 10,
%        under a quarter of the head jammed; 3.63 dB fully jammed, JNR -5).
%
%   F3 SETTINGS. A frame-locked CW pulse (period = the 2080-sample step)
%   starting 160 samples into the gap: it covers the gap's last two blocks
%   and the start of the packet, never the gap's first blocks. Duty 0.1
%   (208 samples) and 0.5 (1040).
%
%   Outputs:
%       design : struct with fields min_idle_samples, forgetting_lambda,
%                t1_db, t2_db, f1_statistic, high_snr_port_db (port SNRs
%                above the stored grid, run unpaired to measure F1's margin),
%                methods (per pass), and tail_settings (as w5_design's
%                settings, plus phase_samples).

w12 = w12_design();
SUB = 312.5e3;
design = struct();
design.min_idle_samples  = w12.min_idle_samples;       % 320, configured
design.forgetting_lambda = w12.forgetting_lambda;
design.t1_db             = 2;                           % from the measuring pass, see above
design.t2_db             = 2;                           % from the measuring pass, see above
design.f1_statistic      = 'block_max';                 % from the measuring pass, see above
design.high_snr_port_db  = [25, 30];                   % F1's margin above SNR 20 (measuring only, unpaired)
design.methods = struct('measure', {{'gap_guard', 'guard_f3m'}}, ...
                        'live', {{'gap_guard', 'guard_f3', 'guard_f3_f1', 'guard_f3_f1_f2'}});

s = struct('name', {}, 'family', {}, 'jammer_type', {}, 'spec_hz', {}, 'period_samples', {}, ...
           'duty', {}, 'gap_samples', {}, 'phase_samples', {});
for duty = [0.1, 0.5]
    s(end + 1) = struct('name', sprintf('locked2080_d%02d_tail', round(100 * duty)), ...
                        'family', 'locked_tail', 'jammer_type', 'cw', 'spec_hz', 10.5 * SUB, ...
                        'period_samples', 2080, 'duty', duty, 'gap_samples', 320, ...
                        'phase_samples', 160); %#ok<AGROW>
end
design.tail_settings = s;
end
