# `sync_study/`: the receiver out of step with the packets `[SYNC]`

Written 2026-12-25. Question: gap MVDR assumes each buffer starts at the end of the previous packet,
and the simulator supplies that time. What happens when the receiver does not know it, for example
when it starts with the jammer already on? This folder only measures. It calls the shipped link,
methods and scorer in `Milestone 8/source` and changes nothing there.

**The assumption is right.** `gap_mvdr_step.m` states it ("the buffer runs from the end of the
previous packet"), takes the first `min_idle_samples` as signal-free without a check, and
`link_timeline.m` builds exactly those buffers. The pages say the same but did not say that the
receiver has to provide it.

## Setup

Both example arrays, 3 direction pairs, 3 hardware builds with the shipped calibration errors, SNR
5 / 20, JNR 5 / 10 / 20 / 40, continuous CW, barrage, and pulsed CW (100 us period, duty 0.5, random
phase): 432 runs in 48 cells of 9. Shipped link: 16 us gap, 88 us packet, 104 us step. Losses are to
the oracle, or "extra" to the same run with the right timing.

## Results against the pass marks (set before any run)

| Pass mark | Shipped setting (told 16 us) | Told 8 us, started 4 us late |
|---|---|---|
| Packet-end error within what study 1 tolerates | **not in every find**: 96.5 % within 0.1 us (SNR 20: 99.9 %, SNR 5: 93.0 %) | pass: 100 % within 4 us (worst 3.65 us) |
| Lock in at least 95 % of runs | pass: 100 % | pass: 100 % |
| Lock within 20 packets | pass: median 2.0, worst 13.4 | pass: median 2.0, worst 11.4 |
| Loss after lock within 0.5 dB of synced, **from the start** | pass: 100 % of runs, worst 0.03 dB | pass in every cell's median; 98.8 % of runs, worst 1.45 dB |
| The same **after sync was lost** | **FAIL**: 87.5 % of runs; 6 of 48 cells over in the median, worst run 14.6 dB | **FAIL**: 87.5 % of runs; 5 of 48 cells, worst run 12.4 dB |

### 1. Timing error of gap MVDR (`study1_timing`, `study1_fine`)

Extra loss in dB, start and end of the buffer shifted together. "Worst cell" is the highest cell median.

| Error (us) | Told 16: median at SNR 5 / 20 | worst cell | Told 8: median at SNR 5 / 20 | worst cell |
|---|---|---|---|---|
| -16 | 0.37 / 3.90 | 7.42 | 0.36 / 3.90 | 7.42 |
| -8 | 0.18 / 3.92 | 8.82 | 0.18 / 3.90 | 8.62 |
| -4 | 0.09 / 4.21 | 7.21 | 0.08 / 4.12 | 7.36 |
| -2 | 0.04 / 6.04 | 10.54 | 0.04 / 3.55 | 6.30 |
| -1 | 0.02 / 2.75 | 5.64 | 0.02 / 1.98 | 5.37 |
| -0.25 | 0.01 / 0.31 | 0.88 | | |
| -0.1 | 0.00 / 0.07 | 0.21 | | |
| 0.1 | 0.00 / 0.07 | 0.17 | | |
| 0.25 | 0.01 / 0.28 | 0.70 | | |
| 1 | 0.02 / 2.60 | 5.82 | 0.00 / 0.00 | 0.00 |
| 2 | 0.04 / 5.56 | 10.11 | 0.00 / 0.00 | 0.00 |
| 4 | 0.10 / 3.94 | 7.68 | 0.00 / 0.00 | 0.01 |
| 8 | 0.32 / 3.90 | 7.42 | 0.00 / 0.00 | 0.03 |
| 16 | 0.69 / 3.91 | 7.42 | 0.74 / 3.91 | 7.42 |
| random | 0.55 / 3.95 | 7.42 | 0.53 / 3.47 | 7.32 |

- **Tolerable** (no cell above 0.5 dB): +-0.1 us told 16; 0 to 8 us late told 8. The sub-microsecond
  scan was added after the first grid, whose smallest error (1 us) already cost too much.
- The cause is packet samples in the head, which is learned without a check. The jammer hardly matters.
- From about 4 us the per-packet check often switches to max SINR (about 40 to 60 % of packets), which caps
  the loss near max SINR's own. With only the start shifted (the end right) and late, it never switches and the
  loss keeps growing: 10.7 dB at 4 us, 22 dB at 16 us (SNR 20, median).
- Told 8, the shorter head costs something with no error: 4 of 432 runs lose over 0.5 dB (up to 2.06), all
  with a weak pulsed jammer at SNR 5 on patchs_with_monopoles; told 16, none.

### 2. Max SINR without sync (`study2_max_sinr`)

Chunks of 50, 100 and 200 us from a random start: the loss is that of packet-timed buffers (median
difference 0.00 dB, worst run +0.9 dB). Loss at SNR 5 / 20: about 2.0 / 3.9 dB in the median, up to 7.0 /
9.6 dB. Settled (within 0.5 dB of its final loss for 5 chunks) at chunk 1 in the median; 95 % of runs by
chunk 15, 9 and 2 for the three lengths.

### 3. Packet ends in max SINR's output (`study3_detection`)

24,672 packet ends: 0.97 % missed, no false one. Error: median 0.00 us, 95 % 0.10 us, 99 % 0.25 us, worst
3.65 us. All misses are at SNR 5 on patchs_with_monopoles, nearly all with pulsed jammers at JNR 5
and 10 (up to 26 of 57 in one run): max SINR does not null a jammer that weak, and its pulses break the gap.

### 4. The sequence (`start_sequence`, `study4_sequence`)

Max SINR on 100 us chunks until a packet end shows, then gap MVDR from end to end, back to max SINR when
none comes for 500 us. Each run starts at a random time; after 60 packets the transmitter falls silent for
10 packet steps and returns at another random time (this way of losing sync is this study's choice).

- **Start:** all pass marks met, except the strict 0.1 us in study 3's first row. Nearly all of those errors are at SNR 5,
  where they cost almost nothing.
- **Return:** locks as fast (median 2.4 packets) but fails the loss mark, only with pulsed jammers. From
  the 21st packet after the return every run is within 0.3 dB (0.1 dB as shipped).
- **Why (`study4_restart`):** the sequence restarts gap MVDR with no memory, and until a pulse falls in
  a gap it does not know the jammer. Gap MVDR with *perfect* timing, restarted the same way, is over
  0.5 dB in 54 of the 144 pulsed runs; the sequence also in 54, 49 of them the same. The synced run it is
  compared with kept its memory. Keeping gap MVDR's state while sync is lost is the first thing to try in the next
  milestone; it was not tried here. The largest losses are not fully explained by this (worst 14.6 dB
  against 10.2 dB for the restart).
- Sync was also lost without an interruption 29 times in 21 runs (31 in 19 with the margin).

## What this does not show

- **Packet edges here are perfectly sharp**, packets have one power and one length, and there is no multipath,
  no clock drift and no other station in the gaps. Study 3's accuracy is the best case, not a forecast
  for hardware.
- Every gap is exactly the guaranteed 16 us. Longer real gaps would leave more room for timing errors.
- During the search a packet can fall across two chunks; it is scored with the weights that got most of it.

## Files

| File | Role |
|---|---|
| `sync_design.m` | cases, timing errors, detector and sequence settings, pass marks |
| `sync_context.m`, `sync_jobs.m` | arrays, builds, pairs, loading; the 432 cases |
| `sync_stream.m` | the shipped link as one stretch of samples, cut at a random time, with a pause |
| `sync_score.m`, `sync_mean_loss.m` | the shipped scorer; a run's loss |
| `study1_timing.m`, `study1_fine.m` | gap MVDR's timing error |
| `max_sinr_chunks.m`, `study2_max_sinr.m` | max SINR on fixed chunks |
| `detect_packet_ends.m`, `study3_detection.m` | the packet-end detector and its errors |
| `start_sequence.m`, `study4_sequence.m`, `study4_restart.m` | the sequence (a prototype), its test, and the restart check |
| `run_sync_shard.m`, `sync_load.m`, `analyze_study1..4.m` | running and the tables above |
| `plot_timing.m` | draws `Milestone 8/docs/figures/gap_timing.png` (not in `make_figures`: it needs these results) |
| `test_sync.m` | T1: the same MER as `bench_run` packet by packet (to 4e-15 dB); T2: pause and start; T3: detector |

`results/` is gitignored. To repeat, with s = 1..4 in four MATLABs: `run_sync_shard(@study1_timing, s, 4)`
and the same for the other studies (about 11, 5, 2, 2, 6 and 2 minutes on R2020a), then the `analyze_` functions.
