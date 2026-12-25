function design = sync_design()
% ══════════════════════════════════════════════════════════════════
% SYNC_DESIGN
% [SYNC] The receiver out of step with the packets: the cases, the timing
% errors, the detector's and the start-up sequence's settings, pass marks.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   design = SYNC_DESIGN()
%
%   Times are in samples at the link's 20 MS/s unless the name says us.
%   The pass marks were fixed by the user before any run.
%
%   Outputs:
%       design : struct, see the comments below.

US = 20;                                      % samples per microsecond at 20 MS/s

% ── the cases ──
design.snr_port_db = [5, 20];
design.jnr_port_db = [5, 10, 20, 40];
design.jammers = {'cw', 'barrage', 'pulsed'}; % pulsed: the CW tone, 100 us period, duty 0.5, random phase
design.pulse_period_us = 100;                 % against the 104 us packet step: it drifts through every
design.pulse_duty = 0.5;                      % alignment in 25 packets
design.pair_index = [1, 5, 9];                % of each array's 12 stored pairs (the shipped validation's)
design.start_seed_offset = 350377;            % the random start times' own stream

% ── study 1: gap MVDR's timing error ──
design.offset_us = [-16, -8, -4, -2, -1, 0, 1, 2, 4, 8, 16];   % > 0: the buffer starts late
design.n_random_offsets = 4;                  % per run, uniform over the packet step
design.fine_offset_us = [-0.5, -0.25, -0.1, -0.05, 0, 0.05, 0.1, 0.25, 0.5];   % added after study 1
design.min_idle_us = [16, 8];                 % what gap MVDR is told; the link's gap stays 16 us
design.tolerable_db = 0.5;                    % extra loss over the synced run, as the lock pass mark

% ── study 2: max SINR on fixed-length chunks ──
design.chunk_us = [50, 100, 200];
design.settle_margin_db = 0.5;                % settled: within this of the run's final loss ...
design.settle_hold_chunks = 5;                % ... for this many chunks in a row

% ── studies 1 to 3: run length ──
design.settle_packets = 30;                   % 3 memories of lambda = 0.9
design.scored_packets = 30;                   % the pulsed jammer's drift repeats after 25

% ── study 3: the packet-end detector (detect_packet_ends) ──
design.detector.min_idle_samples = 16 * US;   % the link's guarantee, as configured
design.detector.smooth_samples = 2 * US;
design.detector.min_contrast_db = 3;          % the shipped quiet threshold
design.detect_chunk = 100 * US;               % max SINR's chunk in studies 3 and 4
design.detect_window_chunks = 4;              % the output the detector looks at
design.match_samples = 8 * US;                % a detection this close to a true end is that end

% ── study 4: the start-up sequence ──
design.track_first = 150 * US;                % gap phase: first look this far past the last end ...
design.track_step = 50 * US;                  % ... then this much further each time ...
design.track_timeout = 500 * US;              % ... then sync is lost: back to max SINR
design.sequence_packets = 60;                 % before the interruption, and again after it
design.pause_packets = 10;                    % the transmitter silent, then back at a random time
% Two ways to run gap MVDR in it. start_ok_us: where a buffer may start after the true
% packet end, from study 1 : the largest tested offsets with every cell within tolerable_db.
design.settings = struct('name', {'shipped: 16 us, no margin', 'margin: 8 us, 4 us late'}, ...
    'min_idle_us', {16, 8}, 'late_us', {0, 4}, 'start_ok_us', {[-0.1, 0.1], [0, 8]});
design.lock_hold_packets = 5;                 % locked: this many right buffers in a row

% ── pass marks (the user's) ──
design.pass.lock_share = 0.95;
design.pass.lock_packets = 20;
design.pass.loss_db = 0.5;
end
