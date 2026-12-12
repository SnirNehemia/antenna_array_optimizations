# `antijam_clear` — a readable anti-jam beamformer

A deliberately simple reimplementation of the anti-jam milestone, built to be
**explained** rather than to win. Two approaches to the same problem, kept
separate on purpose:

1. **Detect, then null** — estimate where the jammer is and what it is doing,
   then shape the pattern accordingly. Explicit, geometric, legible.
2. **Maximise SINR directly** — solve in closed form for the weights that
   maximise output SINR, never locating the jammer at all.

It depends on `MATLAB/matlab_utils/` for CST parsing and pattern maths, and on
nothing in `MATLAB/antijam_utils/`. Results are written to
`MATLAB/antijam_clear/results/`, separate from the repository-level `results/`.

Runs on MATLAB R2020a. Background and the settled facts this is built on:
`docs/antijam_rewrite_brief.md`. Results and figures: `docs/antijam_clear/analysis.html`;
the method step by step: `docs/antijam_clear/walkthrough.html`.

---

## Units and polarization

`load_array` converts every pattern, once, to the square root of **realized gain**:

    G_n(theta, phi) = (2*pi / eta0) * |E_n(theta, phi)|^2 / P_in      (E at 1 m)

so an isotropic matched element has |e| = 1, and a source quoted at "S dB over noise" is
what an *isotropic* antenna would receive; each element's own gain adds to it. `P_in` is
the stimulated power: read from `.ffs` files (`load_ffs_array`), assumed to be CST's
default 0.5 W for `.txt` exports, which do not record it — `load_array` warns when it
assumes. With no jammer the ceiling is `S + 10 log10(sum_n G_n)`.

**The component is the polarization of the incoming waves**, so each array uses its
own: `Cross` for the `.txt` patch arrays (CST's `Copol` column there is their weak
component — 6.0 against −14.5 dBi per element at the target on `spacing0.6`),
x-referenced Ludwig-3 `Copol` for the `.ffs` arrays, `Theta` for the dipoles and
monopoles. Before 2026-10-08 every study ran in CST's `Copol`; all numbers below are
from the re-runs, except where marked.

---

## Deliberate omissions

Everything here was present in the previous implementation and is left out on
purpose. Each entry says what it cost, so the trade is on the record and so the
delivery version can pick any of them back up without re-deriving why.

### Fast presence covariance — *flagged for the delivery version*

A **second** covariance EMA at a much shorter memory (`lambda = 0.5`), used
**only** for presence detection and never to form weights. The principle: a
detector slower than the beamformer cannot resolve edges the beamformer already
smooths.

- **Measured worth:** presence error against the true duty cycle fell from
  0.46 / 0.32 / 0.14 to 0.13 / 0.06 / 0.03 at toggle periods of 4 / 10 / 25 s.
  The anticipatory branch went from firing on ≤1.3% of steps to 1.4–4.7%.
- **Cost of omitting it — measured here, and worse than "one horizon late".**
  The source threshold sits just above the *noise floor*, but a strong jammer's
  eigenvalue starts far above it: on `spacing0.6` at JNR 20 dB it peaks **27.5 dB**
  above the threshold. The EMA decays it by only `−10·log10(λ) = 0.46 dB/step`,
  so the residual needs **≈60 steps** to fall below the threshold. The jammer is
  off for 10 steps at a time, so **the off state is never observed at all** —
  presence reads 100% against a true duty cycle of 50%, and the demo's on/off
  jammer is classified `steady`. The general form is

  `steps to notice the jammer left = (jammer eigenvalue excess in dB) / (0.46 dB per step)`

  which is set by *jammer strength*, not by the toggle period.
- **What it costs: the null is never released.** `steady` and `onoff` both
  hold the null through every silence, so no burst is ever met unprotected —
  but the null's price in receiver noise is paid on every silent step. Bounded
  by re-scoring each on/off run with the plain beam swapped in on exactly the
  silent steps (`analysis_onoff.m`, `analysis_release_16el.m`; three seeds,
  delivered settings, 50% duty):

  | array | elements | release worth |
  |---|---|---|
  | spacing0.6 | 16 | 0.00 – 2.80 dB |
  | spacing0.6_disturbed3 | 16 | 0.02 – 2.71 dB |
  | patchs_with_monopoles | 6 | 0.43 – 0.46 dB (0.70 at 25% duty) |
  | irregular_array_1 | 23 | 0.01 – 0.83 dB |
  | irregular_array_2 | 23 | 0.03 – 0.52 dB |

  **Approach 1's remaining gap is the held null**: with a 30 dB jammer, equal to
  this bound within 0.01 dB. What sets it is geometry alone: on every silent step a
  held two-point null costs exactly `-10 log10(1 - rho^2)` dB, with
  `rho = |e_s' e_j| / (|e_s| |e_j|)` — measured against that over 308 cells on four
  arrays, 298 agree within 0.014 dB at every strength; the ten that do not are a
  10 dB jammer the elements receive at −5 to −15 dBi, where the null lands a few
  degrees off or is never placed. Farther from the signal is not cheaper; lower
  rho is. Above 3 dB per silent step (rho > 0.7) the track score halves, because
  every silent step is scored off track.
- **How to add it back:** call `sample_covariance` a second time with its own
  `previous_covariance` and its own lambda, and feed it only to the presence
  test in `classify_jammer_motion`. One extra line of carried state; it must
  never reach the weight solve. Then let `absent` return the quiescent beam
  within a step or two of silence, rather than after the classifier window.
- **The trap in building it — measured.** A thin covariance invents jammers.
  In a run with no jammer at all, the existing eigenvalue test reports one on
  **100%** of steps at lambda 0, **6–20%** at 0.5 (spacing0.6, irregular_array_1),
  and **0%** from 0.7 up, because the noise-floor estimate (median of the smaller
  half of the eigenvalues) reads 0.40–0.42, 0.66–0.68 and 0.76–0.77 of the truth. A lambda-0.5 presence
  covariance therefore must not supply its own noise-floor reference. One
  option, not yet tested: take the reference from the slow covariance and only
  the eigenvalue from the fast one.
- **Not yet measured:** what a real release rule costs at the next onset if it
  sees the returning jammer late. The bound above assumes it does not.

### CV-Kalman direction predictor — *and the whole drift path*

A constant-velocity Kalman filter on `[theta, theta-dot, phi, phi-dot]`, extrapolating a
derived lead. Worth **+35 points** on the drifting-jammer score (55.0 → 90.1) in the
previous implementation, and provably inert on steady and on/off runs.

**Drift was shelved on 2026-09-14 and the drift branch deleted** — so neither the filter
nor the simpler arithmetic lead that stood in for it is present. Deleting the branch
*improved* the intermittent case by up to 5.8 dB, because during a silence the angle
estimate wanders and a line fit reads that wandering as motion, then amplifies it.

**The full record is `docs/antijam_clear/shelved_drift.md`** — the envelope, the
measurements, the two lead variants that were tried, and the conditions for restoring it.
Two durable findings worth repeating here, because they are what stop this being
reopened the wrong way:

- **A Kalman filter is not the lever.** The aim is `angle + rate x lag`, and a filter can
  only improve the *rate*. Feeding the loop the **true** rate upper-bounds every rate
  estimator that could exist: measured at **1.1 to 1.5 dB** depending on which lag the
  lead used. Feeding it the true *angle* instead reached the oracle. **Eight to ten dB
  sits in the angle; at most 1.5 dB in the rate.**
- **The lever is lambda**, the covariance memory — worth **+8.3 dB at 1 deg/step**. But a
  shorter memory **breaks the on/off case** unless presence detection is fast enough to
  suppress angle estimates taken while the jammer is silent. **The fast presence
  covariance above is the prerequisite.** Order of work: presence detector first, shorter
  memory second, and the Kalman filter not at all.

### Two-component ("total") polarization

Only one polarization component is loaded. With two, each source becomes rank-2
instead of rank-1, MUSIC needs a model order of two per source, and every
`|wᴴe|²` becomes a sum over components.

- **Cost of omitting it:** each array is simulated in its own polarization only,
  and a jammer arriving in the orthogonal one is not modelled.
- **How to add it back:** call `load_array` twice and carry a second cube; see
  the `[FUTURE]` notes in `load_array`, `steering_vector` and
  `simulate_snapshots` for the exact shape changes.

### Mode S, the frequency/notch layer, campaign runners

Scalar-SINR algorithms (SPSA, bandit), the waveform and RF-notch layer, and
every campaign runner, arm sweep and opt-in config block. Out of scope for a
readable Mode C implementation; none of it is load-bearing for either approach
here.

---

## Both direction finders are kept; MUSIC is the one that aims the null

`estimate_jammer_angle` computes two spectra every step and reports both. **MUSIC** places the null;
the **power scan** (Bartlett) is reported for comparison and never used. There is deliberately no
switch between them — the comparison is an output, not a setting.

**Each owns a regime, and the choice follows from which regime is in scope.**

- **MUSIC wins when the signal dominates.** A power scan measures the *total* power arriving from
  each direction and cannot separate a weak jammer from a strong signal's sidelobes. Measured on
  `spacing0.6` with the signal 10 dB above the jammer, the power scan's largest peak outside the
  guard sat at **azimuth 302°** when the jammer was at 0°, and was **6.87 dB higher** than the true
  direction — a sidelobe of the wanted signal.
- **The power scan wins when the jammer moves.** A jammer smeared across the covariance memory is no
  longer a point source (source count reads 3 on 91 of 120 steps of a drifting run), so MUSIC makes
  its noise subspace orthogonal to the whole *track* and its peak inside that arc is arbitrary: max
  error 13.5° against the power scan's 6.0°.

Drift is shelved, which removes the power scan's only advantage. MUSIC was better or equal in all 12
strength cells and reached a track score of 100 in every one (measured 2026-09-14 in CST's weak
`Copol` component, before the change to realized gain; not re-run — in the re-runs MUSIC's aim is
exact wherever the jammer reaches the elements above ~5 dB over noise):

| array | cell | power scan | MUSIC | achievable |
|---|---|---|---|---|
| spacing0.6 | S strong / J weak | 20.1 dB · score 5 | **32.1 dB · 100** | 32.2 dB |
| spacing0.6 | S strong / J strong | 21.0 dB · score 53 | **32.1 dB · 100** | 32.2 dB |
| spacing0.6_disturbed3 | S strong / J weak | 26.8 dB · score 0 | **37.3 dB · 100** | 37.9 dB |
| patchs_with_monopoles | S strong / J weak | 14.8 dB · score 0 | **36.0 dB · 100** | 37.4 dB |

**If drift is ever unshelved, revisit this** — the condition is written into
`estimate_jammer_angle`'s header, and switching back is one line.

**The signal's mirror is masked too, on mirror-ambiguous arrays** (fix of 2026-11-26, found by the
OFDM pattern-noise study [C2]). On `ManyDipoles`, e(θ) = e(180°−θ), so the signal is also a MUSIC
peak at its mirror, outside the guard and exactly as tall. With OFDM packets and an off-centre CW
jammer the mirror out-peaked the jammer (49.4 vs 45.0 dB), and `classify_jammer_motion`'s fold
mapped it back onto the signal: the null sat on the target. The mask removes the directions whose
unit steering vector matches the signal's above 0.99 — the mirror point, not a sector. A guard-wide
mirror sector was tried first and measured harmful: MUSIC resolves jammers 5–10° from the mirror,
and hiding them cost up to 26 dB. Narrowband regression on `ManyDipoles` (112 steady cases, old vs
new): 103 bit-identical, max-SINR identical everywhere. Of the 9 that change, four have the jammer
exactly on the mirror, where the oracle is also at −20 dB. The other five have the jammer near the
pole (θ 170–180°), in the Theta pattern's null, where it is barely detectable. There the detector
now aims next to the signal instead of on it: −1.0 to −2.9 dB in four cases, +2.3 dB in one. The
mean change is −0.05 dB. Arrays that are not mirror-ambiguous are untouched.

**Process note.** This defect was invisible for a long time because every earlier check compared
only the *elevation* estimate against truth; the azimuth was never validated, and at weak signal it
happened to be right. A confident, sharply-peaked spectrum pointing 302° away from the jammer
produces no error and no warning. **Check estimators against ground truth on every coordinate.**

---

## Drift is shelved

The drift branch was removed from `classify_jammer_motion` on 2026-09-14, and removing it *improved*
the intermittent case — up to 5.8 dB, never materially worse. The full record, the measurements, and
the conditions for restoring it are in `docs/antijam_clear/shelved_drift.md`.

`make_scenario` can still generate a `'drift'` scenario so the capability can be re-measured without
rebuilding the generator.

---

## Not to be reintroduced

Two features were built, measured at scale and rejected. They are recorded here
so they are not proposed again as improvements.

- **Graded / confidence-weighted null release.** Scored 76.1 against the binary
  policy's 80.6 and was worse on half the cells. More decisively, *best-of-
  {none, binary} per cell* — a bound no real switching rule can beat — scores
  81.5. The entire family is capped at **+0.9 mean and zero extra passing
  cells.**
- **Data-driven adaptive diagonal loading.** Measured at **+0.00 pp across all
  90 cells**, and it was the direct cause of two arrays being unable to run.
  (Diagonal loading itself is mandatory — it is the *adaptive* variant that is
  worthless.)
