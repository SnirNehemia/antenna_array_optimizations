function out = study1_fine(design, context, job)
% ══════════════════════════════════════════════════════════════════
% STUDY1_FINE
% [SYNC] Study 1 again below 1 us, at the shipped minimum idle time: added
% after study 1, whose smallest error already cost too much.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════

design.offset_us = design.fine_offset_us;
design.min_idle_us = 16;
design.n_random_offsets = 0;
out = study1_timing(design, context, job);
end
