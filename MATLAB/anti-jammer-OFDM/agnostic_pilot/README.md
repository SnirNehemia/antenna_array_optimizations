# `agnostic_pilot/`: learning the jammer without the signal, and without knowing the protocol

Pilot of 2026-12-09. Wi-Fi is only the test waveform; the goal is a flow for general
communication protocols. So the preamble pilot's MVDR, which needs a known training field,
is a plug-in, not the core. This pilot tests two protocol-agnostic ways to get a
covariance with **no wanted signal in it**. It reads the parent folder (`../`),
`../loading_window/`, `../preamble_pilot/` and `antijam_clear`, and changes none of them.
Results go to `agnostic_pilot/results/`, which is gitignored.

## Why a signal-free covariance

Max SINR puts the wanted signal into its covariance. Any error in the model's steering
vector `e_s` then makes it cancel part of the signal, and the loading that prevents this
also hides moderate jammers. An MVDR whose covariance holds only jammer plus noise has
nothing to cancel. It can run at L = 1 with the model's `e_s`, exactly the input max SINR
already uses.

## The modes (`agnostic_beamformer.m`)

| mode | where the jammer-only covariance comes from | needs |
|---|---|---|
| `gap` | the silence before each packet (16 µs, 320 samples, Wi-Fi's shortest idle time). A power detector on the **previous weights' output** (carrier sense after the combiner) marks 80-sample blocks within 3 dB of the quietest block as silent | a link that is not always on: any half-duplex or bursty protocol |
| `gap_ideal` | the gap's blocks exactly. **Diagnostic**: detector errors vs the method | — |
| `spectral` | the jammer's own FFT bins (Blackman–Harris, 64 points, 50 % overlap): bins more than 6 dB above the median; the covariance of the "typical" bins (signal plus noise) is subtracted from each jammer bin | a jammer narrower than the signal. Not barrage. Not a jammer weaker than the signal's per-bin level |

All three: `w = (R_in + L σ² I)⁻¹ e_s`, L = 1, `w' e_s = 1`, memory λ = 0.9 as the loop.

Found while building it (unit test T2): with a rectangular FFT window a 40 dB tone leaks
over the whole band, the "typical" bins hold jammer and lack the signal, and the subtraction
leaves signal in `R_in`: 5.5 dB lost. The Blackman–Harris window brings it to 0.6 dB.

## Files

| File | Role |
|---|---|
| `agnostic_beamformer.m` | The three modes, as a stateful `run_ofdm_closed_loop` extra approach; detector variants `gap_abs`, `gap_edge` added 2026-12-13, `gap_flush` 2026-12-14 |
| `gap_source.m` | The simulator side: the gap before packet k (jammer with packet k's state, plus noise), from `simulate_ofdm_packet` with the signal's power at zero and its own random stream, so the packets stay paired with E2 / E3 |
| `agnostic_extras.m` | The contestants `gap_l1`, `gap_ideal_l1`, `spectral_l1`; fresh state per run |
| `test_agnostic_beamformer.m` | Synthetic 8-element checks: spectral finds a 40 dB tone and nothing without one; at 2° / 0.5 dB hardware error max SINR (L = 1) loses 30 dB while gap / gap_ideal / spectral stay within 1 dB; the detector is exact at SNR 20 / JNR 20; no loss without a jammer. 9/9 PASS |
| `agnostic_steady_shard.m`, `agnostic_onset_shard.m` | E2 and E3 replayed packet for packet, as the preamble pilot's shards; the built-in columns are checked equal to E2 / E3's stored files |
| `analyze_agnostic_pilot.m` | As `analyze_preamble_pilot`, plus the preamble pilot's `mvdr_l1` / `mmse_l1` columns for comparison, and the detector / spectral diagnostics |
| `run_pilot_chain.sh` | Runs shards one after another in a batch MATLAB (four chains at most) |
| `scheduled_gap_source.m` | [2026-12-13] As `gap_source`, with the jammer's gap schedule given per gap (`gap_on`) and pulses shorter than a gap on one time line with the packets (the pulse period must divide the gap) |
| `gating_design.m`, `gating_shard.m`, `run_gating_chain.sh` | [2026-12-13] The gap-detector stress study: three studies, 28 cells per array, E3's 8 pairs x 6 variants |
| `test_gating.m` | [2026-12-13] The gap's pulses fall on the packet clock (two offsets, 0 samples differ); the `gap_on` schedule is followed. 3/3 PASS |
| `analyze_gating.m` | [2026-12-13] Tables; writes `results/gating_summary.{mat,json}` |

## Results (2026-12-09, all 1,728 E2 cases and 192 E3 onset runs; `analyze_agnostic_pilot`)

Median gap to the one-weight wideband oracle, dB, SNR 20, C2-combined hardware (the hard
cell for max SINR):

| array | JNR | max SINR, D5 rule | preamble MVDR L1 | **gap L1** | gap, ideal timing | spectral L1 |
|---|---|---|---|---|---|---|
| irr4 | −5 / 0 / 5 / 10 | 4.2 / 4.9 / 6.2 / 6.9 | ≤ 0.07 | **≤ 0.09** | ≤ 0.09 | 0.8 / 2.5 / 5.6 / 9.8 |
| irr4 | 20 / 40 | 5.2 / 3.5 | 0.01 / 0.01 | **0.02 / 0.76** | 0.02 / 0.02 | 0.29 / 0.43 |
| patchs | −5 / 0 / 5 / 10 | 3.9 / 4.4 / 5.7 / 6.5 | 0.22–0.41 | **0.08–0.30** | 0.08–0.30 | 1.4 / 4.0 / 7.9 / 12.4 |
| patchs | 20 / 40 | 4.4 / 2.6 | 0.15 / 0.15 | **0.02 / 0.11** | 0.02 / 0.01 | 0.14 / 0.17 |

- **Gap MVDR closes the closed band.** Over all 48 steady cells (2 arrays × 2 SNR × 2
  hardware × 6 JNR), its median gap is at most 0.30 dB except for one cell, irr4 SNR 20
  combined J40: 0.76 dB median, 0.97 dB p90. Ideal timing gives 0.02 dB there; the cause
  of the difference was found on 2026-12-13: one mislabelled first packet (see the stress study below); `gap_flush` brings it to 0.02 dB (2026-12-14). Without a training field, gap MVDR is within
  0.1 dB of preamble MVDR or better in every other cell; on patchs it is better by up to
  0.25 dB. Its
  diagnostics: 100 % of the gap's blocks taken as silent, and 0.00 of the packet's blocks
  (mean, rounded) in every cell.
- **Spectral finds only jammers above the signal's per-bin level.** It detects JNR ≥ 0 at
  SNR 5, and JNR ≥ 20 at SNR 20. Below that it gives the plain beam, losing as much as no
  nulling. Above it, it is within 0.4 dB of the oracle.
- **Onset** (mean gap over the first 10 jammed packets, same latency): gap 0.1–0.2 dB in
  every cell except irr4 J40 combined, 3.8 dB and 8 packets to settle. There, the detector
  measures power through the previous, pre-onset weights, so it needs a few packets to
  bootstrap. Ideal timing gives 0.0 dB. For comparison, max SINR at the rule:
  0.5–8.1 dB; in the J20 cells it takes 11 or more packets to settle, or never does.

## Gap-detector stress study (2026-12-13; 2,688 runs; `analyze_gating`)

Two questions from review: (1) what if the jammer is not cleanly in the quiet blocks, and
(2) what if the jammer is so strong that quietest + 3 dB takes in the signal blocks? Four
detectors, all MVDR at L = 1 (`agnostic_beamformer`):
`gap` (as the pilot), `gap_abs` (absolute threshold: output noise sigma^2 ||w_prev||^2 + 3 dB),
`gap_edge` (relative threshold, but every block before the last quiet block is silent: the
packet is the final busy stretch), `gap_ideal` (diagnostic). Port SNR 20 unless stated,
JNR is the power while on; "gap" below = median loss to the oracle, dB.

- **`gap_abs` is useless.** Through weights that do not yet null it, the jammer is above the
  noise too, so no jammed block is ever silent: it loses as much as no nulling (20-42 dB) even
  against a continuous jammer. Kept only as the record of a wrong idea.
- **Sparse: jammer in every packet, in a fraction q of the gaps.** The memory carries the
  null between sightings. q >= 0.25: <= 0.25 dB everywhere. q = 0.1: J40 <= 0.08 dB (irr4
  combined 0.37, its baseline); J20 0.34-0.37 dB (irr4), 1.5 dB (patchs, p90 2.1): a weaker
  jammer fades out of R_in sooner. **q = 0 (reactive jammer, never in a gap): every gap method,
  ideal included, is the plain beam, 20-42 dB lost.** Max SINR L30 and detect & null are
  unaffected (0.1-6 dB, as without gating): they are the fallback.
- **Pulse: CW pulses, period 320 samples = the gap, duty 0.1-1.** At every duty below 1,
  `gap` deadlocks: the jammer-off blocks set the threshold, the jammer-on blocks are rejected,
  R_in never sees the jammer: the plain beam, 9-41 dB lost (silent share of the gap = the
  jammer-off share). **`gap_edge` equals `gap_ideal` at every duty: <= 0.03 dB.** At duty 1
  all three equal the pilot's `gap`.
- **Onset, port SNR 5 / 20 x JNR 20 / 30 / 40 / 50.** `gap_edge` = `gap`. Clean hardware,
  and SNR 5 on either hardware: first-10-packet loss <= 0.3 dB, settles at once. Combined
  hardware at SNR 20 and JNR >= 30: first 10 packets 2.5-3.9 dB (irr4, settles in 4-8 packets)
  and 1.0-1.1 dB (patchs); mean over the 60-packet on segment 0.55-0.95 / 0.21 dB, against
  0.02 / 0.01 with ideal timing. It always settles (max SINR L30 never does in those irr4
  cells).
- **Mechanism, traced per packet** (irr4 J40 combined): only the FIRST jammed packet is
  mislabelled (91 % of its blocks taken as silent: the jammer swamps the signal at the
  pre-onset weights' output). Every later packet is labelled exactly (0.00). But that one
  packet puts the signal into R_in, and with the hardware's steering error MVDR at L = 1
  cancels it; it fades at lambda = 0.9, about 0.45 dB per packet: 6.7 dB at onset, 2.1 after
  10, 0.44 after 20, 0.1 after 30. Needs high SNR (the signal term in R_in) and a steering
  error; JNR above ~30 dB does not make it worse.
- **This explains the pilot's open cell** (irr4 SNR 20 combined J40, 0.76 dB vs 0.02 ideal):
  there the jammer is on from packet 1, so packet 1 is mislabelled and scoring from packet 30
  falls inside the tail (2.8 dB at packet 30, 0.14 at 50).
### The flush, `gap_flush` (2026-12-14; all 56 shards re-run, v1 in `results/gating_v1/`)

`gap_edge`, plus: a packet with more than half its blocks silent is **suspicious**; the next
packet that is not suspicious rebuilds R_in from its own silent blocks alone (the old R_in,
with the signal from the mislabelled packet, is discarded).

- **Onset: it works.** The tail goes. Combined hardware, SNR 20, JNR 30-50, median over the
  on segment: irr4 0.55-0.95 -> **0.11-0.15 dB**, patchs 0.21 -> **0.05-0.06 dB** (ideal
  0.01-0.02). First 10 packets: irr4 2.5-3.9 -> 0.6-0.7 dB, settled after 1 packet
  (was 4-8); patchs 1.0 -> 0.3 dB. All that is left is the first jammed packet itself.
- **The pilot's open cell closes:** jammer on from packet 1 (sparse q = 1, pulse duty 1),
  irr4 J40 combined: 0.34 / 0.62 dB -> **0.02 dB**, equal to ideal timing.
- **Pulse: no change** (= `gap_edge` = ideal, <= 0.03 dB at every duty). No false flush.
- **Sparse at J40, q = 0.1-0.5: the flush breaks it. 37-42 dB lost, the plain beam**
  (`gap_edge` 0.00-0.37). J20 and q = 1 / q = 0 are unaffected. Traced per packet (irr4
  q = 0.5): a packet whose gap held no jammer is not suspicious, so it triggers the
  rebuild; its silent blocks hold only noise; R_in = noise, the null is gone, and the
  next packet is all jammer at the output, so it is suspicious again. The loop alternates
  every packet: ~39 dB lost after a jammer-free gap, ~1 dB after a jammed one. At J20 the
  signal still stands out of the un-nulled packet, so no packet is suspicious and the
  loop never starts. **The flush assumes that the rebuilding packet's quiet blocks hold the
  jammer; a sparse jammer breaks that.**
- **Not adopted as it is.** Proposed instead, no code yet: on a suspicious packet, update
  R_in from **its gap blocks only** (never its packet blocks), and never discard the old
  R_in. That keeps the onset gain (the first jammed packet's gap holds the jammer and no
  signal) and cannot erase a null with a noise-only rebuild.
- Still not tried: a longer memory for the gap R_in against sparse jammers; a trigger to
  fall back to max SINR when the gaps hold no jammer but the packets do (reactive jammer).

## Assumptions, stated

- Every packet is preceded by a 16 µs gap in which the wanted transmitter is silent and
  the jammer keeps its state. Real traffic usually leaves more.
- Perfect packet timing and no frequency offset, as in the whole OFDM study.
- The jammer is a CW tone (E2 / E3). Spectral is not expected to work against barrage.

## To regenerate

```matlab
test_agnostic_beamformer
agnostic_steady_shard(1, 2); agnostic_steady_shard(1, 4);   % irr4, SNR 5 / 20
agnostic_steady_shard(2, 2); agnostic_steady_shard(2, 4);   % patchs
agnostic_onset_shard(1, 2);  agnostic_onset_shard(1, 3);    % J20 / J40
agnostic_onset_shard(2, 2);  agnostic_onset_shard(2, 3);
analyze_agnostic_pilot

% gating study (or: run_gating_chain.sh array:study:cell ..., four chains)
test_gating
for a = 1:2, for s = {'sparse', 'pulse'}, for c = 1:10, gating_shard(a, s{1}, c); end, end, end
for a = 1:2, for c = 1:8, gating_shard(a, 'onset', c); end, end
analyze_gating
```
