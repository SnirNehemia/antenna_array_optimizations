# Client meeting 2026-11-02 — four follow-up points, and how to run them

The client raised four points. This file is the brief for each one: what is asked, what
we expect before measuring, what to build, what to run, what "done" looks like, and the
decisions to confirm before coding. **To start a point, say "start investigating point
N"**. The session reads this file, confirms that point's open decisions (CLAUDE.md
hard rule 1), and then works through its steps.

Point IDs for the session log: `[C1]` … `[C4]`.

**Ask, don't assume — use `AskUserQuestion` extensively.** This applies to the open
decisions listed under each point and to every ambiguity that turns up while working:
a definition, a parameter value, a scope boundary, a metric, or an unexpected result
that could be read two ways. Don't pick silently and don't bury an assumption in code
or prose. Each question must:

- be clear and standalone: state the decision and why it matters in one or two
  sentences, with the numbers that bear on it;
- offer 2–4 concrete options with their trade-offs;
- carry a recommendation: put the recommended option first, mark it
  "(Recommended)", and say why in its description.

Batch related questions into one call (up to 4) rather than asking one at a time.
Only conventions already fixed in this file or in CLAUDE.md may be applied without
asking.

---

## 0. Common ground (applies to every point)

**Where the code lives.** `MATLAB/anti-jammer-OFDM/`. Base MATLAB R2020a only. The
algorithms in `MATLAB/antijam_clear/` (`detect_jammer`, `detect_and_null`,
`max_sinr_weights`) are called **unmodified**, as in every OFDM study so far. New
behaviour is added in the OFDM folder (new scenario generators, wrappers, optional
arguments), never by editing antijam_clear.

**The leading methods**, compared in every point:

| name | file | role |
|---|---|---|
| max SINR | `antijam_clear/max_sinr_weights` | approach 2; needs no array model beyond `e_s` |
| fix 1 | `frequency_aware_null` | detect & null with the null at the tone's frequency; needs the measured band (CST sweep) |
| detect & null | `antijam_clear/detect_and_null` | reference only; it loses up to 30 dB on Wi-Fi by beam squint |
| oracle | `wideband_oracles` (one weight) | the ceiling; never a contestant |
| no nulling | quiescent beam | the floor |

`band_null` (fix 2) is not a leading method. It also has an open rank-0 fallback bug
(notes 2026-11-02). Leave it out unless a point needs it.

**The arrays** are the two with a CST frequency sweep, each in its own polarization, on
the measured band (`add_sweep_patterns`):

- `irregular_array_4`: `data/Sparse_sweep`, 8 elements, `.ffs`, `Copol`.
- `patchs_with_monopoles`: `data/patchs_with_monopoles_sweep`, 6 elements, `.txt`, `Cross`.

**The time base.** One loop step is one Wi-Fi packet: L-LTF + 20 data symbols =
22 × 80 = **1,760 samples = 88 µs at 20 MS/s**. The covariance EMA has λ = 0.90, so its
horizon is 10 packets (0.88 ms). Weights change once per packet. All of this is in
`run_sweep_ab_study.m` / `wifi_numerology.m`. Points 3 and 4 question exactly this time
base.

**Reuse, don't rebuild.** The statistics machinery is `sweep_statistics_design` →
`sweep_statistics_shard` → `analyze_sweep_statistics`. It gives paired seeds, a
cluster bootstrap over angle pairs, the Wi-Fi rate thresholds (25/16/5 dB MER =
54/24/6 Mb/s) and headless shards. It took about 17 s per case (3,070 cases,
14.5 core-hours). Size every sweep from that before launching it.

**Binding rules from earlier work** (`docs/antijam_rewrite_brief.md`):

- **Truth boundary.** The true jammer angle and the true patterns reach only the
  simulator, the oracle and the scorers.
- **Finite checks.** Every run asserts finite SINR and finite weights (trap 1).
- **Run length is derived.** Set it from the slowest estimator's need (trap 2).
- **Hands off during runs.** Never edit a called function while a sweep is running
  (trap 3).
- **Report format.** Each point ends in an HTML report in `docs/anti-jammer-OFDM/`,
  built from a template with `build_cw_report` like the earlier ones, and checked in
  the browser pane. It also gets a `notes.md` entry.

---

## Point 1 — weak signal, weak jammer (5 dB SNR, 5 dB JNR)

**Status: done 2026-11-02.** Report: `docs/anti-jammer-OFDM/weak_signal_weak_jammer.html`.
Log: `notes.md` `[C1]`.
- H1.1 is confirmed: max SINR gives up 3.3 / 5.5 dB at 5/5 because of the loading.
- Defect found and **fixed 2026-11-03**: fix 1's angle refinement followed the largest eigenvector,
  which is the signal when SNR ≈ JNR. `refine_jammer_direction` now projects the look direction out
  first. Fix 1 now equals d&n across the grid, and published results are unchanged.
- Feeds point 2: set the loading there.

**Asked.** How do max SINR and fix 1 (with d&n as reference) perform at low SNR and
low JNR? CW jammer, OFDM signal, both swept arrays.

**Pushback, to agree with the client.** One cell at 5/5 is too thin. It can also mislead
in two ways:

1. **At 5 dB SNR, 64-QAM is out of reach even with no jammer.** The ceiling is about
   SNR + array gain: 6–8 elements add roughly 8–9 dB plus element gain, so MER is
   ~14–20 dB. That is below the 25 dB for 54 Mb/s. Read the results as the gap to the
   oracle and as rate success at 6/24 Mb/s. Use QPSK/16-QAM for BER, not 64-QAM.
2. **A "5 dB" CW jammer is not weak where it sits.** JNR is quoted over the whole
   20 MHz. A tone puts all of it in one subcarrier: about 5 + 10·log10(64) ≈ **+23 dB**
   over that bin's noise, plus FFT leakage and a corrupted LTF. So 5/5 is "a strong
   narrow interferer at an equal total power", not a harmless one. Say this to the
   client in the report.

**Proposal.** Sweep a grid and keep 5/5 as the headline cell:
SNR ∈ {0, 5, 10, 20} dB × JNR ∈ {−5, 0, 5, 10, 20} dB. The jammer is CW at the
published +3.28 MHz offset.

**Hypotheses to test (written down before measuring):**

- **H1.1 — the loading may hide a weak jammer from max SINR.** `LOADING_FACTOR = 30`
  loads the diagonal at about 15 dB over the noise floor. At JNR 5 dB the jammer's
  covariance eigenvalue is roughly `N·G·JNR` ≈ 25–30× noise, which is *at* the
  loading. Max SINR may therefore barely null it. This is the most likely surprise.
  If it shows up, it is a tuning finding about the loading, not a defect of the
  method: a loading set relative to the measured jammer eigenvalue, or a sweep of it.
  Note that *data-driven adaptive loading is closed (+0.00 pp)*, so frame any fix as
  a fixed per-deployment value, not an adaptive rule.
- **H1.2 — detection holds at JNR 5 dB.** The Marchenko-Pastur edge at K = 1,760 is
  only (1 + √(N/K))² ≈ 1.14 × noise, so the jammer should be detected. The risk is at
  JNR ≤ 0 dB: a jammer seen near the threshold, or a mis-aimed null.
- **H1.3 — the weak signal is max SINR's best regime.** MPDR self-cancellation grows
  with signal strength (brief §5.1), so max SINR should sit closer to the oracle here
  than at SNR 20.
- **H1.4 — nulling buys less, and can cost.** At low JNR the oracle's gain over no
  nulling shrinks. A held null costs `−10·log10(1−ρ²)` dB (antijam_clear README).
  Report where d&n or fix 1 does *worse* than no nulling.

**Build.**

1. A design function that adds SNR and JNR axes to `sweep_statistics_design`.
   Angle pairs: the two published pairs (30/75, 30/90) plus ~20 random in-scope pairs
   per array. Seeds: 3.
2. The shard and analysis functions, parameterised on SNR/JNR rather than JSR. Reuse
   the existing ones if an optional argument suffices.
3. Report: heatmaps of the oracle gap over SNR × JNR per method and array. A
   rate-success table. A no-nulling-vs-method panel to show H1.4.

**Size.** 2 arrays × 4 SNR × 5 JNR × ~22 pairs × 3 seeds ≈ 5,300 cases ≈ 25 core-hours.
Run it as 8 shards, or cut the pairs to ~10.

**Done.** Answer the client's question in one table at 5/5 per array and method, with
CIs. Show the full grid. State H1.1–H1.4 as confirmed or refuted with numbers.

**Decisions — confirmed 2026-11-02:**

- **SNR and JNR are both at the element port.** `make_scenario` takes isotropic powers,
  so convert with the mean port gain toward each direction, as `port_gain_db` in
  `sweep_statistics_shard` does. Numbers behind the choice: the mean element gain is
  +6.9 / −2.6 / −10.2 / −13.2 dBi at 30/60/75/90° on irr4, and −0.3 / −6.1 / −11.4 /
  −18.0 dBi on patchs. Array gain toward 30° is 15.9 dB (irr4, 8 el) and 7.5 dB
  (patchs, 6 el). So an isotropic 5 dB jammer at 75° would be below the noise at every
  port. At 5 dB port JNR the jammer eigenvalue is ≈ 25× noise (irr4) and 19× noise
  (patchs), just under the 30× loading, which tests H1.1 directly.
- **The full grid:** SNR {0, 5, 10, 20} × JNR {−5, 0, 5, 10, 20}.
- **Pairs:** the 2 published pairs plus 20 random in-scope pairs per array; 3 seeds.
- **Keep 64-QAM.** Read results from MER and the rate thresholds; show BER only as a
  footnote. This keeps the runs seed-comparable with the published studies.

---

## Point 2 — hardware noise on the element patterns ("clean calibration")

**Asked.** At inference time, perturb the element patterns with complex Gaussian noise.
The algorithms keep using the clean patterns. Add bias and variance knobs, and run a
quick robustness check of the leading methods.

**What it needs structurally.** Today the simulator and the algorithms share **one**
array struct. `run_sweep_ab_study` notes this as the reason model error is invisible.
The perturbation therefore needs a **truth array**, used by `simulate_ofdm_packet`, the
oracle and the scorers, beside the **model array** (clean), used by the algorithms.
`run_sweep_ab_study`'s "linear / MEASURED" column is the precedent: the algorithms see
one model and the scoring sees another.

**Proposed knob** (one new function, e.g. `perturb_array_patterns(array, knobs, seed)`;
the knobs enter through the study's SETTINGS block, never as defaults):

```
e_true_n(θ, φ, f) = e_n(θ, φ, f) · g_n · (1 + σ · z_n(θ, φ, f))
g_n = 10^(b_dB,n/20) · exp(j·b_deg,n)        per-element bias (drawn once per array build)
z_n ~ CN(0, 1), correlated over angle with length ℓ_deg; the same draw at every frequency
```

- **Bias** = a systematic per-element gain/phase error. It is the classical channel
  calibration error, angle-independent. Knobs: the RMS spread of `b_dB` and `b_deg` (a common mean cancels).
- **Variance** = σ, the angle-dependent pattern error. An uncorrelated draw at every
  1° grid point is unphysical speckle. ℓ sets how smooth it is (ℓ → ∞ collapses to a
  per-element constant).
- Prior measurement to anchor σ: the stack was usable below **~1° RMS** per-element
  phase error and at the floor by 3° (brief §5.2, narrowband, older stack). Re-measure
  here; don't assume it carries over.

**Hypothesis.** Fix 1 is more sensitive than max SINR. Fix 1 builds its null from the
model's `e_j` at the tone frequency, so its depth is capped by the pattern error. Max
SINR places its null from data and uses the model only for `e_s`, so it pays only the
signal-mismatch (self-cancellation) term, which grows with SNR. Expect the crossover to
depend on SNR, which links this point to point 1.

**Status: done 2026-11-03.** Report: `docs/anti-jammer-OFDM/pattern_noise.html`. Log: `notes.md` `[C2]`.
- **Model-based nulls are capped by calibration.** Detect & null and fix 1 lose 3 dB at 0.06–1.8°
  phase RMS, and are lost at JSR +40 with 1° / 0.5 dB / −30 dB.
- **Max SINR's loss is JSR-independent self-cancellation:** 3 dB at 0.67° on irr4, > 5° on patchs.
  It is the robust method.
- **Max SINR's loading should be set per array from the nominal port SNR** (≈ 11 dB below
  N·SNR_port): about 300 on irr4, which cuts its loss at the combined error from 18 to 3 dB, and 30
  on patchs. Lighter loading costs 4–18 dB at SNR 20 with errors.
- **At 5/5, hardware error barely matters.**
- The combined point was run as proposed (1°, 0.5 dB, −30 dB).
- **2026-11-26, the five arrays without a sweep** (reduced run, report section 6): the same
  picture, and the loading rule holds. ManyDipoles' detector nulled the signal's mirror image
  (mirror-symmetric array), independent of hardware error; fixed in antijam_clear's
  `estimate_jammer_angle` on 2026-11-26 and rerun (detect & null 15.7, fix 1 16.0 dB clean, oracle 16.0).

**Decisions (confirmed 2026-11-03):**

- **Multiplicative** error, as in the formula above. An additive error would swamp the
  pattern in its deep nulls.
- **Frozen per hardware build.** Each build is drawn once and kept for the whole run;
  5 builds per condition. It is a calibration error, not receiver noise.
- **The same draw at every frequency.** One multiplier is applied to all 5 sweep nodes
  and to the carrier pattern (which `add_sweep_patterns` requires to equal the
  2.4 GHz node). The band is 0.8 % wide, so no frequency correlation knob.
- **ℓ = 20°**, one value.
- **Loading is an axis.** Max SINR runs at loading 30 / 10 / 3. This settles point 1's
  open question with both risks measured. It costs no extra packets: loadings 10 and 3
  go in as `extra_approaches` calling the unmodified `max_sinr_weights`.
- **"Loses 3 dB" is measured against the method's own clean MER** (the same method,
  pair, cell and seed at zero error). The gap to the oracle on the true patterns is
  reported alongside.
- **Clean calibration covers everything the receiver knows:** detection scan, `e_s`,
  quiescent beam, fix 1's tone-frequency steering and the receiver profile all come
  from the clean (model) array.

**How it will be built.**

1. `perturb_array_patterns(array, knobs, seed)` returns the truth array. It multiplies
   `element_patterns` and every node of `sweep_patterns` by the same `g_n·(1+σ·z_n)`.
   `z_n` is unit-variance complex white noise on the (θ, φ) grid, smoothed by a
   separable Gaussian of width ℓ (circular in φ) and renormalised. The bias is
   `b_dB,n ~ N(0, gain RMS)` and `b_deg,n ~ N(0, phase RMS)`. Only the spread matters:
   a factor common to all elements cancels in every SINR and MER, so there is no mean
   knob. A missing knob is an error, never a default.
   - Test: zero knobs return the array unchanged (`isequal`), and the drawn RMS matches
     the request over many seeds.
2. `run_ofdm_closed_loop` gets an optional 8th argument, `truth_array`. Its default
   is `array`, so every existing call is unchanged. The simulator, both scorers, the
   oracles, and the `e_s(f_k)` used for the effective and true channel take
   `truth_array`. The algorithms, the quiescent beam and the extras take `array`.
   - **Rescoring afterwards is not enough** (this is where it departs from the
     "linear / MEASURED" precedent). Max SINR learns from the received data, so the
     packets must come from the true patterns while the loop runs.
   - Check: zero knobs reproduce the published 30/75 case (36.396) bit-for-bit.
3. `pattern_noise_design` / `_shard` / `analyze_pattern_noise`, on the
   `weak_signal_*` model, writing `results/pattern_noise/`. Then a report template
   built with `build_cw_report` into `docs/anti-jammer-OFDM/pattern_noise.html`, and
   checked in the browser pane.

**Robustness sweep (one knob at a time).**
- Arrays and pairs: both arrays; the published 30/75 and 30/90 pairs plus the first
  10 random pairs of the statistics design.
- Cells: SNR 20 / JSR +20, SNR 20 / JSR +40, and the point-1 headline 5/5.
- Knob points:
  - phase bias RMS {0.5, 1, 2, 5}°;
  - gain bias RMS {0.25, 0.5, 1} dB;
  - σ {−40, −30, −20} dB at ℓ = 20°;
  - one combined point (proposed: 1°, 0.5 dB, −30 dB; confirm when the design is written);
  - the zero baseline.
- Seeds: 5 hardware builds × 1 noise seed.
- Size: 12 × 12 × 3 × 2 × 5 = 4,320 cases, about 20 core-hours, roughly 3.5 h on
  6 workers. Run at most 6 shards at once (8 ran out of memory in point 1).
- Contestants: max SINR (loading 30/10/3), fix 1, d&n (reference), no nulling; the
  oracle on the true patterns.

**Done.**
- The knob exists, is documented, and reproduces the clean results at zero.
- One figure per knob family.
- A sentence per method giving the tolerance at which it loses 3 dB.
- A recommended max-SINR loading.

---

## Point 3 — how fast does it react; how many samples to settle

**Asked.** If the jammer has a low duty cycle, does the covariance get time to settle on
it? How many samples does that take, and how long is that in a typical setting?

**What to tell the client up front.** The covariance does not have to "settle" to the
jammer's full power. The null only needs the jammer's eigenvalue to stand clearly above
the noise floor *and above the diagonal loading* (see H1.1). The direction is fixed as
soon as that holds, and power only sets null depth. The real limits are three separate
things, and the study should separate them:

1. **Estimation (physics).** For sample-matrix inversion, the Reed–Mallett–Brennan rule
   gives a 3 dB average loss at K ≈ 2N snapshots (≈ 12–16 for 6–8 elements). With
   diagonal loading it converges in about 2 × (interference rank) snapshots. **That is
   under 1 µs at 20 MS/s.** Samples are not the bottleneck.
2. **Memory (our choice).** The EMA (λ = 0.9) gives a newly-appeared jammer weight
   (1 − λᵏ) after k packets. A strong jammer dominates after one packet. A weak one,
   near the loading, may need several.
3. **Update cadence and decision logic (our choice).** Weights change once per 88 µs
   packet. D&n/fix 1 also pass through `classify_jammer_motion`, whose window is
   3 horizons = 30 packets (median of the angles seen). Measure whether that delays
   the first null or only the classification.

**Experiments.**

- **E3.1 — single-block SMI, no memory (λ = 0).** Sweep the block length K from 2 to
  1,760 samples. Report max SINR's SINR loss vs oracle, plus fix 1's detection
  probability and angle error, at JNR {5, 20, 40}. This gives the "samples needed"
  curve. It is cheapest to run first in narrowband antijam_clear (`simulate_snapshots`
  with K varied), then confirm 2–3 points on OFDM.
- **E3.2 — onset response in the delivered loop.** The jammer switches on at packet t₀.
  Count packets until each method is within 3 dB of the oracle, and its MER at
  t₀, t₀+1, …. Do the same at switch-off: how long the null is held, which is the known
  presence-lateness (~60 steps at strong JNR, set by jammer strength).
- **E3.3 — duty-cycled jammer.** Duty d ∈ {1, 0.5, 0.1, 0.01}. Run at two pulse
  lengths: longer than a packet (existing `'onoff'` behaviour) and **shorter than a
  packet**. The short case needs a per-sample jammer gate inside
  `simulate_ofdm_packet`, added as a new scenario field. Score the packets that
  overlap a pulse.

**Deliverable.** A table: method × JNR → samples to settle (E3.1), packets and µs to
recover (E3.2), and performance at each duty cycle (E3.3). Give it at 20 MS/s, with
40/80 MHz Wi-Fi as a scaling column. Add a short paragraph naming the bottleneck: we
expect the update cadence and the classifier window, not the sample count.

**Decisions to confirm at the start:** the "typical setting" to quote (20 MHz Wi-Fi,
one update per packet, or a hardware update rate the client has in mind); the duty
cycles and pulse lengths the client cares about (ask if they gave any).

**Status: done 2026-11-24.** Report: `docs/anti-jammer-OFDM/reaction_time.html`. Log: `notes.md` `[C3]`.
- **Samples are not the bottleneck.**
  - D&n and fix 1 form a good null from 2–6 samples (0.1–0.3 µs).
  - Max SINR needs 384–768 at SNR 20, because of signal self-cancellation. That is under half a
    packet.
  - Known-noise loading changes nothing beyond K ≈ 16–64.
- **Onset.**
  - D&n and fix 1 are protected on the first jammed packet if the receiver buffers one packet. On
    causal hardware that packet is lost in full.
  - The classifier does not delay the first null.
  - Max SINR waits for its memory to lift the jammer above the loading: 0–1 packets at JNR 40,
    6–44 at JNR 20, never within 3 dB at JNR 5.
- **Switch-off.** The null is held 73–155 packets (6–14 ms). Holding costs 0.3–1.7 dB.
- **Duty cycle.**
  - A jammer that returns within the hold is nulled at once: 352 µs pulses at d ≥ 0.1 and all
    5 µs pulses.
  - At d = 0.01 causal hardware loses each pulse's first packet.
  - Max SINR is diluted by duty, and short pulses at d = 0.01 leave it 3–23 dB short.
- **Bottleneck:** the update cadence/latency and the memory (λ, the 30-packet classifier), not the
  sample count.
- **Side finding for point 4:** the detector is conservative only because of its memory. A single
  packet false-alarms 35–95 % of the time, so any flush needs a stricter threshold.

**Decisions (confirmed 2026-11-23):**

- 20 MHz Wi-Fi, one update per 88 µs packet, with 40/80 MHz scaling columns. Both latencies are
  scored (same packet / next packet).
- Duty {1, 0.5, 0.1, 0.01}. Long pulses are 4 packets, short pulses 100 samples (5 µs).
- Delivered algorithms unmodified, plus a known-noise max-SINR what-if in E3.1.
- 8 pairs, 3 seeds (2 for E3.3), loadings 30 and 300.

---

## Point 4 — a scheduler that re-tests the jammer angle

**Asked.** An option to periodically re-test the jammer angle. It should follow a moving
jammer, or, more plausibly, one that goes on/off and reappears at a **new** angle.

**What exists, and what the scheduler actually adds.** In the simulation the detector
already runs every packet, and max SINR re-adapts every packet. So a naive "re-scan
every T" would look *no better* than the baseline. The scheduler earns its place in
two ways:

- **Compute.** MUSIC costs 42–126× the reactive path (brief §5.3). In hardware it will
  not run every packet. The scheduler decides when it runs: periodically, and
  **event-triggered** when the output power or a fast presence statistic jumps.
- **Stale memory.** After a jammer relocates, the λ = 0.9 covariance still holds the
  old position for ~10 packets. D&n's angle is the median over a 30-packet window. A
  trigger that **flushes or shortens the memory** (reset R to the current block, or a
  temporary small λ) should cut re-acquisition time for both methods. This is the
  likely real win. It is the same lever as "a shorter memory needs fast presence
  detection" in `antijam_clear/README.md`.

**Scope guard.** This is *re-acquisition*, not null *release*. Graded / confidence-
weighted release is closed (bounded at +0.9). Don't let the scheduler grow into it.
Slow drift is shelved (`docs/antijam_clear/shelved_drift.md`). Do not bring back the
Kalman predictor. A "moving jammer" here means hops plus slow moves within that record's
envelope.

**Build.**

1. **A new scenario behaviour, `'hop'`** (in the OFDM folder, e.g.
   `make_hop_scenario`). On at θ₁ for T_on, off for T_off, on at θ₂, and so on. Angles
   are drawn in scope. Run length is derived from the number of hops needed for
   statistics (≥ 8, per trap 2).
2. **A scheduler wrapper** around the existing loop. Knobs: `rescan_period_packets`
   (∞ = scan only on trigger), `trigger` (none / output-power jump / fast-presence
   eigenvalue), `trigger_threshold_db`, and `on_trigger` (nothing / flush covariance /
   temporary λ). The fast presence covariance must not supply its own noise reference
   (README trap: at λ = 0.5 it invents jammers 6–20 % of the time).
3. **Arms:** baseline (scan every packet, no flush); periodic at a few rates;
   triggered; triggered + flush. Run on both methods and both arrays.

**Metrics.** Per hop: packets to re-acquire (within 3 dB of oracle) and MER during the
first k packets. Over the run: track score (fraction within 3 dB) and achievable SINR,
printed together (brief §2.3). Also **scans per second**, so the result reads as
performance vs compute budget, not just a winner.

**Decisions to confirm at the start:** T_on / T_off and hop sizes; whether the
scheduler may reset the covariance (it is a change of behaviour of the delivered
method); the compute budget, if the client has one.

**Decisions (confirmed 2026-12-02, all as recommended):**

- **Hops.** T_on = 60 packets, 8 hops per run. Each new angle is drawn in scope, at least 15° from the
  previous one. T_off ∈ {0 (instant relocation), 20 packets (inside the hold), long (derived: predicted
  hold + 3 horizons)}. No drift.
- **Port JNR is constant at every hop angle** (point 1's port convention). The jammer's power is
  rescaled per hop.
- **Memory reset allowed, as separate arms**, in a new wrapper loop (antijam_clear unmodified):
  - baseline: scan every packet, the delivered loop;
  - periodic: T = 10 / 100;
  - trigger → scan burst (one horizon);
  - + detector-history reset;
  - + history reset + covariance flush (R ← this packet's block);
  - + history reset + temporary λ = 0.5 for one horizon.
  - The false-trigger rate is reported for every arm.
- **Trigger:** an output-power jump with the weights in use held fixed, w'R_t w / w'R_{t−1} w > X dB,
  X ∈ {3, 6, 10}. Upward jumps only (no release).
- **Scope:** port SNR 20 at JNR 20 / 40; clean hardware; max SINR at loading 30 and at the rule
  L = ε·N·SNR (≈ 53 irr4, ≈ 20 patchs); both latencies; the 8 pairs of point 3 × 2 seeds. No
  compute budget was given, so scans per second is reported as an axis.
- **Trigger, amended (2026-12-02, user's choice "run both as arms").** The output-power jump proved
  blind at JNR 20: hop edges moved it by only 0.4–1.9 dB, because the signal dominates the output. The
  whitened innovation λmax(R_mem^−½ R_t R_mem^−½) runs beside it as its own arms. It reads 13–46 dB at
  edges and has a 0.4 dB steady median.

**Status: done 2026-12-02.** Report: `docs/anti-jammer-OFDM/rescan_scheduler.html`. Log: `notes.md` `[C4]`.
192 runs, 1,344 scored hops. Code: `make_hop_scenario`, `run_scheduled_loop`, `cw_mer_batch_db`,
`scheduler_design` / `_shard`, `analyze_scheduler`, `test_scheduler` (4/4).
- **The memory decides, not the scan rate.**
  - The delivered every-packet loop misses relocations that arrive inside the hold. At JNR 20 its
    track is 31–54 %, and a third of relocations are never re-acquired within 60 packets (up to three
    quarters at JNR 40).
  - With a long gap the delivered loop is already at 100 % (d&n, fix 1).
- **Innovation trigger + flush** (history reset, R ← current block, 10-packet scan burst):
  - d&n and fix 1 re-acquire on the hop's first packet: track 100 % buffered, 98 % causal, in every
    cell the method can null. MER is within 0.1 dB of the oracle.
  - It uses 10 scans per hop: 15 % of the delivered scans at this dense hop rate.
  - Max SINR also gains: 68 → 93 % (irr4 J20 L30); 70–91 → ~100 % at J40.
- **The other arms fall short.**
  - Reset alone gives d&n about half; temporary λ 0.5 is fine only with an off gap at J20.
  - A scan burst alone, and periodic 10 / 100, are worse than the delivered loop. The classifier's
    30-scan median counts scans, so a slower schedule stretches the old angle's hold.
- **Triggers.**
  - The power trigger had 0 % hit at J20. On a trigger-only schedule it then never scans, giving no
    null at all.
  - The innovation trigger had 100 % hit and 0 false/s at 3 / 6 / 10 dB. Recommend 10 dB for margin.
  - Caveat: a false trigger + flush would act on one packet (35–95 % false alarm per point 3).
    Bursty-signal false triggers were not tested.
- **The held null is unchanged**, because the flush acts on rises only: 0.8 dB on irr4, 1.9 dB on
  patchs.
- **Limits the scheduler does not remove.**
  - d&n at J40 misses ~46 % of hops in any arm (narrowband null at the off-centre tone). Use fix 1.
  - Max SINR has a fixed-loading ceiling: L30 on patchs at J20 ~50 % never; rule L53 on irr4 at J20
    ~20 % never.
- **Follow-up 2026-12-03 (user: "go ahead"): hardware errors.** The run used the [C2] combined point
  and C5's 3 builds, with the same hops and packets as the clean seed-1 runs (paired). It covered
  relocation + 20-packet gap and these arms: every, p10, and innovation at 10 dB with reset / flush /
  λ. 192 runs; report section 5. `scheduler_shard(..., 'hardware')`, `analyze_scheduler_hw`,
  `test_scheduler` 5/5.
  - **Holds.**
    - The trigger had 100 % hit and 0 false/s in all 8 cells.
    - The flush still re-acquires on the first packet: the first-10 gap equals the rest of the hop.
    - It is still the best arm for every method (tied with λ for max SINR).
    - Its gain over the delivered loop is 10–11 dB MER at J20 and 13–17 dB at J40.
  - **Changes: the ceiling.**
    - d&n / fix 1 settle 2–2.6 dB short at J20 (track 65–77 %) and ~16.5 dB short at J40
      (track ≤ 2 %).
    - Max SINR is decided by its loading: irr4 L30 collapses; the rule L53 is the best method on irr4
      at J40; L30 is the best method on patchs at J40 (96 %).
    - Method choice on miscalibrated hardware: nulls at J20, max SINR (array-matched L) at J40.

---

## Sessions: how to split the work

| session | points | why |
|---|---|---|
| **A** | 1 | Self-contained, on existing machinery, needs only new SNR/JNR axes. Its headline cell and H1.1 (loading vs weak jammer) feed points 2 and 3. Do it first. |
| **B** | 2 | One structural change (truth array vs model array) plus a small study. It reuses session A's conditions for its quick test. Keep it separate so the truth/model split is reviewed on its own. It touches `run_ofdm_closed_loop`, the core loop. |
| **C** | 3 + 4 | **Merge.** Point 3 measures response time, and point 4 is a policy sized by those numbers (rescan period, flush). Both need the same new scenario support (jammer gating in time, onset and hop) and the same metric (packets to recover). Run point 3 first and report it, then point 4 in the same session. If the session grows long, split at that boundary, not in the middle. |

**Order: A → B → C.** C is independent of A and B in content. It could run in parallel
in its own worktree, but B and C both touch the loop and simulator
(`run_ofdm_closed_loop`, `simulate_ofdm_packet`). Running them one after the other
avoids a merge in the core files. If they do run in parallel, C adds its gating as a
new optional argument and B its truth array as another, and neither reformats shared
code.

**Merging A and B was considered and rejected.** A is a pure study and B is
infrastructure plus a study. Mixing them makes B's reproduce-at-zero check harder to
read.
