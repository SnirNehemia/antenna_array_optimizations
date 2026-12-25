# not_my_jam: anti-jam beamforming for packet links

This package holds two adaptive beamforming methods that protect a link from a jammer, the
description of both, and a test bench that runs them on your own array exports. An adaptive
array points its beam at the wanted signal and puts a null on the jammer; the two methods differ
in where they learn the jammer.

- **[Gap MVDR](gap_mvdr.html)** ([[gap MVDR|glossary]]) learns the jammer in the idle time between packets, when the
  wanted transmitter is silent and the jammer is not. Its estimate never holds the signal, so it
  has no loading to tune and cannot cancel the signal. It needs idle time on the link.
- **[Max SINR](max_sinr.html)** ([[max SINR|glossary]]) learns from everything received. It works on any link, also one
  that never goes quiet, but it must be told the top of the link's SNR range and the units'
  calibration accuracy, which set its [[diagonal loading]].

Both take the same inputs (the array's samples and its model) and return one weight vector per
packet. Neither is tied to Wi-Fi: they use no preamble, pilot or frame structure. The bench uses
20 MHz Wi-Fi (802.11a/g) as its validated test waveform, because its MER and data rates are a
familiar yardstick; any other OFDM link can be configured (wider Wi-Fi channels are presets).

---

## The pages

| Page | What it explains |
|---|---|
| [Gap MVDR](gap_mvdr.html) | Why learning in the gap works, the detector step by step, the per-packet check, measured performance, where it fails |
| [Max SINR](max_sinr.html) | The method, signal cancellation, the loading window, the loading rule, the cost of a wrong setting, measured performance |
| [The simulator](simulator.html) | The link, the jammer, the array and hardware models, the score (MER, output SINR, rate), the references, the preview |
| [User guide](user_guide.html) | Starting the app, the five tabs, the configuration file, your own CST exports, running from a script |
| [Preparing your arrays](inputs.html) | What to export from CST, the file names and folders, what the bench checks, why no S-parameters |
| [Reading the figures](figures.html) | Every plot of the app, one page each: what it is for, its controls, how to read it |
| [Validation](validation.html) | The tests, and the table showing that the bench reproduces our measured numbers |
| [Glossary](glossary.html) | Every term, symbol and unit |

---

## What is in the package

```
Milestone 8/
  README.md        how to start
  app/             not_my_jam.exe and Run_not_my_jam.bat (needs the free MATLAB Runtime R2026a)
  source/          the MATLAB source: not_my_jam.m (the app), run_bench.m (scripts),
                   bench_config.yaml (the shipped configuration), and one folder per part:
                   io, array, sim, methods, score, bench, gui, tests
  docs/            these pages, in HTML and PDF, and figures/make_figures.m that draws their figures
  examples/        two arrays with their CST frequency sweeps, three ideal textbook arrays
                   (computed, carrier only), and one configuration per array
```

The source runs on base MATLAB R2020a or newer with no toolboxes; with the Parallel Computing
Toolbox, runs and sweeps use a pool of workers. The app runs on the MATLAB Runtime R2026a. The
methods themselves are `source/methods/gap_mvdr_step.m` and `source/methods/max_sinr_step.m`.

---

## Which method for which link

| What each method needs | Gap MVDR | Max SINR |
|---|---|---|
| The array model (your CST exports) | needed | needed |
| The direction of the wanted signal | needed | needed |
| Idle time on the link, with the jammer still on during it | needed | no |
| The top of the expected SNR range | for its per-packet check | needed |
| The calibration accuracy of the units | for its per-packet check | needed |
| The jammer's direction or power | no | no |

Most packet links (Wi-Fi, any half-duplex or time-slotted radio) leave idle time before each
transmission: use gap MVDR, and set the link's guaranteed [[minimum idle time]]. A link that
transmits continuously uses max SINR (`min_idle_us: 0`).

---

## What was measured

Median loss against the [[oracle]] (the best weights possible, computed from the truth), port
SNR and JNR per element, the two CST example arrays, hardware with calibration errors (1° phase,
0.5 dB gain, −30 dB pattern noise) unless stated:

- **Continuous jammer:** gap MVDR within 0.30 dB in all 48 cells at SNR 5 and 20 (12 direction
  pairs × 3 seeds or builds each, JNR −5 to 40), and within 0.3 dB at SNR 25 and 30. Max SINR at
  its rule's loading loses 2.3–6.4 dB on irregular_array_4 at SNR 20, up to 9.6 and 15 dB at SNR
  25 and 30.
- **Any jammer spectrum inside the channel** (a tone on or between subcarriers, a partial band,
  the whole band): gap MVDR within 0.07 dB.
- **A chirp jammer**, a tone that sweeps the channel, as real jammers do: gap MVDR within 0.04 dB
  for the typical one (20 MHz in 9 µs), and within 0.34 dB for the others from 1 to 27 µs per sweep.
- **Pulsed jammers** from 8 µs to 10 ms apart, any duty: gap MVDR within 0.7 dB up to 100 µs
  apart; slow pulses (1–10 ms apart) cost up to 3.8 dB at SNR 20, about as much as max SINR or
  less.
- **A jammer switching on:** gap MVDR 0.02 dB over the jammed packets.

**Limits.** Gap MVDR's weak spot is a jammer that stays out of the idle time, such as one keyed
by the packets: at JNR 10–20 on a strong link (SNR 20) it loses 1.4–16.6 dB where max SINR loses
2.0–6.4 dB; from JNR 40, or at SNR 5 from JNR 20, its per-packet check catches it. Not in scope:
several jammers, frequency-hopping jammers, jammers outside the link's channel, packet timing and
frequency synchronisation (assumed perfect), and a real-time or hardware implementation.

The [Validation](validation.html) page shows the bench reproducing these numbers.

---

## Start here

- **The app:** run `app\Run_not_my_jam.bat`. It opens the shipped configuration; see the
  [User guide](user_guide.html).
- **From MATLAB:** in `source/`, run `not_my_jam`.
- **From a script:** `run_bench('bench_config.yaml', 'single', 'results')`.
- **The tests:** in `source/tests/`, `run_all_tests('../../examples')`.
