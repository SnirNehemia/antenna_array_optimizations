function design = gating_design()
% ══════════════════════════════════════════════════════════════════
% GATING_DESIGN
% The gap-detector stress study of 2026-12-13: three studies, their cells.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   design = GATING_DESIGN()
%
%   STUDIES (one shard = array x study x cell; pairs and variants as E3's
%   onset runs: reaction_time_design's 8 pairs, clean (3 seeds) and C2-combined
%   hardware (3 builds)):
%     'sparse' : jammer on in EVERY packet, present in only a fraction q of the
%               gaps (every 1/q-th gap; q = 0 is a reactive jammer that is
%               never in a gap). Tests R_in's memory between sightings.
%     'pulse' : CW pulses on one sample clock, period 320 samples (= the gap),
%               pulse = duty x 320, offset 0 (pulses start on a block edge).
%               Jammer pulses inside the gap and the packet alike. Tests the
%               relative detector's deadlock: jammer-on gap blocks are louder
%               than the quietest (jammer-off) block.
%     'onset' : jammer off 30 packets, on 60, off 30. Port JNR swept, two port
%               SNRs. Tests the bootstrap when the jammer swamps the signal.
%   JNR is the jammer's power WHILE ON.
%
%   Outputs:
%       design : struct with fields
%           studies   : {'sparse', 'pulse', 'onset'}.
%           cells     : struct per study: (1 x n_cells) struct array with
%                       name, snr_port_db, jnr_port_db, q (sparse), duty (pulse).
%           methods   : contestant names (agnostic_beamformer modes, L = 1).
%           gap_samples, period_samples, pre_steps, on_steps, post_steps,
%           forgetting_lambda, loading_builtin, gap_seed_offset.

design = struct();
design.studies           = {'sparse', 'pulse', 'onset'};
design.methods           = {'gap', 'gap_abs', 'gap_edge', 'gap_flush', 'gap_ideal'};
design.gap_samples       = 320;        % 16 us
design.period_samples    = 320;        % pulse period (must divide the gap)
design.forgetting_lambda = 0.90;
design.loading_builtin   = 30;         % run_ofdm_closed_loop's own max SINR
design.pre_steps         = 30;         % three horizons
design.on_steps          = 60;
design.post_steps        = 30;
design.gap_seed_offset   = 7919;       % as the pilot

Q    = [1, 0.5, 0.25, 0.1, 0];
DUTY = [1, 0.75, 0.5, 0.25, 0.1];
JNR  = [20, 40];

design.cells.sparse = struct('name', {}, 'snr_port_db', {}, 'jnr_port_db', {}, 'q', {}, 'duty', {});
design.cells.pulse = design.cells.sparse;
design.cells.onset = design.cells.sparse;
for j = JNR
    for q = Q
        design.cells.sparse(end + 1) = struct('name', sprintf('s20_j%d_q%03d', j, round(100 * q)), ...
            'snr_port_db', 20, 'jnr_port_db', j, 'q', q, 'duty', 1);
    end
    for d = DUTY
        design.cells.pulse(end + 1) = struct('name', sprintf('s20_j%d_d%03d', j, round(100 * d)), ...
            'snr_port_db', 20, 'jnr_port_db', j, 'q', 1, 'duty', d);
    end
end
for s = [5, 20]
    for j = [20, 30, 40, 50]
        design.cells.onset(end + 1) = struct('name', sprintf('s%d_j%d', s, j), ...
            'snr_port_db', s, 'jnr_port_db', j, 'q', 1, 'duty', 1);
    end
end
end
