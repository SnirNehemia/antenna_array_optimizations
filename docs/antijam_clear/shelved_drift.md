# Shelved: the drifting-jammer path

**Decision, 2026-09-14:** focus on the on/off case; park drift. This note is the
whole record, so nobody has to re-derive it. The code for the drift branch is
gone — deleting it was a *performance improvement*, not just a scope cut (§1).

What remains in the code: `make_scenario` can still generate a `'drift'`
scenario, so the capability can be re-measured without rebuilding the generator.
`classify_jammer_motion` has no drift branch, so such a run now measures how the
steady path copes with a moving jammer.

---

## 1. Why deleting it made the on/off case *better*

During a long silence the beamscan peak wanders — measured ranging over **41° to
145°** while the jammer sat at 55° — because there is no jammer in the covariance
to lock onto. The old drift branch fitted a line through that wandering, read it
as motion, called it `drifting`, and then **amplified it by the lead**. When the
jammer switched back on the null was aimed at 67.6° instead of 55°: **18.5 dB
below the oracle during precisely the steps that mattered.**

Gap to the oracle [dB], drift branch **on → off**, 3 seeds:

| array | duty 25 % / p40 | duty 10 % / p40 | duty 10 % / p20 | duty 50 % / p20 | achievable |
|---|---|---|---|---|---|
| spacing0.6 | 6.5 → **0.7** | 4.7 → **1.2** | 2.4 → **0.8** | 0.2 → 0.2 | 12.2 dB |
| spacing0.6_disturbed3 | 1.8 → 1.8 | 2.7 → **2.3** | 1.7 → 1.7 | 0.6 → 0.6 | 17.9 dB |
| Monopoles | 0.9 → 0.8 | 1.2 → 1.3 | 1.0 → 1.0 | 0.5 → 0.5 | 6.2 dB |
| ManyDipoles | 0.1 → 0.1 | 0.3 → 0.2 | 0.2 → 0.2 | 0.1 → 0.1 | 10.7 dB |

Up to **5.8 dB recovered**, never materially worse (the one +0.1 is seed noise).

**Design lesson worth keeping:** a predictor that extrapolates is only safe while
its input is trustworthy. The lead multiplied the fitted rate by the covariance's
mean age, so it amplified estimator noise ninefold — and estimator noise is
exactly what a silent jammer produces.

## 2. What the drift path achieved before removal

On `spacing0.6`, jammer drifting away from a signal at 30°:

| drift rate | detect + null | achievable | aim error | score |
|---|---|---|---|---|
| 0.25°/step | 10.0 dB | 11.2 dB | 0.37° | 82 |
| 0.50°/step | 8.2 dB | 11.2 dB | 0.92° | 60 |
| 1.00°/step | 0.3 dB | 11.1 dB | 4.36° | 25 |
| 1.50°/step | −4.2 dB | 11.0 dB | 5.61° | 3 |

**Qualified to ≈0.5°/s, broken by 1.5°/s.** The previous (`antijam_utils`) stack,
with a constant-velocity Kalman filter, was qualified to ≈10°/s — roughly a
**20× wider envelope**. Data: `results/drift_envelope.csv`.

The mechanism: the beamscan lags the jammer by `rate × mean age of the
covariance`, measured at 4.65° against 5.0° predicted from λ alone. The lead
corrected that, capped at the guard sector (half a beamwidth), which was inert
below 1.26°/step and rescued the high-rate collapse (2°/step: −14.1 → −4.7 dB).

**Two lead variants were measured.** The lead was first computed from the covariance's
effective window length `1/(1-lambda) = 10`, and later from its *mean age*
`lambda/(1-lambda) = 9`, which is the correct one: dividing the observed lag by the drift
rate gives 9.00 steps exactly at 0.10 and 0.20 deg/step. The mean-age version is about
1 dB better and gives the slightly stronger figures (score 65 → 99 rather than 65 → 98,
aim error -0.37 deg rather than +1.53 deg). Both are quoted in places; neither changes any
conclusion, and both are now historical since the branch is gone.

## 3. Do NOT reach for a Kalman filter first — it is bounded at ≈1 dB

The aim was `angle + rate × lag`. A filter can only improve the **rate** term, so
feeding the loop the *true* rate upper-bounds any rate estimator that could
exist. Feeding it the true *angle* separates which half is binding.

| drift rate | shipped | perfect rate *(bounds any filter)* | perfect angle | oracle |
|---|---|---|---|---|
| 0.25°/step | 10.0 dB | 11.1 dB | 11.2 dB | 11.2 dB |
| 0.50°/step | 8.2 dB | 8.3 dB | 11.2 dB | 11.2 dB |
| 1.00°/step | 0.3 dB | 1.4 dB | **11.1 dB** | 11.1 dB |
| 1.50°/step | −4.2 dB | −6.6 dB | **11.0 dB** | 11.0 dB |

**A perfect rate estimator is worth ≤1.1 dB**, and above 1°/step it is *worse*,
because past about a beamwidth of travel per horizon the `rate × lag` model
itself stops holding and the correction overshoots. **Nearly 10 dB sits in the
angle, ~1 dB in the rate.** Given the right angle, the two-point null already
matches the oracle to 0.1–0.3 dB — nothing is wrong with the beamformer.
Data: `results/predictor_bound.csv`.

## 4. The real lever is λ — and it is a drift-only argument

Shortening the covariance memory is worth far more than any filter (5 seeds,
spread ±0.1–0.4 dB):

| drift rate | λ = 0.90 | λ = 0.70 | gain |
|---|---|---|---|
| 0.50°/step | 8.0 dB | 10.9 dB | +2.9 dB |
| 1.00°/step | 0.2 dB | 8.5 dB | **+8.3 dB** |
| 1.50°/step | −4.3 dB | 5.2 dB | **+9.5 dB** |

Across four arrays at matched steering coherence, **λ = 0.80 was ≥ λ = 0.90 on
all 8 drift-and-on/off cells** (deltas `+5.5 +0.3 +0.0 +5.9 +0.0 +0.0 +0.2 +0.0`)
and roughly doubles the qualified drift rate. Data:
`results/lambda_across_arrays.csv`.

**λ stays at 0.90 while drift is shelved**, because on/off gained +0.0 dB from
the change — the entire case for 0.80 was drift. If drift comes back, start at
**λ = 0.80**.

Two cautions if it does:

- **`ManyDipoles` is non-monotonic in λ** (0.50 and 0.80 fine, 0.70 and 0.90
  poor, on two independent sweeps). No mechanism established. It is the
  mirror-ambiguous array, so the fold is the obvious suspect — but that is a
  hypothesis, not a finding.
- **A shorter memory is not free.** At λ = 0.70 with a 25° separation the on/off
  case collapsed 12.1 → 4.4 dB, by the same wandering-angle mechanism as §1. A
  short memory is only safe once presence detection is fast enough to suppress
  angle estimates taken while the jammer is silent.

## 5. Sensitivity differs far more than the optimum does

Spread in SINR across λ ∈ {0.50 … 0.90}, drift at 1°/step:
`spacing0.6` **7.5 dB** · `ManyDipoles` 5.9 dB · `spacing0.6_disturbed3` 2.2 dB ·
`Monopoles` **0.6 dB**.

It tracks beamwidth: narrow-beam arrays have sharp nulls that punish angle error,
broad-beam arrays sit near their own ceiling whatever you do. `Monopoles` is
within 0.4 dB of its 6.3 dB ceiling at every λ tested.

## 6. Related feasibility result

`patchs_with_monopoles` at target (30°, 0°) has **no valid jammer placement at
all** — steering coherence is 1.000 everywhere outside its 82.8° guard sector,
which is why its oracle reads −18.5 dB. Its profile (huge guard + mirror
ambiguity) predicts this before any run. Not a λ result; a geometry result.

---

## 7. Shelving drift changed which direction-finder is used

The power scan and MUSIC are both computed every step; only one aims the null. **Each owns a
regime**, for a physical reason:

- **MUSIC wins when the signal dominates.** A power scan measures the *total* power from each
  direction and cannot tell a weak jammer from the sidelobe of a strong signal. Measured on
  `spacing0.6` with the signal 10 dB above the jammer, the power scan's largest peak outside the
  guard sat at **azimuth 302°** when the jammer was at 0° — 6.87 dB *higher* than the truth, and a
  sidelobe of our own signal.
- **The power scan wins when the jammer moves** (§2's mechanism): MUSIC's spectrum goes
  near-singular along the whole smeared track, max error 13.5° against the power scan's 6.0°.

With drift shelved, the power scan has no remaining advantage, so **MUSIC now places the null**.
It was better or equal in all 12 strength cells and reached a track score of 100 in every one,
gaining up to 21 dB:

| array | cell | power scan | MUSIC | achievable |
|---|---|---|---|---|
| spacing0.6 | S strong / J weak | 20.1 dB · score 5 | **32.1 dB · 100** | 32.2 dB |
| spacing0.6_disturbed3 | S strong / J weak | 26.8 dB · score 0 | **37.3 dB · 100** | 37.9 dB |
| patchs_with_monopoles | S strong / J weak | 14.8 dB · score 0 | **36.0 dB · 100** | 37.4 dB |

**If drift is unshelved, revisit this first.** Switching back is one line in
`estimate_jammer_angle`, and the condition is written into that file's header.

A process note worth keeping: this defect was invisible for a long time because every earlier check
compared only the **elevation** estimate against truth. The azimuth was never validated, and at weak
signal it happened to be right. **Check estimators against ground truth on every coordinate.**

---

## Restoring drift

1. Set `FORGETTING_LAMBDA = 0.80` in `run_demo.m` (everything else re-derives).
2. Re-add a drift branch to `classify_jammer_motion` — **but gate it on presence
   being trustworthy**, or it will reintroduce the §1 failure. The fast presence
   covariance (see `MATLAB/antijam_clear/README.md`, "Deliberate omissions") is
   the prerequisite, not an optional extra.
3. Do not start with a Kalman filter (§3).

*Part of: Antenna Array Pattern Optimization Tool — anti-jam clear
reimplementation. Written 2026-09-14.*
