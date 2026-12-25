# Milestone 8: the anti-jam deliverable, plan

Written 2026-12-15. Delivery is due **Monday 28 December 2026**.

The customer approved the plan in `docs/progress_2026-12/anti_jam_visual.html` and added three
notes. This file records what we decided after those notes, what is left to do before the code
can be built, and how the package is built. Phase tags: `[M8-PRE]` for the pre-work session and
`[M8]` for the build.

---

## 1. Decisions taken on 2026-12-15

| # | Topic | Decision |
|---|---|---|
| 1 | Gap-MVDR detector | Build the **safer variant**: on a suspicious packet, update R_in from its gap blocks only and never discard R_in. Test it on the gating study. If it fails the sparse or onset cases, ship `gap_edge`. |
| 2 | Automatic fallback to max SINR | **Build it and validate it**, as the approved flow chart promises. A continuous link must fall back, and a gapped link must not. |
| 3 | Jammer frequency (customer note 1) | **In-band, any type**: a CW tone at any offset inside the 20 MHz channel, a partial-band jammer [low, high], or barrage. Out-of-channel jammers are out of scope. **Extended 2026-12-24 (user):** a chirp jammer (`chirp_width_mhz`, `chirp_period_us`), which may sweep outside the channel; study in `MATLAB/anti-jammer-OFDM/chirp_study/`. |
| 4 | Jammer duty cycle (customer note 1) | **Any period, duty and start phase**, on one continuous sample clock that runs through gaps and packets. |
| 5 | Validation of the new jammer settings | **Measure, document, and recommend a fix if one is needed.** The user decides after seeing the results. Nothing is fixed without that decision. |
| 6 | Rate in Mb/s (note 3) | The **8-rate 802.11a/g table**, from the standard's EVM limits: MER ≥ 5, 8, 10, 13, 16, 19, 22, 25 dB gives 6, 9, 12, 18, 24, 36, 48, 54 Mb/s. |
| 7 | "No jammer present" reference (note 3) | The **best beam with no jammer**: the oracle at zero jammer power. The difference is everything the jammer still costs after mitigation. |
| 8 | "SINR (dB)" (note 3) | **Both, with a toggle**: MER after the receiver, and output SINR over the band (capacity-equivalent). |
| 9 | Sweep engine | **Both**: an analytic steady-state preview that takes seconds, and a full packet simulation behind a "Simulate" button. |
| 10 | Sweep geometry | **One signal/jammer pair from the setup by default**, plus an optional user list of pairs. The GUI must say plainly that each extra pair multiplies the run time. |
| 11 | Parallel runs | **A pool when one is available, a plain loop otherwise.** The exe can always use a pool, because the Parallel Computing Toolbox was installed on the build machine on 2026-12-15. From source, a pool is used only if the user has the toolbox. Every case has its own seed, so both paths give identical results. The GUI has a "workers" setting, and progress and cancel work in both paths. |
| 12 | Loading calculator (note 2) | Inputs: **RMS phase (deg), RMS gain (dB) and pattern noise (dB)**, plus the top of the SNR range. ε comes from the formula with the loaded array's element spread toward the signal. A Monte-Carlo check on that array runs beside it. |
| 13 | Description format | **Markdown with LaTeX, built to HTML (MathML, works offline) and PDF** with `docs/Optimizer/tools/md2html.py`. The glossary is its own page, and every term on the method pages links to it. |
| 14 | Data | **Nothing is compiled into the exe**, and the app starts empty. `examples/` beside it holds irregular_array_4 (.ffs) and patchs_with_monopoles (V/m .txt) **with their CST sweeps** (~0.5 GB), so the customer can re-run our validation table. `irregular_4_on_beast` and `WiFi_array_2_on_beast` are the user's own test data, **not** the customer's, and are not shipped. **Extended 2026-12-24 (user):** three ideal textbook arrays, carrier only (`synthetic_dipole_line_8`, `synthetic_dipole_ring_8`, `synthetic_patch_4x4`; made by `tools/make_ideal_arrays.m`). |
| 15 | Folder | **`Milestone 8/` at the repo root, self-contained**: clean copies of every function it needs (CST parser, simulator, methods). Nothing is referenced from `MATLAB/matlab_utils`, `antijam_clear` or `anti-jammer-OFDM`. The zip goes to `dist/`, as for the tuner. |

**Decisions taken on 2026-12-16, after the pre-work** (`MATLAB/anti-jammer-OFDM/m8_prework/README.md`):

| # | Topic | Decision |
|---|---|---|
| 16 | Gap-MVDR detector (replaces the conditional in #1) | **`gap_guard` ships.** It is within 0.30 dB in 48 of 48 steady cells and fixes the onset (0.02 dB). |
| 17 | Fallback (replaces #2) | **No automatic fallback.** The link's configured minimum idle time is a setting; **0 means a continuous link**, and the bench then uses max SINR (whole-buffer covariance, the rule's L). The automatic fallback as built locks into a cycle on a jammer that is in some gaps and not others (37–42 dB lost), so it is not shipped. The approved flow chart's "no gap seen → max SINR" box becomes this setting. |
| 18 | W5 limits | **Implement and verify F1 + F2 + F3 before the freeze** (time-boxed, `docs/milestone8/fixes_prompt.md`). F1: use max SINR for a packet when the gap weights leave much more power than max SINR does (frame-locked / reactive pulse, onset after forgetting). F2: drop a remembered null when the jammer is gone (held null). F3: always put the gap's guaranteed-idle head into R_in. A fix that fails its acceptance checks is dropped and its limit documented. |
| 19 | Loading calculator's ε | **The formula on every array** (also the two validation arrays). The reproduction checks pass the old Monte-Carlo L explicitly, so today's numbers are still verified. |

**Decisions taken on 2026-12-16 for the interface** (`docs/milestone8/interface.md`, which
supersedes §3 and §4 below in detail):

| # | Topic | Decision |
|---|---|---|
| 20 | The methods' tuning constants | **An advanced config section**: λ, block, quiet threshold, gap MVDR loading and T1 are required keys, the shipped file holds the validated values, and any other value flags the result as outside the validated settings. (Replaces "λ in params" in §3.) |
| 21 | Directions | **Full (θ, φ)** for the signal and the jammer, not one azimuth cut. |
| 22 | Jammer inside the guard sector | **Warn and run**, and mark the result "jammer inside the main beam". |
| 23 | Calibration error | **Two settings**: the simulated hardware's errors and the errors the loading rule assumes, with "copy from Setup". |

These stand from the approved plan and are not reopened: two methods (gap MVDR and max SINR at the rule), the oracle as the yardstick, perfect packet timing and frequency sync, one jammer, 20 MHz Wi-Fi as the test waveform (the methods themselves are protocol-agnostic), base MATLAB R2020a for the source, and the out-of-scope list on the approved page.

---

## 2. Is there work left before building? Yes: the pre-work session

Five things must be measured or settled before the interface can be frozen. None of them is a new
research direction. Each item builds, measures, or closes a hole the approved plan already names.
The prompt for that session is `docs/milestone8/prework_prompt.md`.

| ID | Item | Why it cannot wait | Size |
|---|---|---|---|
| W0 | Compiled parallel-pool smoke test | Decision 11 assumes that a compiled app can start a local pool and report progress through `parfeval`/`afterEach`. If it cannot, the GUI design changes. | 30 min |
| W1 | Safer gap detector (`gap_guard`), gating study re-run | Decision 1. Today's choice is between an onset tail (`gap_edge`) and a sparse-jammer collapse (`gap_flush`). | ½ day + ~3 h compute |
| W2 | Fallback to max SINR: design, threshold, validation | Decision 2. It is promised in the approved flow chart and has never been run. It may also cure the onset tail by itself (see the prompt), so it is tested together with W1 (2 × 2). | ½ day + runs with W1 |
| W3 | Simulator: continuous timeline, any pulse period, duty and phase, any in-band spectrum, configurable idle gap, continuous-link option | Decisions 3 and 4. The pilot's gap source only allows pulse periods that divide the gap. | 1 day |
| W4 | General scorer: MER and output SINR for any line spectrum and gate, no-jammer reference, plain beam, 8-rate table | Decisions 6–8. The present closed-form MER is CW-only. W5 needs this scorer. | ½ day |
| W5 | Validation grid on the new jammer settings, both methods | Decision 5. Gap MVDR has only been run against a CW tone at one frequency. | ~6–8 h compute, overnight |
| W6 | Calculator accuracy: formula ε vs Monte Carlo on the 7 arrays | Decision 12. This is the number the calculator will quote for its own accuracy. | 1 h |

The pre-work runs in the research tree (`MATLAB/anti-jammer-OFDM/`), not in `Milestone 8/`.
Milestone 8 is a clean rewrite that must then reproduce its numbers. The session ends with a
results summary and **decisions for the user**: which gap variant ships, the fallback threshold,
and any limits found, with a recommended fix for each.

**One point the pre-work must make explicit.** The gap detector may use only what a receiver has:
- the samples;
- the array model;
- the buffer framing, which runs from the end of the previous packet to the end of this one (perfect packet timing, in the approved scope);
- configured link properties, namely the minimum idle time before a packet.

It must not use the simulator's actual gap length. `gap_flush`'s suspicious test reads the gap
length from the simulator's gap. That is harmless today, because the actual gap equals the
configured one, but it stops being harmless once the bench lets the gap be longer than the minimum.

---

## 3. What is delivered

```
Milestone 8/
  README.md                       what is here, how to start (exe and source)
  app/                            the exe, its .bat launcher, notes on the MATLAB Runtime R2026a
  source/
    antijam_bench.m               GUI entry point
    run_bench.m                   script entry point: one config file in, a results struct and report out
    bench_config.yaml             default configuration, every key commented
    io/                           CST .ffs / .txt parser (with the 2026-12-12 gain-unit fix), sweep loader
    array/                        array model, steering vector, band model (measured sweep or linear phase),
                                  phase-centre fit, calibration-error model
    sim/                          Wi-Fi numerology, OFDM modulator, link timeline (gaps, packets),
                                  jammer (spectrum and gate), packet simulator
    methods/                      gap_mvdr (detector + fallback), max_sinr, loading_rule, oracle, plain beam
    score/                        MER, output SINR, rate table, references
    bench/                        single run, sweep, analytic preview, serial/pool dispatcher
    gui/                          the app's tabs
    tests/                        physics assertions and the reproduction tests
  docs/                           HTML + PDF (section 5)
  examples/                       irregular_array_4 and patchs_with_monopoles, with sweeps;
                                  three ideal arrays (synthetic_*), carrier only
```

**One interface for both methods**, as approved: samples and the array model in, weights out.

    [weights, state, info] = gap_mvdr_step(state, buffer, model, params)
    [weights, state, info] = max_sinr_step(state, buffer, model, params)

`buffer` covers the time from the end of the previous packet to the end of this packet. `params`
holds only configured quantities: loading, ε, top of the SNR range, minimum idle time and λ.
`info` reports what the method decided, such as the blocks it took as silent or whether it fell
back. Every field is constructed valid or not at all, and every function asserts finite weights
(rewrite brief, trap 1).

**Source** runs on base MATLAB R2020a with no toolboxes. It is checked with
`D:\MATLAB2020a\bin\matlab.exe -batch`. **The exe** is built with R2026a, MATLAB Compiler and
the Parallel Computing Toolbox, and needs the free MATLAB Runtime R2026a, as the tuner does.

---

## 4. The GUI

Four tabs. One configuration file drives all of them and can be saved and loaded.

1. **Setup.** Array folder (CST exports, optional sweep folder), signal and jammer directions,
   port SNR and JNR, and the following:
   - **jammer spectrum**: CW offset, partial band [low, high], or barrage;
   - **jammer timing**: continuous, pulsed (period, duty, start phase), switch-on and switch-off times;
   - **link**: idle gap length, or a continuous link;
   - **calibration error** (phase, gain, pattern noise, number of hardware builds), packets and seeds;
   - **methods**: gap MVDR and max SINR, the latter with the loading taken from tab 2.
2. **Loading calculator** (note 2). It takes the calibration error, the top of the SNR range and
   the signal direction, and gives ε², ε and L = ε·N·SNR_top, with the Monte-Carlo check beside
   the formula. It draws the window, meaning the signal cancellation level, the loading and the jammer's
   eigenvalue against JNR, and the estimated loss against JNR for that loading.
   "Use this loading" sends L to Setup.
3. **Single run.** Per-packet MER or SINR for each method, with the oracle and the no-jammer
   reference. Also: a beam-pattern cut at a chosen packet, the gap detector's labels, and a
   summary (median loss, time to null after switch-on, rate). Export to CSV and HTML.
4. **Sweep** (note 3). SNR list × JNR list; one pair by default, or an optional list of pairs
   with a run-time estimate. **Preview** gives the analytic answer in seconds; **Simulate** runs the
   packet simulation with a workers setting, progress and cancel. Heatmaps per method, with three
   toggles:
   - reference: oracle or no jammer;
   - metric: MER, output SINR or rate in Mb/s;
   - array: when there is more than one.

   Hover shows the numbers. Results can be saved, reloaded and exported.

---

## 5. The description (customer note: "explain the models; define everything")

Markdown + LaTeX, built to offline HTML (MathML) and PDF. The figures are made by one MATLAB
script, `docs/figures/make_figures.m`, so they can be rebuilt.

| Page | Contents |
|---|---|
| `index` | What the package is, how the pages connect, what was measured, and the limits |
| `glossary` | Every term, symbol and unit, each with its definition and the page that uses it (list below) |
| `max_sinr` | The MPDR form; why loading is mandatory; signal cancellation under steering mismatch (Cox); the loading window [N·SNR·ε, N·JNR]; the rule L = ε·N·SNR_top; ε from the calibration model; the cost of a wrong SNR; measured performance; where it fails |
| `gap_mvdr` | Why a signal-free covariance has nothing to cancel; blocks and the power detector; the `gap_edge` rule and the safer update (W1); the fallback (W2); memory λ; onset; measured performance; where it fails (a reactive jammer that is never on in the gaps; no idle time) |
| `simulator` | The link test bench: packets and gaps, the jammer's spectrum and gate, the array model (measured band or linear phase), calibration-error injection, the oracle, the scoring (MER, output SINR, rate table, references), and the analytic preview with its accuracy |
| `user_guide` | The four tabs, the config file, loading your own exports, the workers setting, reading the heatmaps |
| `validation` | The tests, and the table showing that the bench reproduces our headline numbers and the W5 results |

**Glossary, at least:**
- **Array and signals:** element pattern; CST export kinds (V/m, gain units, .ffs); steering vector e(θ, φ, f); measured band vs linear-phase band; phase centre; port SNR; JNR; SINR; MER; EVM; output SINR over the band (capacity-equivalent).
- **Covariance:** covariance R; sample covariance; forgetting factor λ and its horizon 1/(1 − λ); noise floor σ².
- **Loading:** diagonal loading L (in units of σ²); loading window; loading rule; ε and ε²; element spread s.
- **Calibration error model:** phase RMS, gain RMS, pattern noise σ, correlation length ℓ, hardware build.
- **Methods and references:** MVDR / MPDR; max SINR; gap MVDR; oracle; no-jammer reference; plain beam.
- **Gap detector:** block; silent block; detector threshold; `gap_edge`; suspicious packet; fallback; minimum idle time; latency (same / next packet); onset.
- **Jammer:** CW, partial band, barrage; pulse period, duty, phase.
- **Wi-Fi:** subcarrier; the Wi-Fi numerology (64-FFT, CP, 52 / 48 / 4, L-LTF); the rate table.
- **Geometry:** scope and guard sector; the θ-mirror ambiguity.

Doc convention: **λ means the forgetting factor**, as in the code. The wavelength is written λ₀
everywhere.

**Risk:** `texmathml.py` is 166 lines and covers the tuner's equations. Matrices and `\left(`
may need additions. Budget half a day.

---

## 6. Schedule (no slack)

| Dates | Step | Where |
|---|---|---|
| Tue 15 – Fri 18 | Pre-work W0–W6, results, user decisions | new session |
| Fri 18 – Sat 19 | Freeze the interface, config schema and doc outline (approved timeline: "week of 14 Dec") | here |
| Sat 19 – Tue 22 | Core code, clean rewrite; reproduction tests against the pre-work, E2 and the pilot | here |
| Tue 22 – Thu 24 | GUI, analytic preview (checked against the simulation), pool/loop dispatcher | here |
| Mon 21 – Sat 26 | Description pages and figures (in parallel with the code) | here or a docs session |
| Sat 26 – Sun 27 | Validation table, R2020a check, exe build, packaging script, zip | here |
| Mon 28 | Delivery | |

**If we run late**, I propose cutting in this order, to be confirmed by the user:
1. the optional pairs list (one pair only);
2. HTML export of a single run (CSV only);
3. the analytic preview's accuracy section (the preview stays, marked as a preview).

The methods, the bench, the calculator, the sweep and the description are not cut.

---

## 7. Still to decide (not blocking the pre-work; answer before the freeze on 18 Dec)

1. **Max SINR's loading in the sweep cells.** Either one fixed L from the calculator, which is
   what a deployment does and shows the cost of a wrong SNR, or the rule at each cell's own SNR.
   A toggle is possible.
   Answer: make a toggle.
2. **Rate per cell.** Either the mean over packets of the per-packet rate, which is the
   throughput and is meaningful under a duty cycle, or the rate at the median MER.
   W4 computes both.
   Answer: make a toggle (and add a hint explaining the two methods).
3. **The plain beam ("no nulling") as a column in the sweep.** It is cheap and shows what the
   jammer costs without mitigation. It is not one of the approved methods, only a reference.
   Answer: Do it.
4. **The pre-work outcomes:** the gap variant, the fallback threshold, and any limits or fixes
   from W5.
   Answer (2026-12-16): decisions 16–19 in §1. `gap_guard`; no automatic fallback, a configured
   continuous-link setting instead (so no fallback threshold ships); F1 + F2 + F3 implemented and
   verified before the freeze; the calculator's formula on every array.
   Visual page (2026-12-16): **revised**, at the user's choice. `docs/progress_2026-12/
   anti_jam_visual.html` now carries a "What changed since you approved this page" box. Its bars
   are the whole-buffer max SINR and `gap_guard` (unchanged by F3 + F1 on the steady replay, to
   0.00 dB). The flow chart shows the quiet-time setting and F1's per-packet check, and the
   closing note lists what was tested and the limits that remain. The approved version is kept as
   `anti_jam_visual_as_approved_2026-12-15.html`.
5. **Packaging:** the exe name, and whether the pre-work results page goes to the customer or
   stays internal.
   Answer: the name should be jammer_avoidance or something along these lines (you may suggest other options), the pre-work results should remain internal (but their conclusions should appear in the documents we deliver, as organic part of the documents - without separation from the work done so far).
   Exe name (2026-12-16): **`not_my_jam`** (the exe and the app's title). The customer's MATLAB
   Runtime R2026a must include the Parallel Computing Toolbox add-on (product 35180; W0).

---

## 8. Ground truth the rewrite must reproduce

Updated by the pre-work `[M8-PRE]`, 2026-12-16 (`MATLAB/anti-jammer-OFDM/m8_prework/README.md`
has every table; the numbers below are medians over runs unless stated).

- **Gap MVDR, E2 replay (12 pairs × 6 variants per cell, 48 cells at port SNR 5 / 20):**
  - `gap_guard` (the W1 variant): **48 of 48 cells within 0.30 dB** of the oracle; worst 0.30
    (patchs, SNR 20, combined, J0); irr4, SNR 20, combined, J40: **0.02 dB**. SNR 0 (24 cells):
    24 of 24.
  - `gap_edge` (the pilot's detector) reproduces the pilot exactly: 47 of 48, the exception irr4,
    SNR 20, combined, J40 at 0.76 dB (signal put into R_in by the first jammed packet).
- **Gap MVDR, gating and link studies (combined hardware unless stated):**
  - Onset, irr4, SNR 20, J30 / 40 / 50, mean gap on the jammed packets: `gap_guard` 0.02 / 0.02 /
    0.02 dB (`gap_edge` 0.68 / 0.91 / 0.95).
  - Sparse, J40, q = 0.5 / 0.25 / 0.1: `gap_guard` ≤ 0.03 dB. q = 0 (reactive jammer): every gap
    variant is the plain beam (irr4 40.4 dB lost); a known limit.
  - Pulse (period = gap 320, duty 0.1–1): ≤ 0.03 dB. Gapped link: ≤ 0.02 dB.
  - Continuous link (no idle gap), SNR 20: every gap variant without a fallback loses 27.5 dB
    (irr4) and 18.1 dB (patchs); with the fallback, max SINR's 2.9–5.0 / 2.3–3.4 dB.
- **Fallback threshold:** 3 dB on the contrast at the previous weights' output. Measured margin:
  continuous link ≤ 0.79 dB; gapped link with the jammer nulled ≥ 3.78 dB (patchs, SNR 0).
  The fallback as built fails on the sparse jammer (37–42 dB at J40, q = 0.1–0.5); see the
  decision in §7.4.
- **Max SINR at the rule:**
  - E2 as recorded (packet covariance; loss interpolated in log L between grid loadings): irr4,
    SNR 20, combined, JNR −5 / 0 / 5 / 10 / 20 / 40 gives 4.2 / 4.9 / 6.2 / 6.9 / 5.2 / 3.5 dB.
    These were the bars on the page as approved (`anti_jam_visual_as_approved_2026-12-15.html`,
    its `M` object).
  - The pre-work's max SINR (whole-buffer covariance, as approved 2026-12-15; the exact L_rule,
    paired with E2 packet for packet) gives **2.95 / 3.79 / 5.66 / 6.39 / 3.45 / 2.27 dB** on the
    same cells: 0.5–1.8 dB less. The rewrite implements the whole-buffer version, so these are
    the numbers it must reproduce. The revised visual page shows them (§7.4).
- **Loading rule:** ε² at 1× (1°, 0.5 dB, −30 dB, ℓ = 20°) is −23.5 dB on irr4 and −29.6 dB on
  patchs (Monte-Carlo medians, 3 builds), giving L ≈ 54 and 20 at SNR 20. The calculator's
  formula ε² = (1 − s/N)(phase² + gain² + σ²) gives −23.9 / −30.5 dB (L × 0.95 / × 0.90); per
  direction it is within 0.13–0.51 dB (median) of the Monte Carlo over 20 builds on all 7 arrays.
- **W5, the new jammer settings.** The grid is 2 arrays × 21 settings × SNR 5 / 20 ×
  J10 / 20 / 40 × clean / combined, with 24 runs per cell. "Fails" means the median gap to the
  oracle is over 1 dB.
  - `gap_guard` passes these:
    - every cell of the six spectrum settings (CW between bins, on a bin and outside the band;
      partial band, centre and edge; barrage) and of the long gap (640 actual, 320 configured):
      within **0.07 dB**;
    - fast pulses (period 160 / 2000): ≤ 0.68 dB;
    - duty 0.9 at any period: ≤ 0.21 dB.
  - These fail for every gap variant without the fixes. They are `gap_guard`'s own numbers, and
    the shipped variant improves on them (see "F1–F3" below):
    - **Frame-locked pulse** (period = the 2080 step). A run is at the oracle if the pulse ever
      lands in a gap and takes the plain beam's loss if it never does. The grid's three phases
      put 8 of 24 runs in the first group, so the median loss is 1.4–36.5 dB (irr4 d10 J40:
      26.4 dB).
    - **10 ms pulse, duty 0.1:** irr4 2.2 / 7.9 dB and patchs 3.5–3.8 / 13.4–13.6 dB at
      J20 / J40.
    - patchs, 10 ms duty 0.5, J20: 1.31–1.35 dB.
    - patchs, 1 ms duty 0.1: 1.3–1.9 dB.
  - The `_fb` variants also fail on 1 ms duty 0.1, by the sparse cycle: 2.9–26 dB.
  - A check for the rewrite: `gap_guard`'s gap to the oracle is the same at SNR 5 and SNR 20
    in all 252 cell pairs (largest difference 0.00 dB), because its weights never see the
    signal. `gap_edge` differs by up to 0.34 dB, because its first jammed packet puts signal
    into R_in.
  - Max SINR at the rule, continuous jammers, combined hardware: 0.2–1.2 dB behind at SNR 5 and
    1.2–6.6 dB at SNR 20.
- **F1–F3, decided in #18 and measured 2026-12-16** (pre-work README, "F1–F3"; 178 shards paired
  with the runs above, and a live spot-check). The shipped detector is **`gap_guard` + F3 + F1**:
  - F3 always puts the head (the configured minimum idle time) into R_in.
  - F1 uses max SINR for the packet when the tail output under the gap weights exceeds max
    SINR's by more than **T1 = 2 dB in some 80-sample block** (`block_max`). That is 0.74 dB above
    the largest of 322,272 packets that must not switch, at SNR 0–20.
  - **The margin holds at port SNR 25 and 30** (measured on the same families, unpaired):
    - the largest values are 1.26 and 1.24 dB, so the margin is 0.74 and 0.76 dB;
    - 0 of 147,744 packets switch at each SNR, so F1 costs nothing on those cells;
    - the ratio levels off above SNR 20, because the rule's L grows with the signal.
  - **Above SNR 20 detection keeps weakening:** F1 acts only at J40 (locked: 0.4–10.1 dB
    against max SINR's 0.5–9.7 dB). At J10–J20, `gap_guard` and max SINR are about equally poor
    at SNR 30.
  - **F2 is dropped.** A clean head does not mean the jammer has gone, so F2 removed nulls that
    intermittent jammers still needed: up to 13.5 dB on 100 µs pulses, 7.7 dB at duty 0.9 and
    19.8 dB on the sparse jammer.

  Reference numbers for the shipped variant (medians over runs):
  - **Steady replay:** 48 of 48 cells within 0.30 dB (SNR 0: 24 of 24), the same as
    `gap_guard`. F1 switches on 0 steady packets.
  - **No regression:** no W5 or W1/W2 cell is worse than `gap_guard` by more than 0.05 dB. The
    exception is the new d10 gap-tail pulse, which hits only the unscored preamble: `gap_guard`
    leaves it unnulled and scores 0.5–1.75 dB better than the oracle, while F3 nulls it like the
    oracle (−0.18 to +0.02 dB).
  - **W5 failing cells:** 80 → **45** of 504.
  - **Gap-tail pulse, duty 0.5** (new setting, pulse over the gap's last 160 samples and the
    start of the packet): 37–39 dB → **0.04–0.09 dB**.
  - **100 µs pulse, duty 0.1:** 0.34 / 0.68 → 0.17 / 0.34 dB (irr4 / patchs).
  - **Frame-locked pulse:**
    - at SNR 5 (any JNR) and SNR 20 J40: −0.04 to 1.45 dB (max SINR −0.04 to 2.46);
    - at SNR 20, J10–J20: **still 1.4–16.6 dB**, against max SINR's 2.0–6.4. At high SNR the
      signal dominates the output power, so F1 sees a jammer only when it pulls an 80-sample
      block's SINR below about 2.3 dB.
  - **10 ms pulse, duty 0.1, worst cell:**
    - irr4 7.91 → 2.24 dB and patchs 13.59 → 3.75 dB;
    - onset packets at SNR 5 J40: 25–30 → 0.06–1.01 dB;
    - at SNR 20, J20 is unchanged.
  - **Sparse q = 0 (reactive jammer), J40:** 40.4–42.4 → 0.06–2.28 dB, equal to max SINR. J20
    is barely changed (17.5–20.6 dB).
  - **Held null** (patchs p20000_d10): 1.56–1.65 dB, kept as a documented limit.
  - **SNR check:** guard+F3 still gives the same gap at SNR 5 and SNR 20 (276 pairs, 0.00 dB).
    With F1 the two differ in 39 pairs (up to 16.1 dB), and only where F1 switches.
- **Tolerance:** the same seeds give results within 0.05 dB; otherwise they must fall inside the
  original bootstrap interval. Any difference is reported, not hidden.
