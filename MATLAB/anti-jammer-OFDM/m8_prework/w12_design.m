function design = w12_design()
% ══════════════════════════════════════════════════════════════════
% W12_DESIGN
% [M8-PRE] W1 + W2: the gap detector with a guard, the fallback to max SINR,
% run as a 2 x 2 on the gating study plus a link study.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   design = W12_DESIGN()
%
%   STUDIES (one shard = array x study x cell; 8 pairs x 6 variants as
%   gating_design: clean (3 seeds) and C2-combined hardware (3 builds)):
%     'sparse', 'pulse', 'onset' : gating_design's cells, unchanged, so the
%                 gap_edge column must equal the stored 2026-12-14 one.
%     'continuous' : the link never pauses (no gap; the buffer is the packet).
%                 Jammer off 30, on 60, off 30 packets. The fallback must fire
%                 on every packet.
%     'gapped'  : a 16 us gap before every packet, steady CW jammer from packet 1,
%                 port SNR 0 / 5 / 20. The fallback must not fire after the
%                 null has formed; the false-fallback rate is reported.
%
%   CONTESTANTS (agnostic_beamformer at L = 1 unless stated):
%     gap_edge, gap_guard            fallback off
%     gap_edge_fb, gap_guard_fb      fallback on
%     max_sinr_rule                  max SINR alone at the rule, its covariance
%                                    from the whole buffer (max_sinr_buffer):
%                                    what the fallback uses
%
%   Outputs:
%       design : struct with fields
%           studies, cells (per study, struct array: name, snr_port_db,
%           jnr_port_db, q, duty), methods, gap_samples (per study),
%           min_idle_samples, contrast_db, eps2_1x_db (per array name),
%           forgetting_lambda, pre_steps, on_steps, post_steps,
%           gap_seed_offset, loading_builtin.

gd = gating_design();

design = struct();
design.studies           = [gd.studies, {'continuous', 'gapped'}];
design.methods           = {'gap_edge', 'gap_guard', 'gap_edge_fb', 'gap_guard_fb', 'max_sinr_rule'};
design.gap_samples       = struct('sparse', 320, 'pulse', 320, 'onset', 320, 'continuous', 0, 'gapped', 320);
design.min_idle_samples  = 320;        % the configured minimum idle time (16 us)
design.contrast_db       = 3;          % W2 threshold, first run (approved 2026-12-15)
design.eps2_1x_db        = struct('irregular_array_4', -23.5, 'patchs_with_monopoles', -29.6);   % D5
design.forgetting_lambda = gd.forgetting_lambda;
design.loading_builtin   = gd.loading_builtin;
design.pre_steps         = gd.pre_steps;
design.on_steps          = gd.on_steps;
design.post_steps        = gd.post_steps;
design.gap_seed_offset   = gd.gap_seed_offset;

design.cells = gd.cells;
empty = gd.cells.onset([]);
design.cells.continuous = empty;
design.cells.gapped = empty;
for s = [0, 5, 20]
    for j = [20, 40]
        design.cells.continuous(end + 1) = struct('name', sprintf('s%d_j%d', s, j), ...
            'snr_port_db', s, 'jnr_port_db', j, 'q', 1, 'duty', 1);
    end
    for j = [20, 30, 40, 50]
        design.cells.gapped(end + 1) = struct('name', sprintf('s%d_j%d', s, j), ...
            'snr_port_db', s, 'jnr_port_db', j, 'q', 1, 'duty', 1);
    end
end
end
