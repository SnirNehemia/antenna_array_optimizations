# Max SINR diagonal loading: what it does, and a plan to set it

Drafted 2026-11-25. Follows points 1–3 of `client_meeting_2026-11-02_plan.md`. Each of those
points ended on the loading (H1.1, the C2 heavier-loading follow-up, C3's onset delay).

**Working rule (carried over from the client plan).** Use AskUserQuestion often rather than
assuming. Ask clear questions, each with a recommendation. The open decisions are in §6.

---

## 1. What the loading does

`max_sinr_weights` solves `w ∝ (R + δI)⁻¹ e_s`, with `δ = L · σ²`, where L is `loading_factor`
and σ² is the estimated noise floor. Write R in its eigenvectors as
`R = Σ (μ_i + σ²) u_i u_i'`. Relative to the quiescent beam `e_s`, the weight's component along
each u_i is scaled by

```
g_i = (σ² + δ) / (μ_i + σ² + δ)  =  1 / (1 + μ_i / ((1 + L) σ²))
```

For one jammer, `μ_j ≈ N · JNR_port · σ²`, so the null depth relative to the quiescent sidelobe is

```
depth_dB ≈ −20 log10( 1 + N · JNR / (1 + L) )
```

Checked on an 8-element λ/2 ULA (exact covariance, jammer at 40°). The rule matches to 0.2 dB
at every point:

| port JNR | L = 1 | 3 | 10 | 30 | 100 | 300 | 1000 |
|---|---|---|---|---|---|---|---|
| 5 dB  | −22.5 | −17.1 | −10.2 | −5.1 | −1.9 | −0.7 | −0.2 |
| 20 dB | −51.9 | −45.9 | −37.2 | −28.4 | −18.8 | −11.1 | −5.0 |
| 40 dB | −91.9 | −85.8 | −77.1 | −68.1 | −57.8 | −48.3 | −38.0 |

Three consequences:

- **The loading is a threshold.** An eigen-direction with power well above `(1+L)σ²` is
  suppressed. One well below it is left at the quiescent pattern.
- **Above the threshold, a heavier loading makes the null shallower, never deeper.** Each
  10 dB of extra loading costs about 20 dB of null depth on every jammer.
- **The suppression is already power-weighted.** A jammer 20 dB stronger gets a null about 20 dB
  deeper, at any L. The loading shifts the whole curve and does not change its shape.

**Why heavy loading still wins at high SNR.** The signal is inside R (MPDR). Any steering
mismatch ε leaves a signal component of power about `N · SNR · ε²` outside `e_s`. To the
solver, that component is interference, and above the threshold it is cancelled. That is
self-cancellation. The same toy array with the signal 1° off its assumed direction shows
it (SINR loss against the oracle, in dB):

| SNR / JNR | L = 1 | 3 | 10 | 30 | 100 | 300 | 1000 |
|---|---|---|---|---|---|---|---|
| 5 / 5   | 5.9 | 2.6 | 0.8 | **0.7** | 1.3 | 1.6 | 1.7 |
| 20 / 5  | 34.0 | 28.0 | 19.3 | 10.9 | 3.8 | 1.9 | **1.8** |
| 20 / 20 | 34.0 | 28.0 | 19.3 | 10.9 | 3.7 | **3.5** | 7.7 |
| 20 / 40 | 34.0 | 28.0 | 19.3 | 10.9 | 3.5 | **0.9** | 1.1 |
| 0 / 20  | 1.4 | 0.6 | **0.2** | **0.2** | 0.9 | 3.6 | 7.9 |

So the right L lies in a **window**:

```
N · SNR · ε²   ≲   (1 + L) σ²   ≪   N · JNR
 (keep the signal leak below the threshold)     (keep the jammer above it)
```

- The bottom of the window rises with SNR and with mismatch (calibration error, look-angle
  error, band squint).
- The top falls with weaker jammers.
- When the two cross, no loading works. This is point 1's weak-jammer case at high SNR.

This explains the measured rule of thumb from C2, "best L ≈ N · SNR_port − 11 dB". The
−11 dB is effectively the mismatch term ε², and the rule fails once the jammer drops into the
window.

**Correction (2026-11-26).** The edge is not `N · SNR · ε²` but `N · SNR · ε`. Cox's mismatch
formula with loading gives a self-cancellation loss of 10 log10(1 + ε²(2y + y²)),
y = N · SNR / (1 + L); it reproduces the toy table above to 0.1 dB at L ≤ 30 (1° off an 8-element
ULA, ε² = −18 dB). The loss reaches 3 dB when 1 + L = N · SNR · ε, halfway in dB between the
signal and its leak. So the rule's constant c is ε itself. At the combined point,
ε² ≈ (1 − 1/N)(phase² + gain² + σ²) = −24 dB, ε = −12 dB, against the fitted −12.5 dB; and
c moves 3 dB per doubling of the error, as E1 found (½×: −12 to −17, 2×: −7 to −12).

**Your intuition, in these terms.**

- **The threshold reading is right.** The loading sets how far above the noise an interference
  direction has to be before it gets nulled.
- **"Larger loading gives deeper nulls" is backwards.** Larger loading gives shallower nulls,
  even on big jammers. It wins only when the shallower null is still deep enough, while the
  signal stops being cancelled.
- **The "weighted null" already exists.** It is the 1/power weighting in R⁻¹.
- **What your idea actually describes** is a **selective, full-depth null**: null fully every
  direction above a power threshold and leave the rest untouched. That is a different
  beamformer, the eigenspace / dominant-mode-rejection family. On a toy array it would decouple
  "what to null" (the threshold) from "how deep" (always full depth). To be safe from
  self-cancellation it must first project the look direction out (`P R P`, as
  `refine_jammer_direction` already does). It is offered as an optional contestant in E4.

---

## 2. Already measured, and not to be re-run

- **C1 (5/5, mismatch-free measured band):** L 30 → 10 → 3 → 1 cuts the gap at 30/75 from
  2.80 → 0.19 dB (irr4) and from 5.41 → 0.79 dB (patchs). Max SINR's gap peaks at JNR 5–10.
- **C2 (hardware error, combined point 1° / 0.5 dB / −30 dB, SNR 20 / JSR +20):**
  - irr4: gap 18.1 / 8.7 / 3.1 / 2.5 dB at L 30 / 100 / 300 / 1000;
  - patchs is best at 100 (1.1 dB), and 300 / 1000 cost 4 / 12 dB on clean hardware;
  - the "N · SNR_port − 11 dB" rule was fitted on 2 arrays × 2 cells.
- **C3:** max SINR's onset waits until its memory lifts the jammer above the loading
  (6–44 packets at J20, never at J5, at L30). Heavier loading lengthens this.
- **Closed:** *data-driven adaptive loading* (+0.00 pp over 90 cells, and it crashed two arrays;
  brief §3.1). This study sets L **per deployment, from configured quantities** (nominal port
  SNR, array, calibration class), never from the live covariance. E4 is a different algorithm,
  and its threshold is also fixed per deployment.

---

## 3. Questions the study answers

1. Where is the window, as a function of port SNR, port JNR, mismatch and N, on real arrays?
2. Does a fixed per-deployment rule (proposed: `L = N · SNR_nom,port · c`) stay within a stated
   margin of the per-cell best L? What is the regret when the actual SNR differs from the
   nominal by ±10 dB?
3. Where the window closes (weak jammer, strong signal), is it closed for every L? If so, what
   does the client do: switch to d&n / fix 1, or accept the loss?
4. *(If E4 is approved.)* Does a selective full-depth null beat the best diagonal loading where
   the window is narrow or closed?

---

## 4. Experiments

**E1. The window map, analytic (narrowband, exact covariance, no packets).**
- Measured carrier patterns, with the truth array from `perturb_array_patterns` for mismatch.
- Exact R = signal + jammer + σ²I, so there is no estimation error and each point costs
  microseconds.
- Axes:
  - L: 1, 3, 10, 30, 100, 300, 1000, 3000;
  - SNR_port: −5 to 30 dB in 5 dB steps;
  - JNR_port: −5 to 50 dB in 5 dB steps;
  - mismatch: clean, ½× combined, combined, 2× combined;
  - angle pairs: the statistics design's pairs;
  - arrays: all 7 arrays (2 swept + 5 others) to test whether the rule generalises.
- Readout per cell: best L, the window (the range of L within 1 dB / 3 dB of the best), and the
  loss at L = 30.
- Purpose: a cheap, dense map that says where E2 has to look. It also checks the depth formula
  against measured patterns.

**E1 status: done 2026-11-25.**
- Code: `MATLAB/anti-jammer-OFDM/loading_window/`, a self-contained subfolder with its own
  README. Results are in `loading_window/results/`. Log: `notes.md` `[C5]`.
- Scale: 7 arrays × 100 pairs × 10 hardware variants × 96 cells × (8 L + 8 τ), about 1.1 M
  cases, in 4–7 min per array.
- Tests: 5/5 PASS (depth rule within 0.18 dB on a ULA; selective-null limits).

E1 findings:
- **Clean hardware: the lightest loading is always best.** Loading only costs null depth there.
  L = 30 costs up to 1.4–5.3 dB, worst cell per array.
- **With mismatch the window is real, and it moves with both SNR and JNR.** The best L rises
  with SNR (the leak) and with JNR (the jammer edge moves up). A band of cells around
  SNR ≥ 15, JNR 0–20 is closed for every L: the leak and the jammer sit at the same level.
- **The C2 rule generalises.** Fitted over all cells, `10·log10 c` is −10 to −14 dB at 1×
  mismatch on all 7 arrays, with a worst regret of 1.5–3.6 dB. It moves with calibration:
  −12 to −17 dB at ½×, and −7 to −12 dB at 2×.
- **For comparison, any fixed L has a worst regret of 9–29 dB at 1×** (L = 30: 23–29 dB;
  L = 300: 8–14 dB).
- **The selective null (E4) confirms the decoupling.**
  - Inside its window it sits at the oracle: a median best loss of 0.01–0.09 dB, against
    0.12–0.65 dB for the best L.
  - Its 1 dB window is about 3 decades wide; loading's is about 1.
  - With one fixed value per nominal SNR at 1×, it keeps more JNR cells within 3 dB:
    9–10 of 12 against 5–9 at SNR 20, and 5–6 against 1–3 at SNR 30.
  - It wins by more than 1 dB in 18–36 of 96 cells and loses in 0–6.
  - It also reopens some closed cells (closed cells at 1×: 12–20 against 17–33).
- **But the selective null falls off cliffs, where loading degrades gracefully.**
  - τ too high: no null at all (the quiescent loss, up to 49 dB).
  - τ too low: it picks the signal leak and cancels the signal (49 dB at SNR 20 / JNR 50 /
    τ = 1, where L = 1 loses 27 dB).
  - On an *estimated* covariance a threshold can also toggle from packet to packet, and the
    noise floor is biased low (C3). E2 must measure both before the selective null is
    recommended.

**E2. OFDM confirmation on the measured band.**
- Arrays: both swept arrays, using C2's truth-array loop (`run_ofdm_closed_loop`, 8th argument).
- Loadings go in as `extra_approaches` calling the unmodified `max_sinr_weights`. One packet set
  serves every L.
- Axes:
  - SNR {0, 5, 10, 20};
  - JNR {−5, 0, 5, 10, 20, 40};
  - L {1, 3, 10, 30, 100, 300, 1000};
  - hardware: clean and combined;
  - 12 pairs (2 published + 10 random), 3 seeds or builds.
- Size: 2 × 4 × 6 × 2 × 12 × 3 = 3,456 cases at about 3.5 s, about 3.4 core-hours. That is about
  1 h on 4 workers. Run at most 4 batch MATLABs at once (the C3 memory limit).
- Readout: the same as E1, plus Wi-Fi rate success. It also gives the E1-vs-E2 agreement per cell,
  which shows where the analytic map can be trusted.

**E2 status: done 2026-11-25.**
- Code: `loading_window/loading_ofdm_{design,shard}.m`, `analyze_loading_ofdm.m`. Results are in
  `loading_window/results/ofdm/` and `results/loading_ofdm.{mat,json}`. Log: `notes.md` `[C5]`.
- Scale: 3,456 cases (with the selective null at 7 τ, per D4), about 4 s each, 1 h on 4 workers.
- Each case also stores E1's analytic loss for the same case, so the agreement is paired.

E2 findings (median over the 36 cases of a cell):
- **E1's map holds on packets.**
  - The best L agrees within one grid step in 93 of 96 cells.
  - Paired |packet − analytic| loss: median 0.2–0.5 dB, p90 about 1 dB.
  - Clean hardware: L = 1 stays best within 0.1 dB.
- **The rule transfers, with c a few dB higher.**
  - E1's c (−11 / −14 dB) scored on E2: worst regret 2.6 / 1.8 dB (irr4 / patchs).
  - Refitted on E2: −8 / −13 dB, worst regret 1.0 / 0.8 dB.
  - The best fixed L: 5.4–5.5 dB; the delivered L = 30: 5.4 / 6.4 dB.
- **The closed band is real.** At SNR 20 / JNR 5–10, every L loses 5–7 dB. The selective null
  does not open it.
- **Selective null on packets** (combined hardware):
  - It wins by more than 1 dB in 4 cells per array and loses in 1 (patchs, 20/5).
  - Closed cells: 2 against 3 (irr4) and 3 against 4 (patchs).
  - Best fixed τ = 10: worst regret 3.0 / 3.7 dB, against 5.4 / 5.5 dB for the best fixed L.
  - Rate ≥ 16 dB, patchs: 0.40, against 0.34 for the best L (the oracle is 0.45).
  - **Toggling is negligible:** at most 6 % of a cell's cases change their direction count
    between packets, and none at τ ≥ 100.
  - **The low cliff remains:** τ = 1 has a 39 dB worst regret on irr4, so τ must stay at or
    above about 10.
- Not covered: on/off jammers, where the onset and the C3 noise-floor bias matter for the
  selective null. This is the onset part of E3.

**E3. Choosing the rule (analysis only, from E1 and E2).**
- Candidate rules:
  - (a) L = 30 fixed (delivered);
  - (b) L from nominal SNR with c fitted;
  - (c) a per-array constant;
  - (d) per-cell best, as the upper bound.
- Score each rule by its median and worst regret against (d). Score it at the nominal SNR and
  with the actual SNR at ±10 dB from the nominal (a deployment misconfigured or link-varying).
- Report the onset cost of the recommended L by re-running C3's E3.2 at J20 / J40 for the chosen
  values only (about 100 runs).

**E3 status: done 2026-11-26.**
- Code: `loading_window/analyze_loading_rules.m` (rules; analysis only),
  `loading_onset_shard.m` + `analyze_loading_onset.m` (onset). Results are in
  `loading_window/results/loading_rules.*`, `onset/` and `loading_onset.*`. Log: `notes.md` `[C5]`.
- Rules are fitted on E1 at 1× over all 7 arrays (worst regret). They are scored on E1 at every
  calibration class and on E2, with the SNR off by −10 / 0 / +10 dB, and with the configured SNR
  at the top of a 10 dB range.
- Onset: C3's onset run (SNR 20, J20 / J40, 8 pairs) on clean hardware (3 seeds) and the
  combined point (3 builds). That is 192 runs, about 12 s each.

E3 findings, rules (worst / median regret against the per-cell best L):

| Rule (fitted) | SNR known, 1× | SNR −10 dB, 1× | SNR +10 dB, 1× | SNR known, clean |
|---|---|---|---|---|
| L = 30 (delivered) | 29.3 / 1.6 | 29.3 / 1.6 | 29.3 / 1.6 | 5.3 / 0.9 |
| best constant, L = 237 | 13.0 / 2.7 | same | same | 12.9 / 5.4 |
| **L = −12.5 dB · N · SNR** (one c) | **4.2 / 1.6** | 20.1 / 12.4 | 17.5 / 0.5 | 17.5 / 0.1 |
| c per array (−9.5 … −14.5 dB) | 3.5 / 1.3 | 18.9 / 10.0 | 15.4 / 0.4 | 16.3 / 0.1 |
| selective, τ = −13 dB · N · SNR | 6.2 / −0.0 | 39.8 / −0.0 | 17.7 / −0.0 | 21.5 / 0.0 |
| **selective, τ = 300 constant** | 16.0 / −0.0 | 16.0 / −0.0 | 16.0 / −0.0 | 16.3 / 0.0 |

(Medians are the worst per-array median of the class. Negative means the selective null beats
the best L in the median cell.)

- **With the SNR known, the one-c rule is enough:** −12.5 dB, worst 4.2 dB over 7 arrays. A
  per-array c buys only 0.7 dB.
- **No loading rule survives a 10 dB SNR error.**
  - Configured too low: the median loss is 8–15 dB, because the signal is cancelled.
  - Configured too high: the median is 0.1–1.1 dB.
  - So the configured SNR should be the top of the expected range. Fitted that way, c is
    −17.5 dB, with a median ≤ 1.2 dB but a worst of 11 dB.
- **The calibration class matters as much as the SNR.** A rule tuned at 1× over-loads perfect
  hardware (worst 17.5 dB, median 0.1 dB) and under-loads at 2× (worst 7.8 dB, median 4.1 dB).
- **The constant τ = 300 is the set-and-forget option.** Its median regret is ≈ 0 for every SNR
  error and every calibration class. Its worst cells (12–17 dB) are weak jammers it leaves
  un-nulled.
- E2's packets agree:
  - L = 30's worst regret is only 5–6 dB there, because E2 stops at SNR 20.
  - The −12.5 dB rule is within 3.9 dB at 1×.

E3 findings, onset (same latency; median / p90 over 24 cases):

| | irr4 J20 clean | irr4 J20 1× | patchs J20 clean | patchs J20 1× |
|---|---|---|---|---|
| L30: first-10-packet cost, dB | 4.9 / 9.2 | 8.3 / 12.4 | 9.6 / 10.9 | 7.6 / 13.2 |
| L_rule (45 / 34) | 6.9 / 11.4 | 8.9 / 12.6 | 10.2 / 11.5 | 8.4 / 13.5 |
| L_top (14 / 11) | 2.6 / 5.2 | 11.3 / 13.9 | 4.4 / 5.7 | 6.7 / 11.9 |
| selective τ_rule (40 / 30) | **0.4 / 0.5** | 5.6 / 12.7 | **0.2 / 0.3** | 5.8 / 13.3 |
| selective τ = 300 | 17.6 / 22.8 | 17.5 / 22.4 | 22.4 / 23.0 | 22.2 / 22.8 |
| d&n (delivered) | 0.1 / 0.1 | 1.4 / 5.8 | 0.1 / 0.1 | 1.8 / 4.5 |

- **Onset is the selective null's strongest point, at a moderate τ.** τ_rule nulls on the first
  jammed packet:
  - 0 packets to within 3 dB on clean hardware (L30 needs 6–44);
  - 4–6 packets on the combined point.
  - Steady state at 1×, J20: 0.6 dB, against 2.8–6.1 dB for L30 and 3.0–4.5 dB for L_rule.
- **τ = 300 pays at onset for its robustness.** A J20 jammer is held below the threshold while
  the memory fills, so its first 10 packets cost 17–22 dB. It recovers in 5–14 packets. At J40
  every setting is instant (≤ 1 packet).
- **The rule's L does not shorten the onset.** At SNR 20 it gives L = 34–45, close to 30, so
  C3's onset delays stand. A lighter L_top is faster on clean hardware but cancels the signal
  on the combined point (final gap 5–11 dB).
- **No false nulls.** The selective null nulled nothing on any silent pre-onset packet (0 % at
  τ ≥ 30). C3's low-biased noise floor does not reach these thresholds.
- **It releases sooner than d&n.**
  - After switch-off, τ_rule clears in 24–27 packets (J20) and 68–71 (J40); τ = 300 in 2–8 and
    46–51.
  - d&n holds 104–108 and 75–148 packets.
  - The max SINR variants on the combined point never come within 0.5 dB of the jammer-free
    oracle: that is their steady mismatch loss, not a hold.
- **Causal (next-packet) weights lose the first packet for every method alike** (the 10-packet
  cost is 10–30 dB, set by that one packet). This is not a loading effect.

**Onset re-run 2026-12-02 with the chosen rule** (c = ε per array; results in
`loading_window/results/onset/`, the −12.5 / −17.5 dB run kept in `onset_c_fit/`). L_rule is now
54 (irr4) / 20 (patchs). L_top now means the link 10 dB below a quoted top: L = 535 / 199.

| first-10-packet cost / final gap, dB | irr4 J20 clean | irr4 J20 1× | patchs J20 clean | patchs J20 1× |
|---|---|---|---|---|
| L_rule, c = ε | 7.8 / 1.8 | 9.7 / 4.2 | 7.4 / 1.6 | 6.0 / 3.0 |
| L_top, link 10 dB below the quoted top | 17.1 / 13.3 | 17.3 / 13.6 | 17.8 / 13.1 | 17.6 / 13.1 |

- The rule's onset stays within about 2 dB of L30's. At 1× it settles closer to the oracle on
  irr4 (2.8–4.2 vs 5.6–6.1 dB), about the same on patchs (2.2–3.0 vs 1.3–2.8 dB).
- Bottom of a quoted range: a J20 jammer sits just above the threshold and is nulled only
  shallowly, 13 dB short for the whole jammed segment. J40 is nulled but settles in 12–21
  packets, 1.6–2.1 dB short. This is option B′'s worst cell (30 dB top, 20 dB link) in time.

**Recommendation for D5 (to confirm with the user).**
- If the client keeps max SINR: `L = −12.5 dB · N · SNR_top,port` for an SNR known to a few dB.
  When it is less certain, quote the top of its range, and use −17.5 dB for a 10 dB range.
  *(Superseded 2026-11-27: with c = ε, quote the top with no offset; see D5.)*
- If a new beamformer is acceptable: the selective null at a constant τ ≈ 300 is the most robust
  steady-state choice. A rule τ ≈ −13 dB · N · SNR is the fastest at onset, but needs the SNR,
  and is catastrophic if the SNR is under-stated.
- Both choices are per deployment and calibration class, never adaptive.
- **Update 2026-11-26.** c can be derived instead of fitted: c = ε = ½ · 10 log10 ε², with
  ε² = (1 − s/N)(phase² + gain² + σ²) from the array geometry and the calibration spec
  (s = N·Σ|e|⁴/(Σ|e|²)², 1 for equal elements). Per array it scores as well as −12.5 dB at 1× and
  much better at ½× / 2× (worst 3.5 / 3.9 vs 6.7 / 7.8 dB). Recommended form for D5.

**E4 (optional, needs approval). A selective full-depth null.**
- Steps:
  1. `P = I − e_s e_s'/‖e_s‖²`.
  2. Eigen-decompose `P R P`.
  3. Null every eigenvector with eigenvalue > τ σ² (e.g. via `null_constraint_weights`).
  4. Keep the quiescent beam otherwise.
- τ is fixed per deployment, like L.
- New algorithm work, in the OFDM folder; antijam_clear stays unmodified.
- Run it in E1 first (minutes). Put it into E2 only if E1 shows it beats the best L where the
  window is narrow.
- Risk to state up front: a hard threshold is a switch. Near τ it toggles the null on and off
  from packet to packet. This is the same failure family as the closed graded-release work, so
  keep it to a single fixed τ and measure the toggling rate.

---

## 5. Deliverables

- A report `docs/anti-jammer-OFDM/loading_window.html` (built with `build_cw_report`). It shows
  the window heatmaps per array (SNR × JNR, coloured by best L, hatched where no L is within
  3 dB), the regret table per rule, and the onset cost.
- One recommended rule with its stated margin, and the cells where no loading works.
- `notes.md` entry tagged `[C5]` (or as decided), plus README rows.

---

## 6. Decisions

D1–D4 were confirmed with the user on 2026-11-25, all as recommended. D5 was confirmed on
2026-11-27: `L = ε · N · SNR_port`, with ε per array from the calibration spec (see below).

| # | Decision | Recommendation |
|---|---|---|
| D1 | Mismatch levels | clean, ½×, 1×, 2× the C2 combined point in E1; clean and 1× in E2 |
| D2 | Arrays | E1 on all 7 arrays, E2 on the 2 swept arrays |
| D3 | Loading grid | 1, 3, 10, 30, 100, 300, 1000 (plus 3000 in E1); half-decade only if the window turns out narrow |
| D4 | E4 (selective full-depth null) | E1 only, promoted to E2 if it wins |
| D5 | The client-facing rule form | `L = c · N · SNR_nom,port`, one c for all arrays if the regret allows it |
| D5 ✔ | **Confirmed 2026-11-27** | `L = ε · N · SNR_port`, c = ε = ½·10 log10[(1 − s/N)(phase² + gain² + σ²)], s = N·Σ\|e\|⁴/(Σ\|e\|²)²; ε = −12 dB when no spec is given; top of an SNR range: quote the top, same ε, no offset (confirmed 2026-11-27; the earlier ε − 5 dB came from grid-edge cells, see notes.md). The selective null (τ ≈ 300) stays an optional second beamformer. |
