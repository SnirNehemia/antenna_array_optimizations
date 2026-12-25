# `chirp_study/`: the two methods against a chirp jammer `[CHIRP]`

Written 2026-12-24. Question: how do gap MVDR and max SINR, as shipped in `Milestone 8/`, handle a
chirp jammer? This folder only measures. It uses the shipped link, methods and scorer from
`Milestone 8/source` and changes nothing there.

A **chirp jammer** is one tone whose frequency sweeps from low to high and starts again. It is
described by the width swept, the time per sweep (the period) and the shape (sawtooth or triangle).

## Where the jammer numbers come from

Mitch et al., [Signal Characteristics of Civil GPS Jammers](https://radionavlab.ae.utexas.edu/images/stories/files/papers/Signal%20Characteristics%20Civil%20GPS%20Jammers_Mitch.pdf),
Table 1 and conclusions, read from the paper. 18 real jammers were measured:

- all 18 sweep a tone, and most are chirps;
- the period is 1 to 27 us, about 9 us on average;
- the width is mostly under 20 MHz; jammers 1 and 2 cover about 57 and 63 MHz, and at least one
  more exceeds the paper's 62.5 MHz recorder.

These are GPS-band units. No measured table for 2.4 GHz jammers was found, so the 100 MHz sweep
(enough to cover the whole Wi-Fi band) is an assumption. The `stress` rows are slower than anything
measured, or repeat exactly with our packets. They look for the breaking point and are not typical.

## Setup

Both example arrays, port SNR 5 / 20, port JNR 10 / 20 / 40, 8 direction pairs x 3 hardware builds
with calibration errors (24 runs per cell), 30 settle + 60 scored packets. Max SINR's loading is the
shipped rule for an SNR top of 20 dB. JNR is the tone's power **while it is inside the 20 MHz
channel**. A sweep wider than the channel therefore arrives as short pulses.

The oracle here is chosen per packet from the jammer's exact samples in it. On slow sweeps it follows
the sweep, so it is a harder yardstick than the shipped one.

## Result: loss to the oracle (dB)

Each value is the worst cell's median. A cell fails above 1 dB; there are 12 cells per row.

| Jammer | Family | gap MVDR | fails | max SINR | fails | no nulling |
|---|---|---|---|---|---|---|
| CW tone (shipped) | reference | 0.07 | 0 | 6.34 | 10 | 42.2 |
| barrage (shipped) | reference | 0.04 | 0 | 5.63 | 12 | 38.7 |
| **20 MHz in 9 us (typical)** | measured | **0.04** | 0 | **5.73** | 12 | 38.7 |
| 10 MHz in 9 us | measured | 0.34 | 0 | 6.06 | 12 | 39.9 |
| 20 MHz in 1 us, triangle | measured | 0.12 | 0 | 6.27 | 12 | 39.1 |
| 20 MHz in 27 us | measured | 0.04 | 0 | 5.64 | 12 | 38.7 |
| 60 MHz in 27 us | measured | 0.09 | 0 | 5.05 | 11 | 34.5 |
| 100 MHz in 9 us | assumed | 0.13 | 0 | 5.30 | 10 | 32.7 |
| 20 MHz in 104 us, packet-locked | stress | 2.40 | 4 | 5.82 | 12 | 38.5 |
| 20 MHz in 1 ms | stress | 1.99 | 2 | 5.68 | 12 | 40.6 |
| 100 MHz in 100 us | stress | 0.37 | 0 | 5.58 | 10 | 33.0 |
| 100 MHz in 104 us, packet-locked | stress | 1.41 | 2 | 2.53 | 6 | about 0 (note) |
| 100 MHz in 1 ms | stress | 1.97 | 6 | 5.53 | 12 | 34.7 |

Note: at two of that row's three start times the jammer falls mostly in the gap and hardly touches the
packets, so its medians say little. Use the scan below.

1. **Gap MVDR handles every measured or assumed chirp.** Over those 1,728 runs the largest single
   loss is 0.40 dB.
2. **A fast chirp behaves like barrage.** Several sweeps fit in one packet, so both methods see the
   whole channel jammed from one direction. The numbers match the barrage row.
3. **Max SINR loses as much as it does to CW or barrage.** Its loss comes from the calibration errors
   and its loading, not from the chirp.
4. **Gap MVDR weakens when the gap does not show it the jammer the packet gets.** Either the 16 us
   gap sees only a slice of a slow sweep, or a wide sweep crosses the channel only during packets.

### The packet-locked rows, by start time (`run_locked_scan`)

The study has three start times (one per seed), too few for a sweep that repeats with the packets.
The scan uses 26, at SNR 20, with 2 pairs and 1 build per array. Values are median / worst run, dB.

| Jammer | JNR | Jammer reaches | Runs | gap MVDR | max SINR |
|---|---|---|---|---|---|
| 20 MHz in 104 us | 20 | gap and packet | 104 | 0.07 / 0.56 | 4.02 / 5.85 |
| 20 MHz in 104 us | 40 | gap and packet | 104 | 3.49 / 9.17 | 3.96 / 6.47 |
| 100 MHz in 104 us | 20 | gap and packet | 36 | 0.06 / 0.25 | 3.35 / 9.06 |
| 100 MHz in 104 us | 20 | packet only | 68 | **12.70 / 15.18** | 6.81 / 9.33 |
| 100 MHz in 104 us | 40 | gap and packet | 36 | 0.48 / 3.51 | 2.46 / 3.35 |
| 100 MHz in 104 us | 40 | packet only | 68 | 2.89 / 3.35 | 2.89 / 3.35 |

"Packet only" is the limit already known for frame-locked pulses. The per-packet check catches it at
JNR 40 (it switches on every packet) and mostly misses it at JNR 20 (12 % of packets).

## Checks (`test_chirp(1)`, `test_chirp(2)`): all pass

- T1: the waveform's frequency follows the sweep, through the restarts too.
- T2: the scorer equals the shipped `score_packet` on a tone (4e-15 dB).
- T3: a chirp of no width gives the shipped CW run: oracle and plain beam to 2e-8 dB, gap MVDR to
  0.013 dB, max SINR to 0.05 dB on average over 6 seeds.
- T4: demodulating the packets gives the analytic MER as well as it does for a tone (within 0.02 dB).

**A finding about the shipped simulator, not the chirp.** On patchs_with_monopoles at SNR 20 the
analytic MER is 0.13 to 0.25 dB better than demodulating the packets (gap MVDR, 8 pairs, one seed and
build), with the shipped CW jammer and with no jammer at all. The shipped test P5 checks only
irregular_array_4, where the two agree to about 0.02 dB. The cause was not traced. Losses to the
oracle are differences of the same score, so they are little affected.

## Simplifications

- The receiver's channel filter is ideal: the tone is in the channel or not.
- The sweep is perfectly linear and regular. 7 of the 18 measured jammers had irregularities.
- The weights are applied to the packet they were computed from, as everywhere in the bench.

## Files

| File | Role |
|---|---|
| `chirp_design.m` | the jammers, powers and run length |
| `chirp_waveform.m` | the swept tone at any sample of the link's clock |
| `chirp_run.m` | one run: the shipped link and methods with the chirp added |
| `chirp_score.m` | MER / SINR from the jammer's actual samples |
| `chirp_context.m`, `chirp_config.m` | arrays, builds, pairs, loading; the configuration |
| `run_chirp_study.m`, `analyze_chirp.m` | the 3,744 runs and their tables |
| `run_locked_scan.m` | the packet-locked sweeps by start time (416 runs) |
| `test_chirp.m` | the checks |
| `weights_over_time.png` | one recorded run's weights as the chirp switches on |

`results/` is gitignored. To repeat: `run_chirp_study(4, 'chirp_all', 1:13)`, then
`analyze_chirp('chirp_all')` and `run_locked_scan(4)`.
