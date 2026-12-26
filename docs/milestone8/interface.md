# Milestone 8: interface, configuration and outline (for the freeze)

**Approved by the user 2026-12-16 `[M8]`, with the two run-length checks added (§4, §8.6).**
This file is now frozen: the code is written against it, and any later change is noted here
first, with its date.

It builds on `plan.md`: decisions #1–#19 in §1, the answers in §7, and four answers given on
2026-12-16 for this spec:

| # | Topic | Answer |
|---|---|---|
| 20 | The methods' tuning constants (λ, block, quiet threshold, gap MVDR loading, T1) | An **advanced section of the config**: required keys, with the validated values in the shipped file. A result computed with any other value is flagged as outside the validated settings. |
| 21 | Directions | **Full (θ, φ)** for the signal and the jammer. |
| 22 | A jammer inside the signal's guard sector | **Warn and run.** The result is marked "jammer inside the main beam" in the GUI and in every export. |
| 23 | Calibration error | **Two settings:** the simulated hardware's errors (Setup) and the errors the loading rule assumes (calculator), with "copy from Setup". |

**Changed 2026-12-26 `[M8]`: what the SNR and JNR refer to.** A new required key, `power.reference: port |
isotropic` (shipped: `port`), holds for the single run, the sweep, the jammer map and the SNR top.
- `port`: as before, element-averaged at the ports; to compare algorithms. Same numbers as before.
- `isotropic`: what a 0 dBi antenna would receive; each array's gain counts; to compare arrays.
- `link_powers(model, pair, snr_db, jnr_db, reference)` holds both formulas. The names `snr_port_db` and
  `jnr_port_db` stay, though with `isotropic` they are not per port.
- The loading rule still works on the SNR at the port: `bench_loading` adds the mean element gain.
- `profile` gains `element_gain_dbi` and `array_gain_dbi`; `model` gains `power_is_assumed`.
- It replaces the jammer map's own `jammer_map.element_gain` (25 December: `real` = `isotropic`,
  `normalised` = `port`), so the map now opens per port as shipped.
- CSV: a sweep's level columns are `snr_isotropic_db`, `jnr_isotropic_db` with `isotropic`, unchanged with
  `port`; the map's `element_gain` column became `power_reference`, and `array_gain_dbi` was added.
- A file without the key is refused, with the line that keeps its results (`reference: port`); a sweep
  saved without it counts as `port`.

Section 8 lists the smaller choices this spec makes. Each one is open to change at approval.

---

## 1. Folder layout

```
Milestone 8/
  README.md                       what is here; start the app; run from source
  app/                            not_my_jam.exe, Run_not_my_jam.bat, RUNTIME.md (MATLAB Runtime
                                  R2026a with the Parallel Computing Toolbox add-on, product 35180)
  source/
    not_my_jam.m                  GUI entry point; the exe is built from it
    run_bench.m                   script entry point: config file in, results struct + report out
    bench_config.yaml             the shipped configuration (irregular_array_4, validated values)
    io/        read_config, write_config, validate_config, parse_cst_txt, parse_cst_ffs,
               load_element_patterns, load_cst_sweep, full_path (no Java: the exe has none)
    array/     array_load, steering, band_steering, fit_phase_centres, array_profile,
               angle_between, hardware_build, check_geometry
    sim/       wifi_numerology, qam_map, ofdm_modulate, ofdm_demodulate and qam_demap (tests
               only), jammer_lines, jammer_gate, link_segment, link_timeline, link_powers
    methods/   gap_mvdr_init, gap_mvdr_step, max_sinr_init, max_sinr_step, noise_floor,
               covariance_update, loading_rule, oracle_weights, plain_beam
    score/     score_prepare, score_packet, rate_table
    bench/     bench_single, bench_sweep, bench_run (one seed), bench_run_stats (its numbers),
               bench_preview, bench_dispatch, bench_summary, bench_loading, bench_params
               (the information rule: what each method is given), loading_calculator,
               loading_check_mc, export_csv, export_html
    gui/       NotMyJamApp (one class, one method group per tab; Setup in collapsible sections;
               File/View/Run/Help menus; dark theme on R2025a+; remembers its window in the
               MATLAB preferences group not_my_jam), gui_plots (theme-aware colours)
    tests/     run_all_tests, test_* (physics assertions, reproduction against the pre-work,
               the GUI driven headless), case_config, validation_report;
               reference/prework_reference.mat
  docs/                           HTML (offline, MathML) + PDF: index, glossary, max_sinr,
                                  gap_mvdr, simulator, user_guide, validation
  examples/                       irregular_array_4 (.ffs) and patchs_with_monopoles (V/m .txt),
                                  each with its CST sweep; three ideal arrays (synthetic_*, .ffs,
                                  carrier only); one example config per array
```

Each function is a clean copy of a research function, named in §9 (the shipped source no longer
names them: provenance lines removed on 2026-12-16 at the user's request). Nothing in `source/`
refers to `MATLAB/matlab_utils`, `antijam_clear` or `anti-jammer-OFDM`.

---

## 2. What travels between the parts

Every struct is built valid by one constructor or not at all (rewrite brief, §4.2). Every
function that returns weights or scores asserts that they are finite (trap 1).

| Struct | Built by | Holds | Who may see it |
|---|---|---|---|
| `config` | `read_config` + `validate_config` | The YAML file of §4, checked: every key present, types, ranges, cross-checks | everyone |
| `model` | `array_load` | What the receiver knows: element patterns on the full θ × φ grid, the band (measured CST sweep, or linear phase from fitted phase centres), carrier, `n_elements`, name | the methods |
| `truth` | `hardware_build(model, errors, seed)` | The simulated hardware: `model` with calibration errors applied (phase, gain, pattern noise with correlation length) | the simulator and the scorer only |
| `profile` | `array_profile(model, direction)` | At the signal direction: 3 dB beamwidths in θ and φ, `guard_deg` (half the wider), whether the direction is illuminated, element spread `s` toward it | the methods, the GUI, the loading rule |
| `link` | `link_timeline(config, model, truth, pair, seed)` (the clean `model` only converts the port SNR and JNR to powers, `link_powers`) | One sample clock: [gap \| packet] repeated, the jammer = spectrum × gate; `next()` returns one step | the bench loop |
| `step` | `link.next()` | `buffer` (n_el × (G + P)) for the methods; `gap_mask`, `packet_mask`, `data` for the scorer; `jammer`, the jammer's part of `buffer`, for the spectrograms (`replay_signals`) | buffer: methods; masks and data: scorer; jammer: the window only |
| `scorer` | `score_prepare(truth, link)` | The signal and jammer lines' steering per subcarrier, powers, numerology | the scorer |
| `result` | `bench_single` / `bench_sweep` | §5 | GUI, exports |

**The information rule, enforced by the bench loop.** A method gets only `buffer`, `model`,
its `params` and its own `state`. `params` holds configured quantities only. A method never
sees the jammer's direction, spectrum, gate, the simulated gap length or any mask.

---

## 3. The two methods: one interface

```
state                = gap_mvdr_init(model, params)
[weights, state, info] = gap_mvdr_step(state, buffer, model, params)

state                = max_sinr_init(model, params)
[weights, state, info] = max_sinr_step(state, buffer, model, params)
```

`buffer` runs from the end of the previous packet to the end of this one (n_el × (G + P)).
Both methods steer toward `params.signal` (θ, φ) with the model's band steering at the centre
frequency, and both normalise to w' e_s = 1. Each `step` asserts finite weights and the
normalisation (to 1e-9).

**Max SINR** (`max_sinr_*`): R ← λR + (1 − λ) X X'/n over the whole buffer; w ∝ (R + L σ² I)⁻¹ e_s,
with σ² the noise floor of R (`noise_floor`) and L the configured loading.

| `params` field | Unit | From config |
|---|---|---|
| `signal` | deg (θ, φ) | `geometry.signal` |
| `lambda` | – | `advanced.forgetting_lambda` |
| `loading` | noise-floor units | `methods.max_sinr_loading` (rule or value) |

`info`: `loading` used, `noise_floor`.

**Gap MVDR** (`gap_mvdr_*`), the shipped variant `gap_guard` + F3 + F1:
1. Cut the buffer into blocks; measure each block's power at the output of the previous packet's
   gap weights. A block is quiet when within `quiet_threshold_db` of the quietest.
2. The head (the first `min_idle` samples) always goes into R_in (F3). On a suspicious packet
   (the tail mostly quiet), only the head does (`gap_guard`).
3. R_in ← λ R_in + (1 − λ) (quiet blocks' covariance); w_gap ∝ (R_in + L_gap σ² I)⁻¹ e_s.
4. F1: a max SINR state runs beside it (whole buffer, `f1_loading`, same λ). If, in any block of
   the tail, the output power under w_gap exceeds that under w_ms by more than
   `f1_threshold_db`, this packet uses w_ms. R_in is updated as in step 3 either way.

| `params` field | Unit | From config |
|---|---|---|
| `signal` | deg (θ, φ) | `geometry.signal` |
| `lambda` | – | `advanced.forgetting_lambda` |
| `min_idle_samples` | samples | `link.min_idle_us` (a positive multiple of the block) |
| `block_samples` | samples | `advanced.block_us` |
| `quiet_threshold_db` | dB | `advanced.quiet_threshold_db` |
| `gap_loading` | noise-floor units | `advanced.gap_mvdr_loading` |
| `f1_threshold_db` | dB | `advanced.f1_threshold_db` |
| `f1_loading` | noise-floor units | the same loading as max SINR (rule or value) |

`info`, per packet: `quiet` (logical per block), `suspicious`, `f1_ratio_db` (the largest block
ratio), `f1_switched`, `used` (`'gap'` or `'max_sinr'`).

A configured `min_idle_us` of 0 means a continuous link: gap MVDR is not run (the GUI shows it
disabled with the reason), and max SINR is the method.

**References**, computed by the bench, never by a method: the oracle (`oracle_weights`, the
truth's jammer-on or jammer-off optimum per packet, as the pre-work scores it), the no-jammer
reference (the oracle at zero jammer power, scored without the jammer), and the plain beam
(`plain_beam`, the quiescent e_s / (e_s' e_s)).

---

## 4. The configuration file

YAML, read by a base-MATLAB reader (a clean copy of `matlab_utils/read_config_yaml`, same
subset) and written back with its comments by `write_config`. **Every key is required.**
`null` is a value with a stated meaning, never "use a default". `validate_config` names the
key and the rule for every error.

```yaml
# not_my_jam bench configuration. Every key is required; there are no defaults.
# Times are in microseconds at the Wi-Fi sample rate, 20 MS/s (1 us = 20 samples).
# Angles are in degrees, CST convention: theta from the z axis, phi from the x axis.

arrays:                             # one or more; the sweep shows one at a time
  - name: irregular_array_4
    folder: ../examples/irregular_array_4            # CST exports, one file per element (.txt or .ffs)
    sweep_folder: ../examples/irregular_array_4_sweep  # CST frequency sweep; null: linear-phase band
    component: Copol                # polarization component read from the exports
carrier_hz: 2.4e9                   # the channel's centre frequency

geometry:
  signal: {theta_deg: 30, phi_deg: 0}
  jammer: {theta_deg: 75, phi_deg: 0}
  pairs: null                       # sweep only. null: the pair above. Or a list of
                                    # [theta_s, phi_s, theta_j, phi_j]; each pair multiplies the run time

link:
  modulation_order: 64              # QAM order of the data subcarriers [validated: 64]
  data_symbols: 20                  # OFDM data symbols per packet; 20 gives an 88 us packet [validated: 20]
  gap_us: 16                        # the simulated idle time before each packet; 0: a continuous link
  min_idle_us: 16                   # what the receiver is told: the guaranteed quiet time before each
                                    # packet. 0: continuous link, max SINR only. A positive multiple of
                                    # advanced.block_us. Larger than gap_us: warned (gap MVDR then learns signal)

power:
  reference: port                   # 2026-12-26: what every SNR and JNR below refers to, port | isotropic
  snr_port_db: 20                   # signal power over the noise, as reference says
  jnr_port_db: 20                   # jammer power over the noise, likewise

jammer:
  spectrum: cw                      # cw | partial_band | barrage | chirp
  cw_offset_mhz: 3.28               # cw: the tone's offset from the carrier, |offset| < 10; else null
  band_mhz: null                    # partial_band: [low, high] inside [-10, 10]; else null
  chirp_width_mhz: null             # chirp: the width the tone sweeps, centred on the carrier; may exceed the channel; else null
  chirp_period_us: null             # chirp: the time one sweep takes, then it starts again; else null
  period_us: null                   # null: continuous. Else the pulse period
  duty: null                        # pulsed: the on-time share, in (0, 1]; else null
  phase_us: null                    # pulsed: start of the first pulse, or 'random' (drawn per seed); else null
  on_us: 0                          # switch-on time
  off_us: null                      # switch-off time; null: never

hardware:                           # the simulated hardware's calibration errors (the truth)
  phase_rms_deg: 1
  gain_rms_db: 0.5
  pattern_noise_db: -30
  pattern_correlation_deg: 20
  build_seeds: [20261104, 20261105, 20261106]  # one simulated build per run seed (run k uses build k);
                                    # null when every error is 0; else as many as run.seeds

methods:
  gap_mvdr: true
  max_sinr: true
  max_sinr_loading:                 # also F1's loading inside gap MVDR
    source: rule                    # rule: from snr_top_db and the assumed errors; value: the number below
    value: null                     # source value: L in noise-floor units; else null
    snr_top_db: 20                  # the top of the link's expected SNR range
    assumed:                        # the errors the rule assumes (loading calculator); not the simulated ones
      phase_rms_deg: 1
      gain_rms_db: 0.5
      pattern_noise_db: -30
      pattern_correlation_deg: 20   # used by the calculator's Monte-Carlo check only

run:
  seeds: [20260912, 7, 101]         # one run per seed per pair; the seeds of every study since September
  settle_packets: 30                # not scored; at least 3 / (1 - lambda) packets, else a warning
  scored_packets_min: 60
  jammer_periods_min: 3             # scored packets cover at least this many pulse periods
  packets_max: 1000                 # a run that would need more packets (settle + scored) is refused
                                    # before it starts; 1000 covers pulse periods up to about 30 ms

sweep:
  snr_port_db: [0, 5, 10, 15, 20]
  jnr_port_db: [-5, 0, 5, 10, 20, 30, 40]
  loading: fixed                    # fixed: the loading above in every cell; rule: the rule at each cell's SNR
  workers: 4                        # 0: a plain loop. More: a pool, when the Parallel Computing Toolbox is present

advanced:                           # [validated value]. Any other value flags every result
  forgetting_lambda: 0.9            # [0.9] both methods' memory, about 1/(1 - lambda) = 10 packets
  block_us: 4                       # [4] gap MVDR's detector block (80 samples, one OFDM symbol)
  quiet_threshold_db: 3             # [3] a block is quiet within this of the quietest
  gap_mvdr_loading: 1               # [1] gap MVDR's diagonal loading, in noise-floor units
  f1_threshold_db: 2                # [2] the per-packet check's switch threshold, per block
```

Cross-checks in `validate_config`, each with its own message:
- every time is a whole number of samples; `min_idle_us` and `gap_us` are multiples of `block_us`;
- `min_idle_us > gap_us` is a **warning**, not an error;
- the spectrum's own keys are set and the others are `null`; tones and bands lie inside ±10 MHz
  and, with a sweep folder, inside the swept band;
- `build_seeds` is `null` when all four hardware errors are 0, and otherwise as long as `run.seeds`;
- the jammer within the guard sector of the signal direction is a **warning**;
- a direction the array does not illuminate (`profile.is_illuminated` false) is an error;
- any `advanced` value other than the validated one is a **warning**, and sets
  `result.validated = false`;
- `settle_packets` below 3 / (1 − `forgetting_lambda`) (three memory lengths; 30 at the validated
  λ = 0.9) is a **warning**: scoring would start before the methods have settled;
- the derived run length (settle + scored, §8.6) above `packets_max` is an **error** raised before
  the run starts, naming both numbers and the pulse period that set them.

`write_config` writes every key with the comments of this schema. Comments a user added by hand
are not kept.

---

## 5. Results

**Single run** (`bench_single(config, warnings, model, workers, progress)`), one struct:

| Field | Size | Meaning |
|---|---|---|
| `config`, `validated`, `warnings` | | the config used, the advanced-values flag, every warning text |
| `array`, `profile`, `pair` | | the array's name, its profile at the pair (guard sector, beamwidths), [θs φs θj φj] |
| `loading`, `loading_detail` | | max SINR's loading and how it was set (rule: ε², s, SNR top) |
| `seeds`, `build_seeds` | 1 × runs | build k goes with seed k |
| `methods` | 1 × (m + 2) cell | names: the enabled methods, then `oracle`, `plain` |
| `mer_db`, `sinr_db`, `rate_mbps` | runs × packets × (m + 2) | every packet, the settle included |
| `scored` | 1 × packets logical | the packets after the settle: every statistic uses these only |
| `packet_end_us` | 1 × packets | end of each packet on the link's clock |
| `nojam_mer_db`, `nojam_sinr_db` | runs × 1 | the no-jammer reference, one per run |
| `jammed_share`, `gap_jammed_share` | runs × packets | share of the packet's (and of the gap's) samples with the jammer on |
| `info` | runs × 1 struct | gap MVDR's per-packet `quiet`, `suspicious`, `f1_ratio_db`, `f1_switched` |
| `weights` | n_el × packets × m × runs | for the beam display, the player and the CSV; `element_weights` gives each element's amplitude and phase |
| `oracle_weights` | n_el × packets × runs | the oracle scored on each packet (jammer on, off, or a chirp's own samples) |
| `stats` | runs × 1 | each run's numbers (`bench_run_stats`) |
| `summary` | struct | per method: median loss to the oracle and to no-jammer (and its p90); time to null after switch-on; mean per-packet rate and rate at the median MER |
| `cancelled`, `used_pool`, `seconds` | | the run's own record |

"Runs" are pairs × seeds, each seed with its own hardware build (as in every study: build k goes
with seed k); medians are over runs, as in every report so far.
**Time to null**: the time from switch-on until the gap to the oracle is ≤ 1 dB and stays there
for 5 packets (`NaN` with the reason if it never does).

**Sweep** (`bench_sweep(config, warnings, models, engine, workers, progress)`, engine
`'preview'` or `'simulate'`): per array ×
SNR × JNR × method (+ oracle, plain), the median over runs of MER, output SINR, both rate
measures, and the gaps to the oracle and to no-jammer; with the run count, the loading used
per cell, `validated`, and the warnings. Saved as `.mat`, reloadable, and exported as CSV.

**Exports.** CSV: one row per packet (single run) or per cell (sweep), units in the header. HTML
(single run): the summary, the warnings, the configuration, and the plots as embedded PNG.

---

## 6. The GUI

One window, four tabs, one config behind them (Load / Save / Save as). R2020a `uifigure`,
programmatic, like the tuner. Nothing loads until the user picks an array folder or a config.

1. **Setup**: every section of §4 except `sweep`. The array and both directions, with a
   live check: the guard sector, the angle between the directions, and the illumination check.
   The advanced section is collapsed and shows the validated value beside each key.
2. **Loading calculator**: the assumed errors ("copy from Setup"), the SNR top and the signal
   direction in; ε², ε and L = ε·N·SNR_top out, with the Monte-Carlo check beside the formula.
   It plots the window (signal cancellation level, loading, jammer eigenvalue against JNR) and the estimated
   loss against JNR for that loading. "Use this loading" sets `methods.max_sinr_loading`.
3. **Single run**: per-packet MER or SINR (toggle) for each method with the oracle, the plain
   beam and the no-jammer level; the jammer's on-share under it; gap MVDR's quiet blocks and F1
   switches as a strip. The beam display at a chosen packet: the θ–φ map of the adapted pattern
   in dB with the signal and jammer marked, and the two cuts through the signal direction. The
   summary table. Export CSV and HTML.
4. **Sweep**: SNR list × JNR list, the pairs list with a run-time estimate, workers, **Preview**
   (seconds) and **Simulate** (progress, cancel). Heatmaps per method, hover shows the numbers.
   Toggles: reference (oracle / no jammer), metric (MER / output SINR / rate), rate measure
   (mean per-packet / at the median MER), loading (fixed / rule per cell), array. Save, load,
   export CSV.

The status bar always shows the warnings in force ("jammer inside the main beam",
"advanced values outside the validated settings", "minimum idle time longer than the gap").

---

## 7. Tests

`tests/run_all_tests` runs everything in R2020a `-batch`, prints PASS / FAIL per check and exits
non-zero on any failure. Every check asserts finite values (trap 1).

- **Physics:** the oracle bounds every method; a jammer-free buffer gives the plain beam's gain;
  the null depth toward a steady CW jammer; gap MVDR's estimate holds no signal on a gapped link
  (its loss is the same at SNR 5 and 20 when F1 does not switch); w' e_s = 1.
- **Contract:** the shipped config validates; every missing key is a named error; the methods
  never receive a mask (the loop hands over the buffer only).
- **Reproduction** (plan §8 tolerance: the same seeds within 0.05 dB):
  - the steady replay at port SNR 0 / 5 / 20, both arrays, clean and combined: gap MVDR and max
    SINR at the rule per cell;
  - a W5 subset: one spectrum, one fast pulse, one locked and the 10 ms pulse cell per array;
  - F1–F3's synthetic checks (`test_fx`'s seven) and the SNR 25 / 30 no-switch check on one shard;
  - the calculator's ε² against W6's table, and the old Monte-Carlo L passed explicitly (#19).

---

## 8. Choices made in this spec (approve or change)

1. **Times in µs** in the config and the GUI (20 samples per µs); every time a whole number of
   samples; the gap and the minimum idle time multiples of the block (4 µs).
2. **A minimum idle time longer than the simulated gap is a warning, not an error**, so the bench
   can show what that misconfiguration costs (as with the main-beam warning, #22).
3. **F1 and F3 are always on**; F2 is not shipped and has no switch. Only the constants in
   `advanced` can be changed.
4. **Pulse phase**: a number, or `'random'` (drawn per seed, as in W5).
5. **Seeds** are listed in the config: the run seeds, and one hardware-build seed per run seed
   (build k goes with seed k, as in every study). The shipped values are the studies' own
   (20260912 / 7 / 101 and 20261104–06), so the shipped config reproduces the pre-work's runs.
   All-zero hardware errors means clean hardware and `build_seeds: null`.
6. **Run length is derived**: settle + max(`scored_packets_min`, `jammer_periods_min` × period),
   shown in the GUI before a run (rewrite brief, trap 2). Nothing in a run waits for convergence
   (each packet's weights are one closed-form solve), so every run ends. Two checks bound it:
   above `packets_max` the run is refused before it starts, and a settle shorter than three
   memory lengths, 3 / (1 − λ), is warned. The GUI shows the run count, the packets per run and
   an estimated time before Simulate and before a single run.
7. **Time to null**: ≤ 1 dB from the oracle (the W5 failure line) and held for 5 packets.
8. **Beam display**: the θ–φ map plus the two cuts through the signal direction.
9. **The sweep's pairs** are (θ_s, φ_s, θ_j, φ_j) rows; the default is the single pair in
   `geometry`.
10. **The analytic preview** is the steady state of each method's covariance (continuous jammer,
    no onset), scored by the same formulas as the simulation; it is labelled a preview, and its
    accuracy against the simulation is in `validation`.
11. **No band beyond the swept one**: with a sweep folder, a jammer line outside the swept
    frequencies is an error (the band model never extrapolates). Measured reason: between swept
    points the fitted curve matches CST to −79 dB (worst direction), the linear-phase model to only
    −34 dB at the channel edge, and a polynomial was never tested beyond its points. The message
    names the two ways out: export a sweep that covers the channel, or set `sweep_folder: null`
    (linear phase over the whole band). Both example sweeps cover 2390–2410 MHz, the whole channel.
12. **Port SNR and JNR** are per element port, element-averaged, as in every study. (2026-12-26: with
    `power.reference: port`, the shipped value.)

---

## 9. Where each function comes from

| New | Clean copy of | Notes |
|---|---|---|
| `io/read_config` | `matlab_utils/read_config_yaml` | same subset |
| `io/parse_cst_txt`, `parse_cst_ffs`, `load_element_patterns` | `matlab_utils/parse_cst_file`, `parse_ffs_file`, `load_element_patterns` | with the 2026-12-12 gain-unit fix |
| `io/load_cst_sweep` | `anti-jammer-OFDM/load_ffs_sweep` | |
| `array/array_load` | `antijam_clear/make_array`, `load_array`, `load_ffs_array`; `add_wideband_geometry`, `add_sweep_patterns`, `load_measured_band_array` | no cached files: phase centres fitted at load when there is no sweep |
| `array/steering`, `band_steering` | `antijam_clear/steering_vector`, `anti-jammer-OFDM/wideband_steering` | |
| `array/fit_phase_centres` | `estimate_phase_centres` | |
| `array/array_profile` | `antijam_clear/array_profile` (+ `matlab_utils/compute_hpbw`) | guard = half the wider beamwidth |
| `array/hardware_build` | `perturb_array_patterns` | |
| `array/array_at_directions` | new | the array at some pairs' directions only, so that a build takes milliseconds |
| `sim/*` | `wifi_numerology`, `qam_map`, `ofdm_modulate`, `ofdm_demodulate`, `make_ofdm_scenario`, `jammer_gate_mask`, `m8_prework/timeline_segment`, `link_timeline` | same random-stream order, so the same seeds give the same packets |
| `methods/gap_mvdr_*` | `agnostic_beamformer` (`gap_guard`, `f3`, `f1`, `block_max`) | the other modes, the fallback and F2 are not copied |
| `methods/max_sinr_*` | `m8_prework/max_sinr_buffer`, `antijam_clear/max_sinr_weights` | |
| `methods/noise_floor`, `oracle_weights`, `plain_beam` | `antijam_clear/noise_floor_power`, `wideband_oracles`, `quiescent_weights` | |
| `methods/loading_rule` | `m8_prework/w6_eps_table` (the formula) | |
| `score/*` | `m8_prework/m8_score` | |
| `bench/bench_run`, `bench_run_stats`, `bench_single` | `m8_prework/m8_loop` + `w5_shard`'s per-run body; `analyze_w5` (the statistics) | one seed per `bench_run` |
| `bench/bench_dispatch` | `m8_prework/w0_pool/pool_smoke` | pool when available, loop otherwise, same seeds both ways |

---

## 10. The description's outline

As in plan §5, with the pre-work's conclusions folded in, not as a separate report:
- `gap_mvdr`: the detector (blocks, the quiet test), the head and F3, the suspicious packet, the
  per-packet check (F1) and its threshold, memory λ, and where it fails (a jammer that stays out
  of the quiet time when weak on a strong link; slow pulses; the held null), with the measured
  numbers of plan §8.
- `max_sinr`: also the measured cost above SNR 20.
- `user_guide`: the minimum idle time setting and what a wrong value costs; the advanced section
  and what "outside the validated settings" means.
- The glossary adds: per-packet check, head and tail, minimum idle time, validated settings, guard
  sector (in θ, φ), angle between directions.
