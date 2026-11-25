# `anti-jammer-OFDM` — the antijam_clear approaches on a 20 MHz Wi-Fi signal

Customer request: test the anti-jam approaches on OFDM signals, without MATLAB
toolboxes. Base MATLAB only (R2020a).

## What is being tested

Both antijam_clear approaches form **one complex weight per element**. That puts
a perfect null at one frequency. Across a 20 MHz band (0.8% of 2.4 GHz) the
jammer's steering vector rotates by the aperture delay, so a single-weight null
can fill in at the band edges. That is the only way OFDM can break these
algorithms. The waveform itself is not the issue: spatially, an OFDM signal is
just a wideband, near-Gaussian process.

So this is a **bandwidth test, read out with OFDM metrics**. The algorithms
(`detect_jammer`, `detect_and_null`, `max_sinr_weights`) and their tuning are
called **unmodified** from `../antijam_clear`. This folder adds only:

| File | Role |
|---|---|
| `estimate_phase_centres.m` | Fits each element's position from its own pattern phase (the exports state no positions) |
| `load_ffs_sweep.m` | One component of an array at every frequency of a CST sweep: `.ffs` (`data/Sparse_sweep`; checks header frequency, grid and phase reference) or `.txt` (`data/patchs_with_monopoles_sweep`; frequency from the file name, grid check only) |
| `run_sweep_validation.m` | Scores the linear-phase model and two CST-interpolating predictors against the sweep; writes `results/sweep_validation.json` |
| `wideband_steering.m` | The band model. Default: the linear-phase approximation `e_n(f) = e_n(f0)·exp(j2π(f−f0)/f0 · d_n·u)`. If the array carries a CST sweep (below), the measured element vectors interpolated in frequency instead; offsets outside the sweep are an error |
| `add_sweep_patterns.m` | Attaches a sweep from `load_ffs_sweep` to an array (after `add_wideband_geometry`); checks carrier, grid, and that its carrier pattern is the array's. `rmfield(array, {'sweep_patterns','sweep_offsets_hz'})` restores the linear-phase model |
| `test_sweep_steering.m` | Regression (offset 0 = `steering_vector`), node exactness, held-out accuracy, guards |
| `run_sweep_ab_study.m` | MER of every approach on both swept arrays (irregular_array_4, patchs_with_monopoles) under linear-phase vs measured band, incl. the linear weights scored on the measured band; writes `results/sweep_ab_study.json` |
| `measured_band_report_template.html` | Report of `run_sweep_ab_study`: `docs/anti-jammer-OFDM/measured_band_comparison.html` (built with `build_cw_report`) |
| `sweep_statistics_design.m` | The statistics study's fixed design: grid pairs (signal 0:15:60 × jammer 0:5:90) plus 100 seeded random pairs per array, each inside that array's scope; 5 seeds; JSR +20/+40 dB |
| `sweep_statistics_shard.m` | One parallel slice (array, JSR, shard) of `run_sweep_ab_study`'s comparison over the design; paired fresh streams per seed; writes `results/sweep_statistics/*.mat` after every pair |
| `analyze_sweep_statistics.m` | Pools the shards: per-pair seed medians, cluster-bootstrap 95 % CIs, Wi-Fi rate success, head-to-head vs max SINR, model error, grid heatmaps; writes `results/sweep_statistics.json` |
| `statistics_report_template.html` | Report of the statistics study: `docs/anti-jammer-OFDM/measured_band_statistics.html` (built with `build_cw_report`) |
| `weak_signal_design.m` | Client point 1 design: port SNR {0,5,10,20} × port JNR {−5,0,5,10,20}, the 2 published + first 20 random statistics pairs, 3 seeds |
| `weak_signal_shard.m` | One (array, SNR) slice of the weak-signal grid on the measured band; powers at the element port; writes `results/weak_signal/*.mat` after every pair |
| `analyze_weak_signal.m` | Pools the weak-signal shards per (array, SNR, JNR) cell with cluster-bootstrap CIs; writes `results/weak_signal.json` |
| `weak_signal_report_template.html` | Report of point 1: `docs/anti-jammer-OFDM/weak_signal_weak_jammer.html` (built with `build_cw_report`) |
| `perturb_array_patterns.m` | Client point 2: one hardware build. The clean patterns times a frozen, band-flat per-element gain/phase bias and a smooth relative pattern error (σ, correlation ℓ over the sphere); the truth array for `run_ofdm_closed_loop` |
| `test_perturb_array_patterns.m` | Zero is identity, the drawn spreads and correlation are as asked, the pole is single-valued, one multiplier per sweep node, paired across knobs |
| `pattern_noise_design.m` | Client point 2 design: one knob at a time (phase / gain / σ, plus a combined point), 5 hardware builds, cells SNR 20 / JSR +20, +40 and the 5/5 headline, 2 published + 10 random pairs. Variant `'other_arrays'`: the five arrays without a sweep, SNR 20 / JSR +20, phase family + combined point |
| `pattern_noise_shard.m` | One (array, cell) slice (variant `'other_arrays'`: the five arrays without a sweep, linear-phase band): algorithms on the clean measured array, packets and scores on the perturbed one; max SINR at loading 30 / 10 / 3 (or other extra loadings, e.g. 100 / 300 / 1000); resumable; writes `results/pattern_noise/*.mat` |
| `analyze_pattern_noise.m` | Loss vs the method's own clean MER per knob point, cluster-bootstrap CIs, the knob at which each method loses 3 dB; joins the heavier-loading shards where present; writes `results/pattern_noise.json`. `analyze_pattern_noise('other_arrays')` does the five arrays without a sweep (`pattern_noise_other.json`, run it first; the default run attaches it) |
| `pattern_noise_report_template.html` | Report of point 2: `docs/anti-jammer-OFDM/pattern_noise.html` (built with `build_cw_report`) |
| `add_wideband_geometry.m` | Adds the fitted geometry to an antijam_clear array; sets K to the packet length |
| `wifi_numerology.m` | The 802.11a/g 20 MHz frame: 64-FFT, CP 16, 52 used / 48 data / 4 pilots, L-LTF |
| `qam_map.m`, `qam_demap.m` | Gray-coded square QAM (4/16/64), no Communications Toolbox |
| `ofdm_modulate.m`, `ofdm_demodulate.m` | The transmitter, and the receiver after the beamformer (LTF channel estimate, equalise) |
| `make_ofdm_scenario.m` | antijam_clear's scenario plus the jammer spectrum (barrage / partial band / CW) |
| `simulate_ofdm_packet.m` | One packet at every element; sources filtered per element in the frequency domain |
| `subcarrier_sinr_db.m` | `output_sinr_db`, once per subcarrier |
| `wideband_oracles.m` | Two ceilings: the best single weight, and the best weight per subcarrier |
| `run_ofdm_closed_loop.m` | antijam_clear's loop, with one Wi-Fi packet per step. Optional `truth_array` (8th argument): packets, scorers and oracles on the hardware, algorithms on the clean calibration |
| `summarize_ofdm.m`, `plot_subcarrier_sinr.m` | Table and band plot |
| `run_ofdm_demo.m` | Experiments E0–E3; writes `results/` |
| `predict_cw_mer_db.m` | Closed-form MER under a CW jammer: beam pattern plus FFT leakage (Dirichlet kernel) |
| `run_cw_evm_study.m` | Customer study: a CW tone at JSR +20 dB, EVM/MER with and without nulling; writes `results/cw_evm_study.json` |
| `build_cw_report.m`, `cw_report_template.html` | Inline that JSON into the report `docs/anti-jammer-OFDM/cw_jammer_evm.html` |
| `run_cw_vs_ofdm_study.m` | Narrowband vs Wi-Fi comparison of both approaches, the oracle and the two fixes below; tone and barrage jammers; writes `results/cw_vs_ofdm_study.json` |
| `cw_vs_ofdm_report_template.html` | Its report, `docs/anti-jammer-OFDM/cw_vs_ofdm_comparison.html` (built with `build_cw_report`) |
| `frequency_aware_null.m` | Fix 1: detect & null with the null at the tone's own frequency, from the FFT peak of a beam on the detected jammer |
| `band_null.m` | Fix 2: detect & null over the whole 20 MHz (SVD of the jammer's response across the band; rank from the measured JNR) |
| `refine_jammer_direction.m` | Re-aims the detector's angle with the steering at the jammer's frequency, or over the band (both fixes) |
| `null_constraint_weights.m` | detect_and_null's minimum-norm solve for any number of null columns |
| `loading_window/` | **Self-contained ablation:** max SINR's diagonal loading window and a selective full-depth null (plan `docs/anti-jammer-OFDM/loading_study_plan.md`). Has its own README and results folder; reads this folder and changes nothing in it |

## The CW / EVM study (customer request, 2026-10-08)

A CW tone at +3.28 MHz (between subcarriers 10 and 11), 20 dB above the signal.
SNR is 20 dB. The signal is at 30°, the jammer at 45°, 60° and 90°. JSR is
referenced both at the element ports and isotropically. Arrays: spacing0.6,
irregular_array_2 and irregular_array_3. Three MER figures per condition:

- **predicted** (closed form);
- **ideal** (simulated, true-channel equalisation). This is the headline, and it
  equals the prediction to within 0.16 dB;
- **measured** (simulated, LTF equalisation, as a Wi-Fi receiver does).

Without nulling, the jammed training symbols make the measured MER erratic. To
regenerate the report:

```matlab
run('run_cw_evm_study.m')
build_cw_report('results/cw_evm_study.json', 'cw_report_template.html', ...
                '../../docs/anti-jammer-OFDM/cw_jammer_evm.html')
```

## Narrowband vs Wi-Fi, and the two fixes (2026-10-30)

patchs_with_monopoles (6 el) and irregular_array_3 (11 el); signal 30°, jammer
75°/90°, SNR 20, port JSR +20/+40. Detect & null loses up to 34 dB on Wi-Fi
because its null is built at the carrier (beam squint). Fix 1
(`frequency_aware_null`) comes within 0.2 dB of the oracle on every tone case.
Fix 2 (`band_null`) comes within 0.9 dB of the oracle on all 16 tone and
barrage cases. Both are extra contestants passed to `run_ofdm_closed_loop`
(optional 7th argument); antijam_clear is unchanged.

```matlab
run('run_cw_vs_ofdm_study.m')
build_cw_report('results/cw_vs_ofdm_study.json', 'cw_vs_ofdm_report_template.html', ...
                '../../docs/anti-jammer-OFDM/cw_vs_ofdm_comparison.html')
```

## Metrics

| Metric | Meaning |
|---|---|
| centre | antijam_clear's number: SINR at the carrier only |
| band | capacity-equivalent SINR: `2^mean(log2(1+SINR)) − 1`, the flat SINR with the same throughput. Not a linear mean, which lets a few clean subcarriers hide jammed ones |
| worst sc | the worst subcarrier. A filling null shows here first |
| tilt | best minus worst subcarrier. 0 means flat |
| measured | sent power / error power after the Wi-Fi receiver's own equalisation. About 1.8 dB below band by construction, because the two-symbol LTF estimate adds half the noise again |
| BER | raw, uncoded, hard-decision |
| stale EVM | the EVM floor if weights changed after the LTF without a new channel estimate: worst case of `20·log10|g(m)/g(m−1) − 1|` (weights jump only at jammer transitions), with `g = w'·e_s(f_k)` |

**The decision rule.** If `oracle_one_weight` ≈ `oracle_per_subcarrier`, the
current algorithm structure suffices and only the metrics change. If the
per-subcarrier ceiling is clearly higher, a frequency-domain (per-subband)
beamformer is worth building, and the gap is its exact value.

## Assumptions, stated

- **Linear phase.** Element gain and intrinsic phase are held at their 2.4 GHz
  values across the band; only the geometric delay scales. Measured against the
  CST sweeps (2026-11-01), it is adequate on irregular_array_4 but captures
  almost none of the band variation on patchs_with_monopoles, where the real
  squint toward 75° is 10 dB larger than the model's. Studies on arrays with a
  sweep use the measured band; the rest remain linear-phase results.
- Perfect timing and frequency synchronisation; no multipath (pattern-level
  scope, as antijam_clear).
- Powers are per sample at 20 MS/s (the total in the 20 MHz). A partial-band or
  CW jammer of the same JNR is denser where it sits.
- Weights are fixed for the whole packet. The stale-EVM column reports what a
  mid-packet update would cost, rather than simulating one.
- The per-subcarrier SINR counts a CW tone only in its own bin. FFT leakage into
  neighbouring bins appears in the measured column, not the pattern column.
