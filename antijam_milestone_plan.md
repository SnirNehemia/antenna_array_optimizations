# Milestone plan — Adaptive anti-jam beamforming (Option B: classical core + non-stationary bandit)

**Status:** ACTIVE — implementation started 2026-07-18 (P0)
**Owner:** Snir
**Cadence assumption:** 5–10 hrs/week, Claude Code assisted
**Target duration:** 8–9 weeks calendar
**Implementation language:** **MATLAB only**, directly on top of the existing `MATLAB/` port
(R2020a + Optimization Toolbox — see Section 8). The Python side stays frozen at Milestone 1.
**Living document:** update the `Status` field of each phase (`todo / in-progress / done / blocked`) as work proceeds. Append session summaries to `docs/notes.md` per project convention; reference the phase ID (P0–P6) in each entry.

---

## 1. Objective

Extend the existing pattern-synthesis tool (Milestone 1: user-specified peaks/nulls → optimized complex weights) into a **closed-loop adaptive system** that maintains a radiation peak toward a predefined desired direction while automatically nulling a **single, unknown, slowly moving jammer**, using only runtime measurements. Implemented **directly in MATLAB** in a new `MATLAB/antijam_utils/` function library, reusing the validated Milestone-1 port in `MATLAB/matlab_utils/` (parser, cost function, fmincon optimizer, YAML reader, plotting helpers) without modifying it.

### Locked scope decisions
| Item | Decision |
|---|---|
| Language | MATLAB only (no Python counterpart; no migration phase) |
| Jammers | 1 simultaneous, unknown angle, slow drift (seconds timescale), power steps / on-off allowed |
| Geometry | ~~2D azimuth cut~~ **AMENDED [P7], 2026-07-20: native 2-D (theta, phi) tracking** — see P7 below |
| Element data | CST embedded element patterns via `load_element_patterns` + `stack_component` → `(N_el, N_theta, N_phi)` complex stack; the anti-jam engine works on a principal-plane cut → `E` matrix `(N_el × N_angles)` complex. Common phase center; no geometric phase re-added. |
| Simulation fidelity | Pattern-level: SINR computed from pattern gains + jammer/noise powers. ~~No waveform/IQ modeling.~~ **AMENDED [P10], 2026-08-03: an opt-in temporal layer (`sim.fs_hz`) gives the jammer a CW carrier so its frequency can be estimated. Spatial covariance is unchanged by construction; with the key absent the engine is byte-identical to pre-P10.** See P10 below. |
| Observation modes | **Mode C (covariance):** per-element snapshots available → classical LCMV/MVDR. **Mode S (scalar):** only output SINR feedback → bandit + SPSA. |
| RL approach | Non-stationary multi-armed bandit over a codebook of pre-synthesized weight vectors. No neural networks. |
| Deliverables | `MATLAB/antijam_utils/` library + closed-loop simulation + KPI evaluation + automated report script |

### Algorithm inputs (per customer spec)
1. Desired peak direction θ_s (deg) and operating SINR threshold `sinr_min_db` ("system still operates").
2. Measured element patterns: CST export, same format/parser as Milestone 1 (`parse_cst_file` / `load_element_patterns` reused as-is).

---

## 2. Core physics (reference formulas)

With `e(θ)` = column of `E` at angle θ (complex embedded element responses; steering vector — mutual coupling included by construction):

- **Output SINR:**
  `SINR(w) = σ_s² |wᴴ e(θ_s)|² / ( σ_j² |wᴴ e(θ_j)|² + σ_n² ‖w‖² )`
  (per-element noise assumed i.i.d. → noise power scales with ‖w‖².)
- **Interference-plus-noise covariance (analytic):**
  `R = σ_j² e(θ_j) e(θ_j)ᴴ + σ_n² I`
- **MVDR/LCMV oracle solution:**
  `w_opt = R⁻¹ e(θ_s) / ( e(θ_s)ᴴ R⁻¹ e(θ_s) )`
  → defines the **oracle upper bound** for all algorithms.
- **Snapshot model (Mode C measurement):**
  `x(t) = e(θ_s) s(t) + e(θ_j) j(t) + n(t)`, with `s, j, n` circular complex Gaussian
  (sampled as `(randn + 1i*randn)/sqrt(2)` scaled by the component's σ).
  Sample covariance with exponential forgetting: `R̂(t) = λ R̂(t−1) + (1−λ) x(t) x(t)ᴴ`.

All optimization in linear field magnitude; display in dB. Phase radians internally, degrees for display (project convention).

---

## 3. Module breakdown

New code in **bold**; Milestone-1 `matlab_utils/` functions reused **unmodified** (any needed change to them must be noted here first, per `CLAUDE.md`).

> **Noted change to `matlab_utils/` (2026-12-12, tuner S-parameter work,
> `docs/Optimizer/tuner_sparams_plan.md` WP3):** `load_element_patterns.m` now also reads
> folders of CST `.ffs` files (new `parse_ffs_file.m`; Theta/Phi components). A folder with
> both formats is refused, and a `.ffs` folder with a repeated element index (a frequency
> sweep) is refused. **The `.txt` path is behaviourally unchanged.** Every element gains the
> additive fields `element_index`, `file_format`, `frequency_hz` and the three `power_*_w`
> (NaN for `.txt`). Anti-jam code calls it only on `.txt` folders, or uses its own
> `antijam_clear/load_ffs_array.m`, so nothing in this milestone changes. New tuner-only
> files are added alongside (`max_normalize_weights`, `read_touchstone`, `scan_*`).

> **Noted change to `matlab_utils/` (2026-12-12, bug fix [BUG-CST], user: "Fix it"):**
> `parse_cst_file.m` read the component columns of gain-unit `.txt` exports (total column
> `Abs(Grlz)` / `Abs(Gain)` / `Abs(Dir.)`) as field amplitudes, although CST writes them as
> partial gains (power): Abs(Grlz) = Abs(Theta) + Abs(Phi). Every pattern from such a file was
> squared. The fix takes √ of those component magnitudes (and of the total column), checks the
> total against the components in both export kinds (error if neither reading fits), and adds the
> field `field_units` ('V/m' or 'sqrt_gain'; 'V/m' for `.ffs` via `load_element_patterns`).
> **V/m `.txt` and `.ffs` loading is bit-identical.** `antijam_clear/load_array.m` now skips its
> V/m → √(realized gain) scale for 'sqrt_gain' folders. Affected anti-jam data: Dipole,
> ManyDipoles, Monopoles; results computed on them before this date used squared patterns.
>
> **Follow-on change to `antijam_utils/` (2026-12-12, [BUG-CST]):** `select_polarization_stacks`'
>  residue threshold moved from −60 to −30 dB (and the matching 60 → 30 dB test in
> `run_onoff_campaign_script` / `run_onoff_videos_script`). It was set on squared data
> (ManyDipoles' E_phi residue −107 dB); rooted, the residue is −55 dB, while real dual-pol arrays
> sit at −0.7 … −12.0 dB, so −30 dB is mid-gap. Without it ManyDipoles fell into the degenerate
> 'total' pairing that blinded presence detection in P12. Re-runs: notes.md 2026-12-12.

Layout follows the repo convention: flat folder, file = function, module boundary expressed by filename prefix (`sim_` / `adapt_` / `agent_` / `kpi_` / `plot_`).

```
MATLAB/
├── matlab_utils/               # REUSED, unmodified:
│                               #   parse_cst_file, load_element_patterns, stack_component,
│                               #   principal_plane_cut, run_optimizer, build_cost_function,
│                               #   read_config_yaml, nearest_index, power_normalize_weights, ...
├── **antijam_utils/**          # NEW — flat, file = function
│   ├── sim_scenario.m          # jammer trajectory generator: θ_j(t) drift, power steps, on/off
│   ├── sim_engine_init.m       # precompute E cut, steering columns, powers → sim state struct
│   ├── sim_engine_step.m       # closed-loop stepper (the ONLY channel algorithms see)
│   ├── sim_analytic_covariance.m  # R(θ_j) for the oracle
│   ├── adapt_lcmv.m            # MVDR/LCMV weights from R̂ + steering vector; diagonal loading
│   ├── adapt_tracking_init.m   # ┐ Mode C tracker: recursive covariance estimation
│   ├── adapt_tracking_update.m # ┘ (exponential forgetting) + LCMV weight recompute
│   ├── adapt_spsa_init.m       # ┐ Mode S baseline: gradient-free SPSA
│   ├── adapt_spsa_update.m     # ┘ (2 SINR probes per update, warm-startable)
│   ├── agent_codebook_build.m  # arm generation via run_optimizer (peak θ_s + null sector θ_k)
│   ├── agent_bandit_init.m     # ┐ discounted Thompson sampling (primary),
│   ├── agent_bandit_update.m   # ┘ sliding-window UCB (config alternative)
│   ├── kpi_evaluate.m          # the 5 milestone KPIs (Section 5) from timeline logs
│   ├── plot_antijam_report.m   # SINR timeline, arm-selection heatmap, pattern snapshots
│   ├── select_polarization_stacks.m  # ┐ shared plumbing (run_antijam + demo):
│   ├── extract_cut.m                 # │ polarization stacks, 1-D cut,
│   ├── closed_loop_run.m             # │ one algorithm × scenario closed loop,
│   ├── write_kpi_table.m             # ┘ KPI aggregation to CSV/txt
│   ├── save_run_gif.m          # animated 2-D pattern + jammer dot + live SINR/gain traces
│   ├── run_jammer_demo.m       # jammer_config.yaml-driven demo: scenarios × algorithms → GIFs
│   └── run_antijam.m           # closed-loop campaign driver: scenario × algorithm × KPI report
├── scripts/
│   ├── run_antijam_script.m    # thin entry-point wrappers (addpath matlab_utils
│   └── run_jammer_demo_script.m #  + antijam_utils)
└── tests/
    └── test_antijam_*.m        # analytic / toy-case unit tests (Section 8, Validation)
```

`config.yaml` is EXTENDED with `antijam / sim / adapt / agent` sections (schema in Section 6), parsed by the existing `read_config_yaml`.

**Interface contracts (freeze in P0):**
- `[obs, sim_state] = sim_engine_step(sim_state, w)` — `obs` is a struct with fields `sinr_db` (always) and `snapshots` (`N_el × K` complex; Mode C only, `[]` in Mode S). This is the *only* channel algorithms see; the Mode C / Mode S distinction is enforced by which `obs` fields the algorithm is allowed to consume. θ_j never leaves the sim state.
- All algorithms expose a common signature `[w, alg_state] = <alg>_update(alg_state, obs)` so the runner and KPI code are algorithm-agnostic. State is a plain struct created by a matching `<alg>_init(config, ...)` function.
- `W = agent_codebook_build(theta_s_deg, null_grid_deg, config)  % (N_el × n_arms)` — pure reuse of `run_optimizer` with peak + null-sector directives; result cached to a `.mat` file and reproducible from `config.yaml`.

---

## 4. Phased plan with success criteria

### P0 — Interfaces & spec freeze (week 1) — Status: **done** (2026-07-18: signatures approved in-session; config schema parse-verified)
Define the contracts above, extend the `config.yaml` schema, add pointer to this plan in `CLAUDE.md`, stub all new functions with header comments only (repo docstring style). Verify `read_config_yaml` parses the extended schema (nested block mappings — see Section 6 note).
**Success criteria:** interface signatures reviewed and approved in-session before any implementation; open decisions in Section 7 resolved or explicitly deferred with defaults.

### P1 — Simulation harness (weeks 1–3) — Status: **done** (2026-07-18: all four gates pass — null depth −75.9 dB, cov error 1.3% @ N=400, drift 0.07% error, toy SINR 1e-10; `tests/test_antijam_sim.m`. `adapt_lcmv` implemented early, needed by the oracle gate.)
Implement `sim_scenario`, `sim_engine_init`, `sim_engine_step`, `sim_analytic_covariance` + unit tests.
**Success criteria (quantitative):**
- Oracle LCMV null depth at θ_j ≥ 40 dB below peak for σ_j/σ_n = 20 dB (analytic-R case), matching theory.
- Sample covariance from snapshots converges to analytic R: relative Frobenius error < 5% at N = 50·N_el snapshots.
- Scenario generator reproduces configured drift rate within ±2% over a 60 s trajectory; deterministic under fixed seed (`rng(seed, 'twister')`).
- SINR from the engine matches a hand-computed value on a 2-element toy case to 1e-10 relative.

### P2 — Mode C: covariance adaptation (weeks 3–4.5) — Status: **done** (2026-07-18: λ/loading swept — chose λ=0.98, loading **+10 dB** (MPDR snapshots self-null under light loading; −10 dB default gave 2–3.7 dB gap). Gates: gap 0.39–0.80 dB across S1–S5 (< 1), recovery 1 update (≤ 25), availability 97.4% on S2 (≥ 95%). `tests/test_antijam_tracking.m`.)
`adapt_lcmv` + `adapt_tracking_update`; diagonal loading tuned; forgetting factor λ swept.
**Success criteria:**
- Steady-state oracle gap < 1 dB on the standard scenario suite (Section 5).
- Recovery time after a 10° jammer jump ≤ 25 covariance updates.
- SINR availability ≥ 95% (threshold per config) against the drifting-jammer scenario.

### P3 — Mode S baseline: SPSA (week 5) — Status: **done** (2026-07-18: gate passed — median 10 probes to oracle−3 dB, 50/50 seeds (≤ 150 median). Tuning finding: stability constant `A=15` + step-norm clamp `step_max=0.3` are load-bearing (dB-scale gradients explode near nulls); both added as required `adapt.spsa` keys. Drift characterization saved to `results/antijam/p3_spsa_drift_characterization.png` — availability 34–64% under drift vs 97% for Mode C, motivating P5. `tests/test_antijam_spsa.m`.)
`adapt_spsa_update`, warm-startable from any weight vector.
**Success criteria:**
- Static jammer: reaches within 3 dB of oracle SINR in ≤ 150 SINR probes (median over 50 Monte Carlo seeds).
- Documented characterization (plot + note in `docs/notes.md`) of tracking behavior vs drift rate — expected to degrade; this motivates the bandit.

### P4 — Codebook generation (weeks 5–6) — Status: **done** (2026-07-19: gates pass on a 16-el ULA toy at real-array proportions; `tests/test_antijam_codebook.m`; coverage plot `results/antijam/p4_codebook_coverage.png`. **Design findings:** (1) peak directive needs `aggregation: 'min'` with width ≈ HPBW, else the solid-angle-weighted mean parks the beam off θ_s; (2) the composite cost plateaus at ~−25 dB null depth (true Pareto point) — arms are polished by **null-space projection** onto the window steering columns → numerically exact nulls at sampled angles; per-arm gate refined to depth at the null CENTER ≤ −30 dB + the −25 dB coverage gate (window-MEAN depth is DOF-limited for filled nulls and is reported, not gated); (3) `guard_deg` must exceed ≈ (peak_width+null_width)/2 AND keep windows ~4+ beamwidths from boresight or the projection eats the main lobe — builder warns on the former.)
`agent_codebook_build` calling `run_optimizer` once per candidate null sector (grid resolution per config, default = CST angular step or coarser).
**Success criteria:**
- Every arm: null-sector depth ≤ −30 dB relative to peak AND peak gain within 1 dB of the unconstrained optimum at θ_s.
- Coverage plot generated: worst-case achievable null depth vs jammer angle over the full azimuth span (no coverage hole worse than −25 dB between adjacent arms).
- Codebook build is offline, cached to a `.mat` file, and reproducible from `config.yaml`.

### P5 — Bandit agent (weeks 6–8) — Status: **done** (2026-07-19: gates pass — static identification 93/100 in ≤ 30 probes, S2 availability 95.1% median (≥ 90%), recovery median 0 probes vs SPSA's 25 (≥ 2×); `tests/test_antijam_bandit.m`. **Gate-1 refinement:** arms whose natural sidelobe nulls coincide with θ_j earn rewards identical to the designated arm, so success = window coverage OR within 1 dB of the best arm's SINR. **Tuning:** posterior scale σ̃ = 1 dB is load-bearing (5 dB → 40% identification); re-exploration under drift comes from the discount, not σ̃. swucb alternative implemented + smoke-tested. Stretch goal (SPSA fine-tune within arm) not needed — deferred per descope order. Regret curve deferred to the P6 report.)
`agent_bandit_update`: **discounted Thompson sampling** with Gaussian reward model on measured SINR (primary); sliding-window UCB as a config-selectable alternative. Optional: SPSA fine-tune within the winning arm's sector (stretch goal, cut first if schedule slips).
**Success criteria:**
- Static jammer: correct arm (or a neighbor covering the true angle) selected within ≤ 30 probes with ≥ 90% success over 100 Monte Carlo runs.
- Drifting jammer: SINR availability ≥ 90% on the standard suite; arm-selection heatmap visibly tracks θ_j(t).
- Beats SPSA baseline on recovery time after jammer jumps by ≥ 2× (median).
- Regret curve plotted vs oracle for the report.

### P6 — Evaluation campaign & demo (weeks 8–9) — Status: **done** (2026-07-19, gates partially met — see below)
Monte Carlo runner over the scenario suite × {LCMV, SPSA, bandit, oracle}; full KPI table; `run_antijam` + `run_antijam_script` producing the headline plots.
**Success criteria:**
- Automated report (single command) writing to a timestamped `results/antijam/<ts>/` folder: KPI table + plots — SINR timeline with threshold band, recovery-time histograms, arm heatmap, oracle-gap bars, pattern snapshots at selected instants. — ✔ **met** (24 artifacts incl. regret curves and the S6 null-lifecycle figure; `kpi_table.csv/txt`).
- Headline metric met: SINR availability ≥ 90% (Mode S) / ≥ 95% (Mode C) at the configured `sinr_min_db` across the suite. — **Mode C ✔ met** (LCMV 97.4–99.9% across S1–S6; oracle gap 0.6–1.5 dB). **Mode S partially met**: bandit ≥ 90% on S1/S4/S5/S6 (92.2/92.1/90.1/97.2%) but **85–86% on the sustained-drift cases S2/S3** — diagnosed as irreducible exploration overhead of the vanilla discounted-TS at the 5 dB operating headroom (85% of below-threshold steps are exploration probes of non-covering arms while a ≥ 11 dB arm always exists). Forward paths (not in scope): neighbor-restricted exploration, higher link headroom, or LCMV/bandit hybrid. SPSA baseline is slow on the real 20-element array (~1000 probes to converge even warm-started from the quiescent beam) — retained as the documented motivation for the bandit, per P3.

**P6 real-data findings (ManyDipoles, Theta pol, φ-cut @ θ=90°):** quiescent gain 12.3 dB, HPBW ≈ 15° → `sigma_s_db: 3` (15.3 dB jammer-free SINR), `guard_deg: 45`. Codebook tuning: 20°-wide windows on a 10° grid (28 arms) so the arm count stays inside the discount horizon (1/(1−0.99) = 100) and drift handoffs halve; the **null-space projection is restricted to the cut's own steering columns** — projecting the full 2-D θ×φ window ate rank 15 of 20 DOF and destroyed the beam. Bandit `discount: 0.99`, `sigma_tilde_db: 1` (new required key).

**Schedule buffer:** ~1 week implicit slack. **Descope order if needed:** P5 stretch goal (SPSA fine-tune) → sliding-window UCB alternative → reduce Monte Carlo scenario count in P6.

### P7 — Native 2D (theta, phi) engine (amendment) — Status: **done** (2026-07-20, demo-scoped; see below)
Triggered by a real request the 1-D cut couldn't express: target and jammer at
independently different theta AND phi. Full plan:
`C:\Users\snirn\.claude\plans\giggly-wishing-whisper.md`; session-log detail in
`docs/notes.md` `[P7]` entry (2026-07-20).

Replaced the 1-D cut end-to-end: `sim_scenario`/`sim_engine_init/step`/
`sim_analytic_covariance`/`closed_loop_run` operate on the full `(theta, phi)`
grid natively; `agent_codebook_build` synthesizes nulls on a genuine 2-D
candidate grid with a rank-capped projection (new `agent.null_rank_cap` key,
replacing the old cut-restriction trick); `kpi_evaluate`'s null-pointing KPI
and the report/GIF jammer-dot plotting are natively 2-D. `extract_cut.m`
deleted. Config schema: `theta_s_deg` + `phi_s_deg` replace `cut_type` /
`cut_theta_deg` / `cut_phi_deg`; scenarios take `theta_j_deg` + `phi_j_deg` (or
per-axis drift rates) instead of a single `angle_deg`.

**What's validated:** all `test_antijam_*.m` unit/gate tests pass under the
new 2-D contracts (some toy-array gate thresholds relaxed for 2-D codebook
density — see `docs/notes.md`). `run_jammer_demo` end-to-end on real CST data
(`data/patchs_with_monopoles`, target θ=30°/φ=90°, jammer θ=45°/φ=180°) runs
to completion and renders the jammer at its true 2-D position.

**What's NOT validated (follow-up, not blocking):** the full P1–P6 Monte
Carlo campaign (`run_antijam` on `config.yaml`'s real-array scenario suite)
has not been rerun under 2-D geometry — the quantitative KPI numbers quoted
in P1–P6 above are from the 1-D-cut engine and are stale for a 2-D reading.
`config.yaml`'s antijam section was updated to the new schema (parses, and
`null_grid_deg`/`null_rank_cap` set to plausible values) but not re-tuned.
Re-running and re-tuning that campaign is the natural next step before
trusting the P1–P6 gate numbers again.

### P8 — Mode C: MUSIC DoA + predictive (anticipatory) nulling (amendment) — Status: **in-progress** (2026-07-27: on/off-first path IMPLEMENTED + demo; gates pass — see below. Drift/CV-Kalman follow-up not started)
Triggered by the customer's review request: exploit the jammer's **temporal
predictability** (on/off duty cycle; later, linear trajectory) so the null is
pre-positioned *before* the jammer returns/arrives, instead of reacting with the
`~1/(1−λ)` covariance lag. Targets the residual gaps on the non-stationary
scenarios (S5 toggling, S6 lifecycle; S2/S3 drift are a follow-up — see scope
note). Runs as a **new Mode C algorithm alongside** the P2 `lcmv` tracker, which
stays untouched as the reactive baseline for the comparison.

**In-session design decisions (2026-07-27):**
1. *Exploit which pattern first:* **on/off periodicity** (S5/S6). CV-Kalman drift
   prediction (S2/S3) is a follow-up on the same substrate.
2. *Predicted state → beamformer:* **hard LCMV null constraint at θ̂_pred**
   (`adapt_lcmv_null`), not a synthesized predicted-R MVDR. The constraint is
   deterministic in `w`, so it pre-nulls a currently-silent angle without needing
   energy there — exactly the pre-form-before-turn-on behavior.
3. *MUSIC model order:* **fixed at 2** (desired + 1 jammer, per locked scope).
   Jammer presence from the signal/noise **eigengap**, not order estimation.
4. *Coexistence:* **add** as algorithm `'predict'`; keep P2 `'lcmv'`.

**New modules** (flat `antijam_utils/`, R2020a base-MATLAB only — `eig`, `fft`; no
Signal Processing / Statistics Toolbox):
- `adapt_music_doa.m` — pure estimator: `R̂ → eig` → jammer `(θ̂,φ̂)`, presence
  (eigengap), power estimate, and (optionally) the pseudospectrum for the waterfall.
- `adapt_predict_init.m` / `adapt_predict_update.m` — reuses the P2 forgetting
  buffer for `R̂`; ring-buffers the presence indicator; `fft` periodogram detects
  the duty period + phase; schedules a pre-null `lead_steps` ahead of the predicted
  turn-on. Common `_init`/`_update` signature, consumes `obs.snapshots` ONLY.
- `adapt_lcmv_null.m` — multi-constraint LCMV, `C=[e_s, e_null]`, `g=[1;0]`
  (generalizes `adapt_lcmv`, which stays as-is). `e_null=[]` → plain MVDR.
- `plot_doa_waterfall.m` — the showcase 3-panel figure (below).

**Small edits to existing new-milestone files** (not `matlab_utils/`): add a
`'predict'` case to `closed_loop_run` (Mode C) and record DoA/presence/pspec
diagnostics into its `log`; add `'predict'` to `antijam.algorithms` at
implementation time (kept out of the list while only stubs exist so the campaign
doesn't error).

**Config schema addition** (`adapt.predict` block, parse-verified in this phase):
`presence_gap_db`, `buffer_len`, `min_periods`, `lead_steps`, `doa_stride`.
Model order is hardcoded to 2 (not a key). Values are initial guesses; expect
load-bearing keys to shift under P8 tuning (as with `adapt.spsa` in P3).

**Demo / showcase** (`plot_doa_waterfall`, reusing the P6 run/KPI harness):
(1) **DoA waterfall** — MUSIC pseudospectrum vs time, true `θ_j(t)` overlaid,
OFF gaps visible; (2) **presence periodogram** with the detected duty period
marked; (3) **SINR timeline** overlaying `lcmv` vs `predict` vs `oracle`, showing
`predict` pre-filling the recovery notch at each toggle.

**Success criteria (to gate at implementation):**
- On the toggling scenario (S5) and lifecycle (S6): recovery time after a
  turn-on ≤ the P2 `lcmv` baseline, with a clear reduction once the period is
  learned (target: near-zero re-acquisition lag after `min_periods` cycles).
- SINR availability on S5/S6 ≥ the P2 `lcmv` baseline (no regression); MUSIC
  DoA-RMSE reported (new KPI, MUSIC-derived) while the jammer is ON.
- Periodogram recovers the configured `toggle_period_s` within one grid bin on S5.
- `adapt_lcmv_null` reproduces `adapt_lcmv` exactly when `e_null=[]` (unit test).

**Scope note (honest, for the review):** on/off-first fully addresses S6 (static
angle held through the OFF gap — note S6 is a single burst, so the *periodogram*
finds no line; the "persist last predicted null" fallback carries it, not the
frequency detector). **S5 improves but will not fully close**: the angle drifts
*during* the OFF gap, so a held-static null is stale by `drift-rate × off-duration`.
Fully closing S5 needs the CV-Kalman drift predictor on this same substrate —
the deliberate P8 follow-up.

**New KPIs** (added to `kpi_evaluate`, existing `matlab_utils` metrics untouched):
DoA-RMSE (`θ̂_j` vs truth while ON) and prediction lead-time benefit on recovery.

**Implemented (2026-07-27):** all five files real + `closed_loop_run` `'predict'`
case + `test_antijam_predict.m` (4 gates pass: `adapt_lcmv_null`≡`adapt_lcmv`
when `e_null=[]` to 1e-12 and −60 dB constrained null; MUSIC angle+presence on a
toy analytic-R; on/off no-regression + period recovery + DoA-RMSE; Mode-C
contract). **Key implementation findings:** (1) MUSIC must use the
**normalized** metric `‖a‖²/‖Eₙᴴa‖²` — measured element-pattern column norms
vary strongly across the grid, so the unnormalized `1/‖Eₙᴴa‖²` spuriously peaks
at low-norm endfire directions (a ULA's constant `√N` norm hides this — the toy
tests passed while the real array failed). (2) During ON, let the measured `R̂`
form the null (identical to `lcmv`); use the explicit hard null ONLY for
pre-nulling — this makes `predict` never worse than `lcmv` and avoids
mis-steering on a transient estimate. (3) `buffer_len` must exceed
`min_periods × period_in_steps` or the periodogram never trusts a line; sub-bin
parabolic interpolation of the FFT peak is needed to time the pre-null (raw bin
was off by ~5 steps at period 200). (4) `adapt_lcmv_null` uses `pinv` on the
constraint gram to degrade gracefully if a predicted null coincides with the
steer direction. New required key `adapt.predict` (buffer widened to 1024,
`lead_steps` 6). **Demo** `scripts/run_mode_c_demo_script.m` on ManyDipoles/Theta,
on/off jammer (5 s off-gap, 10 s period, 100 s): oracle/lcmv/predict — dead time
**0.30 s (predict) vs 0.70 s (lcmv)**, availability 99.7 vs 99.3%, oracle gap
0.60 vs 0.78 dB, recovery 0.30 vs 1.22 steps; MUSIC DoA-RMSE ≈0° while ON;
periodogram recovers the 10 s period. Artifacts: `mode_c_comparison_*.png`,
`doa_diag_*.png`, `vid_*_{oracle,lcmv,predict}.mp4`, `mode_c_stats.txt`.

**Campaign integration (2026-07-27):** `'predict'` added to
`antijam.algorithms` in `config.yaml` — `run_antijam` is algorithm-agnostic
(loops `algorithms` → `closed_loop_run`), so no driver change was needed;
`kpi_evaluate` / `write_kpi_table` / `plot_antijam_report` all handle a
`predict` run (the extra DoA-diagnostic log fields are ignored by the generic
report paths). Smoke campaign (oracle/lcmv/predict × S1/S5/S6, 1 seed):
S1 (always-on static) predict ≡ lcmv exactly (no-regression invariant holds);
S5 (drift+on/off) predict avail 99.5 vs 99.2%, recovery 0 vs 1, oracle gap
0.86 vs 1.02, gain penalty −0.20 vs −0.32 dB; S6 (lifecycle) oracle gap 0.55
vs 0.75, gain penalty −0.10 vs −0.30 dB (predict restores the quiescent beam
better after turn-off). `plot_antijam_report` also given a light theme (white
figure/axes/legend via scoped `groot` defaults + `exportgraphics` white
background) so its figures match the demo — the report `print` path was
capturing the session's dark theme.

**Total-pol MVDR fix (2026-07-27):** `adapt_lcmv`/`adapt_lcmv_null` previously
passed the 2-column total-pol steering `e_s = [copol, cross]` straight into a
distortionless-on-EVERY-component LCMV (`wᴴe_copol = wᴴe_cross = 1`). That is
over-constrained for a rank-2 desired signal (independent per-component
amplitudes) and self-limiting when the components differ in magnitude — on
spacing0.6 at (θ30,φ120) the "oracle" hit only 14.3 dB SINR while 32.8 dB was
achievable (cross-pol there is ~18 dB stronger than co-pol, so forcing both to
unit gain wrecked the beam). Fixed with new `adapt_maxsinr.m` (rank-r max-SINR =
principal generalized eigenvector of `(R_s, R+load·I)`, optional exact hard null
via projection onto `{w : e_nullᴴw = 0}`); `adapt_lcmv`/`adapt_lcmv_null`
delegate to it for `n_c ≥ 2` and keep the exact rank-1 MVDR/LCMV for single
components (byte-identical, `max|Δw| = 0`; all suites still pass). Verified: the
`total` oracle now equals the true SINR upper bound (32.8 dB jammer-off,
30.2 dB with a J/N 20 dB jammer at (30,150), −77.6 dB null; target directivity
0.3→15.8 dBi). New regression gate `test_antijam_predict` gate 5. This fixes the
oracle/`lcmv`/`predict` for `total` pol; single-component pol was never affected.

**Not validated yet:** the **drift / CV-Kalman** predictor (S2/S3) — the P8
follow-up. `plot_doa_waterfall` implemented as a DoA-track + periodogram figure
(not a literal pseudospectrum waterfall — 2-D geometry). Also inherits the P7.4
caveat: the full 2-D P1–P6 Monte-Carlo campaign has not been re-run/re-tuned, so
those KPI numbers remain stale (the smoke run above is 1 seed, 3 scenarios).

**Covariance-tracker batching fix + re-tune (2026-08-01):** `adapt_tracking_update`/
`adapt_predict_update` were folding the `K` snapshots/step in via K sequential
per-column `(1-lambda)` recursions instead of one batch-averaged per-step
update — an accidental `lambda^K` per-step decay that the original P2 sweep's
`forgetting_lambda = 0.98` was unknowingly tuned against. Fixed to match the
plan's own formula (Section 2); re-swept `forgetting_lambda` to **0.90** on
both `test_antijam_tracking` and `test_antijam_predict` (full margin 0.85–0.92).
`mode_c_demo` steady-state oracle gap improved 8.64→5.65 dB (`lcmv`), 5.78→4.74
dB (`predict`); residual gap on that specific demo scenario is attributed to a
genuinely sharp optimum (embedded cross-pol gain at the demo's jammer angle
rivals the desired-signal eigenvalue), not the tracker itself — see
`docs/notes.md` `[P8]` 2026-08-01 entry for full detail. This changes the
effective memory time constant of every P2/P8-gated result quoted above in this
section (all measured under the old `lambda=0.98`/buggy-decay combination);
none of those suite gates were re-run against the fix beyond the two files
named, so treat quantitative KPI numbers elsewhere in this P8 section (and P2's
1-D-cut-era numbers) as superseded pending a full re-run.

### P9 — Data-driven diagonal loading (amendment) — Status: **in-progress** (2026-08-02: design decided in-session, `adapt_tracking_*`/`adapt_predict_*` implemented. 2026-08-31: estimator defect found and fixed, Bartlett -> Capon; 33/33 gates pass; validation re-sweep done — `results/amplitude_sweep/2026-08-31_205119/`. Adaptive is now a strict refinement of fixed in all 5 scenarios (broken cells 186 -> 63) but the mode is reduced to a narrow high-SNR win; a `loading_factor_db` re-tune is the open item before this can go to **done**.)

**[2026-08-31 — the estimator was wrong, not the tuning.]** The P11 campaign
measured the adaptive mode collapsing to **0% availability** for
`sigma_s_db` <= 4 dB at high J/S. The first hypothesis (loading falling too
LOW, fix = floor it at `diagonal_loading_db`) was implemented and **verified to
be a no-op** — availability stayed at 0.0%. Instrumenting `state.loading` and
`state.sig_power_hat` directly showed the opposite: at `sigma_s_db = 0`, where
the true desired power is 1, the estimate read **374 at J/N = 10 and 3359 at
J/N = 20**. It rose 9x with JAMMER power while the desired signal never moved.
The loading was therefore too HIGH (~17.7 dB) against a jammer eigenvalue of
only ~27.8 dB — the exact over-loading the P2 note warns starves the null.

Root cause: `sig_power_hat = trace(e_s' R_hat e_s)/trace(e_s' e_s)` is a
**Bartlett** (conventional-beamformer) estimator. It applies the quiescent beam
and reads whatever that beam collects, jammer sidelobes included; it was never
a desired-signal estimate once a jammer was present.

**Fix (approved in-session):** replace it with the **Capon (MVDR)** estimate
`p = trace(inv(e_s' inv(R_hat) e_s)) / n_comp`, which nulls every source off
`e_s` before reading the power. New local `capon_power_estimate` duplicated into
`adapt_tracking_update.m` and `adapt_predict_update.m` (per decision #1 below),
with an ill-conditioning fallback to the previous estimate. Measured at
`sigma_s_db = 0`, J/N = 10/20/30: Bartlett +42.5/+52.0/+61.9 dB, **Capon
1.09/1.13/1.14** — invariant to the jammer. Availability at the failing cells
goes **0.0% -> 92.6-98.6%**.

The loading is additionally **floored** at the fixed `diagonal_loading_db`.
Post-Capon this is load-bearing (it was not, pre-Capon): at low `sigma_s` the
data-driven value lands below the tuned 10 dB so the floor binds and adaptive
matches fixed exactly; at `sigma_s` = 30 the Capon value rises to ~13.5 dB and
the adaptive path takes over (oracle gap 12.40 vs 13.54 dB STATIC). Net effect:
`loading = max(fixed, factor*sqrt(capon*noise))` makes the adaptive mode a
**strict refinement** of the hand-tuned fixed one rather than a replacement
that can silently do worse.

**Validation re-sweep (2026-08-31, 19,200 runs, `results/amplitude_sweep/2026-08-31_205119/`).**
Adaptive now beats fixed on mean oracle gap in all five scenarios with
identical availability; campaign-wide sub-90%-availability cells fall
**186 -> 63**, and the 63 that remain are fixed loading's own. But it does NOT
beat the buggy Bartlett version everywhere: in the three INTERMITTENT scenarios
Bartlett was better at `sigma_s` >= 24 by 4.3 dB (ONOFF), 2.8 dB (FASTONOFF)
and 5.1 dB (WINDOW), while the two continuous scenarios are a wash. Record this
as a trade, not a win. Post-fix the adaptive mode is also NARROW — every
difference panel is identically zero over the lower two-thirds of the plane
(the floor binds), leaving a win only above `sigma_s` ~ 24 dB, with the
difference scales collapsing from +-7 dB / +-98% to +-1.5 dB / +-0.3%.

**Open item blocking `done`:** the high-`sigma_s` regression tracks loading
MAGNITUDE (Capon gives ~13.5 dB at `sigma_s` = 30 where Bartlett gave ~23 dB),
so **`adapt.loading_factor_db: 10`** (currently 0) is the obvious re-tune — it
should restore the intermittent-scenario performance without the jammer
contamination, and at low `sigma_s` it lands on the floor anyway so the
collapse fix survives. One key, one sweep. Not run.

**In-session design decisions (2026-08-02, via user Q&A):**
1. *Eigen-split source:* **duplicate inline**, not shared. `adapt_music_doa.m`'s `n_sig = 2*n_comp` (desired + 1 jammer, locked single-jammer scope) split is re-derived directly in `adapt_tracking_update.m`/`adapt_predict_update.m` rather than factored into a shared helper — zero risk to the already-passing P8 MUSIC gates, at the cost of the same assumption living in two places.
2. *Thin noise subspace:* **robust estimator**, not a fallback or a DOF floor. The noise-floor estimate uses `median`, not `mean`, over the bottom `N_el - n_sig` eigenvalues (helps once there are more than 2; on `patchs_with_monopoles` total-pol, `N_el=6, n_sig=4` still leaves only 2, where median=mean — accepted, not solved, pending real data).
3. *Config key:* **new key**, `adapt.loading_factor_db` — NOT a reinterpretation of `diagonal_loading_db` in place. The old key keeps its old meaning and stays required; the new key is optional and opt-in (see below), so no existing config or mental model silently changes meaning.
4. *Rollout:* **opt-in alongside the fixed loading** (mirrors `weight_smoothing_mu`'s P8 rollout). `loading_factor_db` absent/empty → `state.adaptive_loading = false`, byte-identical to pre-P9 behavior; present → the tracker recomputes `loading` every step from `R_hat`'s own spectrum instead of using the fixed value. `test_antijam_tracking.m`/`test_antijam_predict.m` fixtures don't set the new key, so both gate suites are unaffected by this change.

**First implementation didn't fix the regression (2026-08-02):** the initial version set `loading = loading_factor * noise_floor_hat` (noise floor alone). Re-running the demo showed **no improvement** (oracle gap 13.62 vs. 13.61 dB, unchanged). Diagnosed by inspecting `R_hat`'s eigenspectrum directly: `[44110, 1309, 1.09, 1.04, 1.01, 0.97]` — `noise_floor_hat` correctly converged to `0.98` (true noise floor is exactly 1 by construction), but **the noise floor never differs between regimes**; what varies is the *signal* eigenvalue (2 in the old regime, 44110 here), and a loading of `~10` is negligible next to either the signal or jammer eigenvalue regardless of what the noise floor is. Referencing loading to the noise floor alone reproduced the old fixed value almost exactly — no actual adaptation occurred.

**Corrected formula:** `loading = loading_factor * sqrt(sig_power_hat * noise_floor_hat)`, the geometric mean of the noise floor and the desired-signal power actually measured in `R_hat`. `sig_power_hat` is the Rayleigh quotient of `R_hat` at the **known** `e_s` direction (`trace(e_s' R_hat e_s) / trace(e_s' e_s)`) — cheap, and sidesteps any signal/jammer subspace-rank question since `e_s` (unlike the jammer angle) isn't unknown; `noise_floor_hat` is the existing bottom-eigenvalue median. Both are smoothed through the same `forgetting_lambda` EMA as `R_hat` (`state.sig_power_hat`, `state.noise_floor_hat`).

**Empirical validation (2026-08-02):** a brute-force fixed-loading sweep on the broken scenario (`sigma_s_db=30`, `jn_ratio_db=10`) found the best achievable oracle gap is **~8.2 dB at loading≈100–300** (vs. 13.6 dB at the old fixed 10) — this regime is fundamentally harder than the calibrated one (signal 20 dB above the jammer degrades the achievable null regardless of loading), so 8.2 dB, not ~1 dB, is the realistic target here. The geometric-mean formula with `loading_factor_db=0` (factor=1, no extra tuning) landed at **loading≈205** in this regime — inside that empirical sweet spot — while giving **loading≈9.2** when `sigma_s_db` is reverted to the original calibrated value of 3 (matching the P2-tuned `diagonal_loading_db=10` almost exactly, on the same array/jammer). One untuned formula reproduces both regimes' known-good loading order of magnitude.

**Implementation:** `adapt_tracking_init.m`/`adapt_predict_init.m` accept the optional `loading_factor_db`, guard `n_sig < N_el`, and seed `state.noise_floor_hat = state.sig_power_hat = 1.0` (matching `R_hat = eye(.)` at k=0, where the Rayleigh quotient at any unit-norm-ish `e_s` is 1). `adapt_tracking_update.m`/`adapt_predict_update.m` compute both estimates each step (private `noise_floor_estimate` helper for the former; the Rayleigh quotient inline for the latter), EMA-smooth them, then set `loading` from the geometric mean. `config.yaml`'s `adapt.loading_factor_db` set to `0` (trial).

**Demo re-run confirms the fix (2026-08-02):** full `run_mode_c_demo_script` re-executed with `loading_factor_db: 0` — oracle gap 13.62→**7.86 dB**, `trace_ONOFF_lcmv.png`/`mode_c_comparison_ONOFF.png` show the SINR trace now tracking the oracle's on/off shape with bounded ~5 dB ripple and directivity oscillating in a sane ±6 dBi band, vs. the pre-fix wild swings between −12 and +5 dBi with no discernible relationship to the jammer state. Both `test_antijam_tracking.m`/`test_antijam_predict.m` gate suites still pass unchanged (opt-in, key absent in fixtures). 7.86 dB (not ~1 dB) is the realistic ceiling for this specific regime per the brute-force sweep above — genuinely harder, not a remaining bug.

**Gate test written and passing (2026-08-02):** `MATLAB/tests/test_antijam_adaptive_loading.m`, 5 gates on the same toy 8-element ULA fixture as `test_antijam_tracking.m` (unit-gain elements, K=16, lambda=0.90): (1) `loading_factor_db` absent/empty → `state.adaptive_loading=false`, bit-identical `loading` to the old fixed path; (2) `N_el <= 2*n_comp` errors (`TooFewElements`); (3) adaptive loading still passes the original P2 gate (<1 dB) at the tuned `sigma_s_db=0` point; (4) a `sigma_s_db` sweep `[-20..40]` dB with a **single** `loading_factor_db=0` asserting adaptive is never >0.3 dB worse than the fixed `diagonal_loading_db=10` baseline at any point; (5) a clear, conservatively-thresholded win at the high end (`sigma_s_db=30`: >0.5 dB better; `sigma_s_db=40`: >1.5 dB better). Thresholds are calibrated from the actual measured sweep (regression ≤0.013 dB everywhere; improvement +1.16 dB at 30, +3.1 dB at 40 — see the test file's header for the full numbers), not guessed. Notably, the win on this toy ULA is much smaller than the real-array demo's 13.6→7.9 dB — attributed to K=16 (vs. the demo's 128) capping how much loading tuning alone can buy back, consistent with the P8 batching-fix finding that snapshot count, not loading, is the dominant lever on the estimation-noise floor. `adapt_lcmv`/`adapt_lcmv_null`/`adapt_maxsinr` are unaffected (still take a plain scalar `loading`).

**Weight-vector smoothing feature (2026-08-01/02):** even with the batching
fix, `lcmv`/`predict` still "snap" to a fresh closed-form solution every step —
no amount of `R_hat` smoothing produces a genuine gradual approach to the
optimum on a sharp-optimum scenario. Added optional `adapt.weight_smoothing_mu`
(new key, default off): phase-aligned EMA on the *applied* weights,
`w <- (1-mu)*w + mu*w_target`, in `adapt_tracking_update.m`/
`adapt_predict_update.m`. Opt-in only (`mu` absent/1 reproduces prior behavior
exactly, verified `max|Δw|=0`); costs measurable availability/reacquisition
speed as mu drops, so it has NOT been folded into the P2/P8 gate suites (which
still test the un-smoothed tracker) — only `config.yaml`'s demo/campaign
tuning uses it (`weight_smoothing_mu: 0.25`, alongside `snapshots_per_step:
128`). Final mode_c_demo (25 dB jammer, 20 s toggle scenario): avail
96.1%/96.1%, oracle gap 3.06/2.93 dB (`lcmv`/`predict`), visibly smooth climb
after every turn-on. See `docs/notes.md` `[P8]` 2026-08-01/02 entries for the
full sweep data and the base-tuning correction (reverted `diagonal_loading_db`/
`forgetting_lambda` to 10 dB/0.90 after re-sweeping against the demo's actual
scenario — an earlier "14 dB/0.95" combo had been fit to a since-changed,
much weaker 1 dB jammer scenario).

### P10 — Jammer carrier-frequency estimation + RF notch (amendment) — Status: **done** (2026-08-03: implemented, 10 gates pass, real-array demo run; campaign integration deliberately left opt-in)

Triggered by a customer request: identify which frequency the unknown jammer is
on, inside a ~1% band around the array's design frequency (2.4 GHz -> ~24 MHz),
so an **RF notch filter** can add spectral attenuation on top of the spatial
nulls. Two independent rejection mechanisms.

**The blocker was that the simulator had no time or frequency axis at all.**
Snapshot columns were i.i.d. Gaussian draws — spectrally white by construction —
so there was literally nothing to estimate. This phase adds the temporal layer,
amending the Section 1 locked scope row above.

**In-session design decisions (2026-08-03, user Q&A):**
1. *Desired-signal occupancy:* **wideband**, filling the captured band. A narrow
   notch removes ~1% of signal power (0.057 dB) while killing the jammer.
2. *Jammer waveform:* **CW tone** first. Narrowband-noise and swept jammers are
   follow-ups on the same substrate (frequency HOPPING is already implemented —
   scenario `freq: "hop"`).
3. *Deliverable:* estimate + **modeled** notch benefit. No filter-coefficient
   synthesis: an LTI notch identical on every element COMMUTES with the linear
   beamformer, so filtering samples then combining equals scaling the combined
   powers. Two scalars in the SINR equation is exact, not an approximation.
4. *Architecture:* **RF notch with a separate pre-notch monitoring tap**
   (`notch.adaptation_tap: "pre"`). A single-path notch would erase the jammer
   from the snapshots and blind the DoA / covariance / frequency trackers; that
   blinding failure mode is modelled as `"post"` so it can be demonstrated.

**Backward-compatibility invariant (the load-bearing constraint):** a
random-phase CW tone has the SAME spatial second-order statistics as complex
Gaussian noise, and every Mode C algorithm consumes only `(X*X')/K`. So
`adapt_tracking_*`, `adapt_predict_*`, `adapt_music_doa`, `adapt_lcmv*`,
`adapt_maxsinr` and `agent_*` are untouched — **no spatial algorithm changed in
this phase**. Rollout mirrors P9's opt-in style: `sim.fs_hz` absent -> the
generator is byte-identical to pre-P10 under the same seed.

**New modules** (flat `antijam_utils/`, R2020a base MATLAB — `fft` only):
`sim_jammer_waveform.m` (CW block), `sim_notch_response.m` (closed-form 2nd-order
notch: `|H|^2 = (D^2 + d a^2)/(D^2 + a^2)`, plus the exact band-limited insertion
loss), `adapt_freq_estimate.m` (stateless periodogram estimator),
`adapt_freq_init/update.m` (lock / smooth / hop-reset / hold-through-OFF, and the
notch command), `plot_freq_waterfall.m`. Modified: `sim_engine_init/step`,
`sim_scenario` (`f_j_hz` track + `freq_hop` events), `closed_loop_run`,
`kpi_evaluate` (new `freq_rmse_hz`, `notch_gain_db`). New gate suite
`tests/test_antijam_freq.m` (10 gates).

**Config:** `sim.fs_hz` (ships COMMENTED OUT), `antijam.f_center_hz`, per-scenario
`freq` (`constant` + `f_j_offset_hz` | `hop` + `f_j_hop_offsets_hz` +
`f_j_hop_period_s`, pre-populated on S1-S6 plus a new S7 hop scenario),
`adapt.freq` (`nfft_factor`, `presence_snr_db`, `smoothing_lambda`), and a new
top-level `notch` section (ships INERT, `mode: "off"`).

**Key implementation findings:**
1. *The Hann window was wrong here.* Tapering is the reflex, but a window
   suppresses leakage from strong NARROWBAND components and — under the locked
   single-jammer scope — the only narrowband component in the band IS the
   jammer. The desired signal is white and has no sidelobes to smear, so Hann
   only cost variance. Measured back-to-back (200 trials): rectangular beats
   Hann 242 vs 344 Hz RMSE at `sigma_s_db=3`, and 614 vs 1247 Hz at
   `sigma_s_db=20`. Switched to rectangular. 8x zero-padding adds nothing over
   4x (343 vs 344 Hz). Jacobsen-type interpolators do NOT apply to a zero-padded
   spectrum (they assume adjacent un-padded bins) — measured 22 kHz, ~90x worse.
2. *`presence_snr_db: 10` sat inside the noise distribution.* A white
   periodogram's own max/median over 512 bins is ~9.5 dB with nothing
   transmitting, so 10 dB false-alarmed on **19% of jammer-OFF steps** and the
   tracker chased noise peaks instead of HOLDING. Measured separation on the
   real array is [12.6 dB OFF max, 18.7 dB ON min]; retuned to **15.0 dB** ->
   0% false alarm, 0% missed. Gated by G10.
3. *Accuracy is set by the DESIRED SIGNAL, not the noise floor.* What limits the
   estimate is the in-band ratio `sigma_j^2|e_j|^2 / (sigma_s^2|e_s|^2 +
   sigma_n^2)`; once `sigma_s_db` approaches `jn_ratio_db` the wideband signal
   is the dominant competitor and accuracy roughly halves. The textbook
   J/N-based CRB is optimistic by ~5x for that reason.
4. *A notch's benefit is capped by the jammer-to-noise ratio AT THE BEAMFORMER
   OUTPUT.* It removes only what the jammer still contributes. This makes the
   two mechanisms **complementary coverage, not additive gain** — and means the
   payoff depends entirely on how much spatial DOF the array has to spare.

**Measured (real array, `patchs_with_monopoles`, total pol, 6 elements, J/N 20 dB,
fs 24 MHz, K 128; `results/freq_notch_demo/`):** carrier RMSE **~2 kHz** = 1% of
the 200 kHz notch width, i.e. ~1 dB of the notch's 35 dB given up to estimation
error. SINR, spatial-null-only -> null+notch:
- **Off-beam jammer: 23.6 -> 33.0 dB (+9.4)**. The 6-element dual-pol array is
  DOF-limited (rank-2 desired + rank-2 jammer out of 6), so its null is shallow
  enough to leave the notch real work. Note this is NOT what the toy 8-element
  single-pol ULA in the gate suite shows (+0.02 dB) — that fixture has a large
  DOF surplus and a near-perfect null. The gates bound the mechanism; the demo
  measures the payoff.
- **Main-beam jammer: -0.0 -> 27.9 dB (+27.9), availability 0% -> 99.9%.** The
  headline. This is the case Section 5's `guard_deg` explicitly declares OUT OF
  SCOPE for spatial nulling — nulling the main beam would destroy the desired
  signal. The notch is orthogonal to angle and rescues it outright.
- **Hopping carrier + on/off: 28.4 -> 34.0 dB (+5.5), availability 96.8% ->
  99.6%.** The notch also covers the covariance tracker's reacquisition lag at
  each turn-on (held through the OFF gap, so it is already correct on the first
  step back), and re-locks within one step after each carrier hop.

**Verified:** all 10 P10 gates pass, and all 9 pre-P10 suites (37 tests) pass
unchanged — `sim`, `kpi`, `tracking`, `predict`, `adaptive_loading`,
`lifecycle`, `spsa`, `bandit`, `codebook`.

**Not done / known limitations (honest list):**
- **Campaign not re-run with the waveform layer on.** `sim.fs_hz` ships
  commented out, so `run_antijam` behaves exactly as before. Turning it on is a
  one-line change (all seven scenarios already carry `freq` keys) but the KPI
  table has not been regenerated under it. This also inherits the standing P7.4
  caveat that the 2-D campaign was never re-tuned.
- **`oracle_gap_db` becomes signed against a spatial-only reference** when the
  notch is active: `oracle_sinr_db` is computed from `sim_analytic_covariance`
  and knows nothing about the notch, so a notched run can legitimately EXCEED
  it. Read it as "gap vs the spatial-only oracle", or compare `notch_gain_db`.
- **Wideband/barrage jammers**: a notch wide enough to cover them eats the
  desired signal. Only the spatial null helps there.
- **Narrowband array response is an assumption**: element patterns are treated
  as frequency-flat across the 1% band (true to first order). A genuine wideband
  model needs multi-frequency CST exports.
- **Multiple jammers on different carriers**: the estimator returns the
  strongest peak; the single-jammer scope stands.
- **Coherent-polarization jammer deferred**: a real polarized CW source is
  coherent across polarization components (effective rank 1, not 2). The
  independent-per-component phase in `sim_jammer_waveform` deliberately
  preserves the existing "unpolarized source" convention so
  `sim_analytic_covariance` and MUSIC's `n_sig = 2*n_comp` stay valid. This is a
  modelling decision to revisit, not a bug.
- **Filter transients / group delay** are not modelled (LTI steady state only).
- **ADC dynamic range and front-end saturation relief** — often the *main*
  real-world reason to prefer an RF notch over a digital one — are not modelled,
  because the sim has no quantization or compression. The reported benefit is
  SINR only, which **understates** the practical value of an RF notch.

### P11 — Sweep instrumentation: scenario figures, J/S collapse, cancellation metrics (amendment) — Status: **done** (2026-08-31: library + driver implemented; 19,200-run campaign complete, 0 failed cell-seeds, 47 figures in `results/amplitude_sweep/2026-08-30_231708/`; findings in `docs/notes.md`.)

**[2026-08-31 correction, after review with Snir.]** Two claims in this phase's
first write-up were overstated and are withdrawn:
1. *"The operational-status panel catches a failure invisible in every other
   metric."* False. Across all 256 cells, `oracle_gap_ss_db` (a pure SINR
   metric) and `-dir_loss_db_ss` correlate at **r = 0.94-0.996** with means
   within ~1 dB — the oracle-gap panel had been reporting the same thing in dB
   of SINR since 2026-08-03. The directivity metric adds interpretation, not
   detection, and every cell it flags "beam fail" has 100% availability and a
   working link. The panel is a **diagnostic**; the label overstated it.
2. *"MPDR self-nulling on the desired signal, full stop."* Also false — real
   cancellation would collapse `p_sig = sigma_s^2 |w' e_s|^2` and hence SINR,
   which does not happen. The actual mechanism is white-noise-gain growth
   (`||w||^2` rising, and `p_noise = sigma_n^2 ||w||^2`).

The argument that WOULD make directivity loss operationally real is robustness
to **steering-vector mismatch** — and the simulator cannot test it: `p_sig`
uses `sim_state.e_s`, the identical vector handed to `adapt_lcmv`, so mismatch
is exactly zero by construction. **Follow-up (not done): add a pointing- /
calibration-error knob to `sim_engine_init`**, which would convert the
directivity argument into an SINR argument and settle the fixed-vs-adaptive
loading question in the currency that actually matters.

Triggered by reading `results/amplitude_sweep/2026-08-03_140246/` with Snir. The
sweep's *numbers* were sound; its *instrumentation* had three concrete gaps, each
of which had already caused a misreading.

**Gap 1 — the scenarios were never plotted.** The results folder contained
heatmaps only. Nothing in it stated what "ONOFF" or "DRIFT" meant, where the
jammer was, or when it transmitted; the reader had to take `sweep_params.txt`
on faith. Fixed by `plot_scenario_overview.m`, which renders `sim_scenario`
ground truth (theta_j, phi_j, J/N with OFF phases masked and shaded, angular
separation vs `guard_deg`, typed event ticks) *before* the sweep runs, so an
aborted campaign still documents itself. Note this is ground truth for the
simulator/oracle/KPI code only — the plan's algorithm-isolation constraint is
untouched, since nothing here is fed to any `adapt_`/`agent_` function.

**Gap 2 — colour scales auto-stretched degenerate metrics into false alarms.**
The oracle dead-time panel held 0.0-0.1 s out of a 60 s run, auto-scaled to
[0, 0.05], and rendered as saturated yellow across the entire plane: a
near-perfect result drawn as total failure. `plot_amplitude_heatmaps` gains an
optional `clim_floor` (a minimum span the auto range must cover) plus a
`categorical` style and tick thinning.

**Gap 3 — desired-signal cancellation had no metric.** At `sigma_s_db` >= 25 in
ONOFF, the fixed-loading beamformer's directivity toward the target reached
**-7.8 dBi** while its SINR still read 30+ dB. That is textbook MPDR
self-nulling (snapshots contain the desired signal), it is the failure mode P9's
loading is supposed to guard against, and **every metric in the sweep reported
it as success**. Two additions:
- `dir_loss_db_ss` = steady-state directivity minus the QUIESCENT beam's
  (LCMV at R = I; 5.13 dBi on `patchs_with_monopoles`/total-pol).
- a 4-level `operational_status` mask (availability >= 90% AND directivity loss
  <= 3 dB) whose code 2 — "beam fail", SINR passes and the beam is destroyed —
  exists specifically to make this corner un-missable.

**Also added:** `plot_js_curves.m` (every cell replotted against J/S alone, to
test empirically whether a metric needs the 2-D plane rather than asserting it)
and `plot_cell_traces.m` (full time histories for four regime-representative
cells per scenario, since six scalars per run hide every transient).

**Two scenarios added, both derived from the findings rather than for coverage:**
`FASTONOFF` (5 s toggle vs 20 s — discriminates "transient-driven" from
"steady-state property of the on-phase", and makes recovery time informative at
~20 events/run) and `WINDOW` (60 s silent -> 60 s jamming -> 60 s silent; the
only scenario emitting `turn_off`, hence the only one that can show whether the
beam RECOVERS). The `WINDOW` smoke trace already sharpened the diagnosis: at
`sigma_s` = 30 dB the fixed-loading beam sits ~10 dB below quiescent
directivity **even while the jammer is off**, so the damage is not
jammer-driven — the ONOFF-only framing had obscured that.

**No `sim_`/`adapt_`/`agent_` module was modified.** This phase is composition
and rendering only, plus `matlab_utils/` reused unmodified, so every P1-P10 gate
stands unchanged.

**Exit criteria:** the overnight campaign completes; the P9 adaptive-vs-fixed
loading verdict is re-read at 5 seeds (the 2026-08-03 single-seed result — a
narrow high-`sigma_s`/low-J/N win against a broad regression down to -7.8 dB,
including a collapse of the `sigma_s = 0` availability row from 92-98% to 0% —
is not yet trustworthy enough to change a default on); and P9's Status is
updated from that reading.

### Phase P12 — Test coverage: arrays, jammer angles, and a tiered suite

**Status:** in-progress (opened 2026-09-01; tiers A/B/C built and run 2026-09-01, seed count resolved, drift blind spot open)

**Motivation.** P11 bought enormous resolution on one axis and none on the
others. Its 19,200 runs resolve a 16x16 (`sigma_s`, J/N) plane, but every one of
them uses the same array (`patchs_with_monopoles`, 6 elements) and the same
jammer position (theta = 90, phi = 200, fixed 60 deg from the target). Array
geometry and jammer angle — the two axes most likely to hide a failure — have
never been varied at all. P11 also found the amplitude plane's structure is
essentially horizontal (`sigma_s`-dominant, nothing collapses onto a J/S curve),
so most of that resolution is re-measuring a known trend.

The second problem is metric arbitration. The campaign reports 9 metrics per
cell with no single ranking number, which is why the P9 verdict could be reached
in P11 and then partly withdrawn a day later: "which loading mode is better"
depended on which panel you read.

**Headline metric — oracle-tracking score.** One number per
(array, jammer position, scenario, algorithm) cell:

```
track_score_pct = 100 * mean( (oracle_sinr_db - sinr_db) <= track_tol_db )   % track_tol_db = 3
```

The fraction of the run spent within 3 dB of the perfect-knowledge LCMV.
Normalized against the best achievable, so cells at different amplitudes,
angles and arrays are directly comparable — which raw availability is not, since
it saturates at 100% across every easy cell and cannot rank algorithms there.
It folds convergence speed, steady-state gap and recovery into one number, and
the oracle scores exactly 100 by construction, giving every grid a free sanity
anchor. Beam integrity rides along: P11 measured `dir_loss_db_ss` at r = 0.943
(STATIC) to 0.996 (ONOFF) against `oracle_gap_ss_db`. Pass threshold: >= 90.
Every existing metric stays in the CSV as a diagnostic — they explain *why* a
cell scored low, they just stop competing to be the verdict.

**Difficulty coordinate (plotted, not scored).** `coh = |e_s' e_j| / (|e_s| |e_j|)`
at the jammer's nearest grid point. 45 deg of separation means something
different on a 6-element array than on a 4x4; a coherence of 0.3 means the same
thing on both. Grating-lobe blind spots appear as a coherence spike at an angle
where separation says the problem should be easy.

**Tiers.** Tier A gates Tier B: there is no point reading edge cases while a
nominal cell fails.

| Tier | Question | Runs | Wall clock |
|---|---|---|---|
| 0 Gates | Did anything break? | 33 existing | seconds |
| A Acceptance grid | Does it work in the easy cases, on every array, at every reasonable angle? | ~270 | ~2-3 min |
| B Stress axes | Where does it break? | ~400 | ~4 min |
| C Amplitude sweep | How does it degrade with signal and jammer power? | ~2,200 (pruned) | ~30 min |

- **Tier A** — nominal amplitude (`sigma_s_db` = 10, `jn_ratio_db` = 20).
  3 arrays (`patchs_with_monopoles` 6 el / `total`; `spacing0.6` 16 el 4x4 /
  `Copol`; `ManyDipoles` 20 el) x 5 jammer positions x 3 scenarios (STATIC,
  DRIFT, WINDOW) x 3 seeds x {oracle, lcmv}. Jammer positions are specified as
  **angular separation from that array's target**, not absolute angles, so the
  set means the same thing on every array: {20, 45, 90, 135} deg plus one at 45
  deg displaced into the orthogonal cut. Polarization and target direction are
  declared explicitly per array case — no inherited default (CLAUDE.md rule 4).
- **Tier B** — one axis perturbed at a time so a failure is attributable:
  near-guard (`guard_deg` + 5), near-endfire (theta ~5 and ~175), a grating-lobe
  hunt on `spacing0.6` (5 deg steps over a 60 deg arc, scored against measured
  `coh`), low signal (`sigma_s_db` = 0), fast drift (10 and 20 deg/s), and
  cycle stability (ONOFF, 3 cycles, recovery reported per cycle index).
- **Tier C** — the P11 sweep pruned to `0:5:30` on both axes (49 cells),
  3 scenarios, 3 seeds. The 16x16 / 5-scenario / 5-seed form stays reachable as
  an opt-in `profile = 'fine'`: P11's reason for refining the grid was real, it
  just is not the default.

**Seed and cycle policy (both questions were open, neither was measured).**

- *Cycles.* Repeated on/off cycles were serving two conflated purposes:
  averaging recovery over several turn-on events, and checking the tracker does
  not accumulate state across cycles. The first is better bought with seeds. The
  second genuinely needs >= 3 cycles but only in one dedicated scenario, and it
  must be reported **per cycle index** — averaging is precisely what would hide a
  cycle-over-cycle drift. So WINDOW (one clean turn-on, one clean turn-off)
  becomes the recovery measurement used everywhere; ONOFF keeps 3 cycles and
  gains a per-cycle readout; FASTONOFF (20 cycles) leaves the default profile,
  since P11 already killed the hypothesis it existed to test.
- *Seeds.* The spread has never been measurable: `mean_over_seeds` averages
  inline and neither the CSV nor the `.mat` retains per-seed values. P12 emits a
  `<metric>_std` column beside every mean and sets the seed count from the
  measured spread, rather than from the guess that produced 5.

**Known bug this phase forces out.** `dir_ref_dbi` is cached from the first
oracle run of a campaign. It is a property of the array, so the moment a second
array enters the campaign the reference silently becomes wrong. Extracted as
`kpi_quiescent_directivity` and called once per array.

**No `sim_`/`adapt_`/`agent_` module is modified.** This phase is test
infrastructure only; every P1-P11 gate stands unchanged.

**Blind spots explicitly NOT covered (deferred by decision, recorded so they are
not silently omitted):**
- *Steering-vector / calibration mismatch* — the largest untested failure mode,
  and structurally untestable today: `sim_engine_step` computes `p_sig` from the
  identical `e_s` handed to `adapt_lcmv`. `data/spacing0.6_disturbed3` is a
  file-for-file counterpart to `data/spacing0.6` and is a ready-made physical
  mismatch pair whenever this is picked up; the change is an optional
  assumed-patterns path in `sim_engine_init` plus one line in `closed_loop_run`.
- *Multiple simultaneous jammers* — outside the declared milestone scope.
- *Polarization mismatch* — the `n_comp = 2` machinery exists but is never
  exercised against a jammer whose polarization differs from the assumption.
- *Target direction* — fixed per array; a natural Tier B extension once the
  jammer-angle axis is trusted.

**Results (2026-09-01 first run).**

- *Seed count: resolved.* Median seed-to-seed std of `track_score_pct` is
  0.13-0.18 pp on the acceptance grid and 0.72 pp on the pruned sweep (p90
  1.4-4.2, max 8.6). Against score differences of interest running 20% vs 98%,
  **3 seeds** is ample; both drivers set there. 5 was more than needed.
- *Cycles: resolved.* ONOFF3 (three cycles) scores 96.3 / 96.6 / 98.0% on the
  three arrays — no cycle-over-cycle accumulation. Multi-cycle averaging is
  retired everywhere else in favour of WINDOW plus seeds.
- *Cost.* Pruned sweep: 1,323 runs in 707 s, against 19,200 in 8,982 s.
  Acceptance grid A: 270 runs in 225 s. Profile B: 276 runs in 232 s.
- *Refactor is faithful.* All 33 gates pass, and a STATIC / sigma_s 10 /
  J/N 20 cell re-run through the extracted metric code reproduces
  `results/amplitude_sweep/2026-08-31_205119` to every printed digit.

**Open finding — angular tracking speed.** Every static case passes
(STATIC/WINDOW 95.8-100% on all three arrays, all five positions); every
profile-A failure is a DRIFT case. `patchs_with_monopoles / sep20_th / DRIFT`
scores 20% at 98.8% availability — the old headline metric called it a pass.

Re-baselined 2026-09-06 with `ManyDipoles` on `'Theta'`: **13 of 15 DRIFT cells
fail** (was 11). That array's row drops from 78.3/95.2/85.8/96.4/99.8 to
41.5/69.3/57.4/77.1/95.0, i.e. it fails four of five positions like the other
two. The earlier reading — that the 20-element array was largely immune and
that DoF or grid quantization explained it — is **withdrawn**: most of that
advantage was the phantom second component. Drift is a systemic weakness of the
`lcmv` covariance tracker that no array here escapes.

**Caveat that cannot be designed away:** the `ManyDipoles` row is now a
single-polarization problem (n_comp = 1) against the other two rows'
dual-polarization (n_comp = 2). Different signal models, different SINR
normalisation, so absolute scores are NOT comparable across rows; comparisons
within a row (algorithm vs algorithm, position vs position) remain valid.

**Closed hypotheses.** No grating lobe on `spacing0.6` at 0.6 lambda (coherence
falls 0.88 -> 0.31 over 10:5:70 deg with only a 0.365 bump at 65 deg; scores
98.4-99.0% throughout). Low signal (sigma_s = 0 dB) is a non-event in tracking
terms (98.8-99.8%).

**New config finding.** `guard_deg` = 5 is too small for ManyDipoles:
`near_guard` (10 deg) scores 0.1% at steering coherence 0.9948. config.yaml
derives the 5 deg guard from the ManyDipoles cut's 15 deg HPBW; that looks
optimistic by about 2x.

**Exit criteria:** Tier A passes on all three arrays at all five positions
(currently NOT met — the DRIFT column fails on two of three arrays); the seed
count is set from measured `_std` and recorded here (done); Tier B's
`difficulty_scatter` is reviewed and every point below the trend is either
explained or opened as a follow-up (done — all are the drift finding, the
ManyDipoles guard finding, or near-guard cases).

**`predict` evaluated (2026-09-01, DRIFT column, 135 runs / 859 s): it is NOT
the drift fix, and it cannot be.** On `patchs_with_monopoles` and `spacing0.6`
it is bit-identical to `lcmv` (`max|W_predict - W_lcmv|` = 0.000e+00 over a
whole run): `adapt_predict_update.m:127-137` takes the `adapt_lcmv_null(R_hat,
e_s, [], loading)` branch whenever the jammer is detected present, which IS the
`lcmv` update, and a constant-power drifting jammer is present at every step.
`predict` only deviates around an on/off transition, and additionally needs
`min_periods` = 3 observed cycles before it trusts a period. The drift gap was
never in its scope.

**The `ManyDipoles` regression was a polarization-config bug, RESOLVED
2026-09-06 — and the earlier front/back-ambiguity diagnosis is RETRACTED.**
That claim rested on a measurement artifact: `angular_separation_deg` clamped
with `min(max(x,-1),1)`, and MATLAB's min/max ignore NaN, so NaN inputs returned
exactly 180 deg. Measured properly, `ManyDipoles` has the LOWEST antipodal
coherence of the three arrays (0.013 vs 0.318) and MUSIC's pseudospectrum peaks
exactly on the truth (DoA error median 3.3 deg when presence fires).

Real cause: `ManyDipoles` is an ideal-dipole export with no E_phi (-107 dB of
numerical residue), and the grid ran it as `polarization: 'total'` for
cross-array comparability. That makes `n_comp` = 2 while each source is
physically rank-1, so `adapt_music_doa`'s hardcoded `n_sig = 2*n_comp` reads
presence off a pure-noise eigenvalue (gap 0.72 dB against a 6 dB threshold
where a genuinely dual-pol array gives 19.75 dB). Presence then failed on 84.7%
of steps and `adapt_predict_update` fell back to `R = eye`. Switching that array
to `'Theta'` restores presence to 82-100% and removes the regression.

Landed: `select_polarization_stacks` hard-errors on `'total'` with a component
more than 60 dB down (the arrays in `data/` split into two groups with a 91 dB
gap, so the threshold is unambiguous); the grid runs `ManyDipoles` as `'Theta'`;
`angular_separation_deg` is NaN-safe. Full 23-file test suite passes.

Deferred, and still worth doing: a rank-AWARE presence statistic (desired-signal
rank from `e_s`'s singular values, or project `e_s` out of `R_hat` and test the
residual) for a weak-but-real second component — no array in `data/` occupies
that grey zone, and it would change the P8 "model order hardcoded to 2"
contract. Also deferred: dropout hysteresis so one missed detection cannot
discard a converged covariance. **P8's DoA front-end remains untested on real
element patterns** (`test_antijam_predict` uses a toy analytic ULA); a P8 gate
on a real array is still open.

**Forgetting-factor sweep done (2026-09-06, DRIFT column, 225 runs / 61 s;
`results/lambda_sweep/2026-09-06_233956/`). Lambda is a real lever and NOT the
fix.** Mean oracle-tracking score over the 15 cells: 45.7 (lambda 0.95), 55.2
(0.90, current), 68.0 (0.80), 71.2 (0.70) — but the pass count is **2 of 15 at
every value**. No failing cell crosses 90%, and at 0.70 one passing cell drops
below it. Two regimes cross near lambda ~ 0.83: high-coherence theta-cut cells
are lag-limited and improve as lambda falls; the already-passing low-coherence
cells are variance-limited and get worse. **A single fixed forgetting factor
cannot serve both** — structural, not a tuning miss. `ManyDipoles` is nearly
lambda-insensitive, so its drift failure has a different mechanism (plausibly
its 5 deg grid turning smooth drift into 5 deg steps).

**This blind spot IS P8's unimplemented half.** P8's own Status says
"Drift/CV-Kalman follow-up not started" and "Not validated yet: the drift /
CV-Kalman predictor (S2/S3)". The on/off branch was deliberately sequenced
first; the acceptance grid is simply the first thing that measured the cost of
the missing half, and it is large — 13 of 15 DRIFT cells fail on a covariance
tracker with no motion model. **A constant-velocity DoA predictor is the fix;
retuning lambda is not.** This is now the top P8 work item.

**Candidate default change, NOT applied:** lambda = 0.80 dominates 0.90 on this
evidence (same pass count, +12.8 mean points, keeps both passing cells) and is
safer on the OFF-gap decay constraint that drove the 0.98 -> 0.90 re-sweep. Not
applied because only DRIFT was measured and 0.90 was calibrated on
static/steady-state behaviour. Before changing it, run profile A's
STATIC/WINDOW columns and the amplitude sweep at 0.80 vs 0.90. The gate suites
are self-contained (hardcoded `acfg` = 0.90) so they would NOT catch a
regression from a config.yaml change, and `test_antijam_tracking` reports
0.85-0.98 all pass — 0.80 is outside that tested band.

---

### Phase P12b — Mode C evaluation campaign + CV-Kalman drift predictor

**Status:** in-progress (opened 2026-09-07; diagnosis, CV predictor and the profile-A campaign COMPLETE — see Results; the two `fixedload` arms and all Tier B / amplitude re-runs remain)

**Motivation.** P12 left the DRIFT column failing on all three arrays (13 of 15
cells) and named a constant-velocity DoA predictor as the fix, but neither the
diagnosis nor the fix had been carried out. P12b does both, and evaluates the
whole Mode C stack (`lcmv` + `predict`, adaptive vs fixed loading) on one
metric rather than the DRIFT-only slice P12 measured.

**Diagnosis — the drift gap is angle LAG, and it is exactly one λ-horizon.**
Measured on `patchs_with_monopoles` / sep45_th / DRIFT 2°/s, by steering a hard
null from scenario TRUTH (a diagnostic, never an algorithm):

| variant | track% | mean gap dB |
|---|---|---|
| oracle | 100.0 | 0.00 |
| `lcmv` (shipped) | 44.8 | 4.00 |
| null @ true CURRENT angle | 94.8 | 0.88 |
| null @ truth delayed 10 steps | 49.8 | 3.88 |

`lcmv` is reproduced by a truth-steered null delayed 10–11 steps, and 10 =
1/(1−λ) at λ = 0.90. Perfect current-angle knowledge lifts 44.8 → 94.8%. So an
angle predictor is the matching fix, and the ~95% ceiling (grid quantization +
finite null depth + `weight_smoothing_mu`) is the realistic target, not 100%.

**The lag budget is derived, not fitted.** The raw MUSIC angle itself best
matches truth delayed **exactly 10 steps** (mean |err| 0.27° at τ=10, rising
either side) — MUSIC is computed from the same exponentially-forgotten `R̂`, so
it inherits the covariance horizon. Adding the 1-step application delay and the
`weight_smoothing_mu = 0.25` first-order lag gives **lead_steps = 10 + 4 = 14**.
Design rule: `lead_steps` should track 1/(1−λ), so it must be re-tuned if λ moves.

**New modules.** `adapt_cv_init` / `adapt_cv_update` (constant-velocity Kalman
on [θ, θ̇, φ, φ̇] in degrees), wired into `adapt_predict_update` as an **opt-in**
`adapt.predict.cv` block. With the block absent the path is byte-identical to
pre-P12b, so every P1–P11 gate stands. `config.yaml` ships it commented out.

**The mirror fold — a new finding that forced a design change.**
`data/ManyDipoles` is **exactly degenerate under (θ,φ) → (180−θ,φ)**: steering
coherence 1.0000, whole-stack relative difference 2.8e-6. This is NOT the
antipodal pair (180−θ, φ+180) whose low coherence the 2026-09-06 note used to
retract the front/back diagnosis — that retraction measured the wrong pair. The
degeneracy is the textbook up/down ambiguity of a planar array in the z=0 plane
with a common phase centre and no geometric phase re-added; the other two arrays
have ground planes that break it (mirror coherence 0.85→0.08 and 0.87→0.53).
It is **benign for nulling** (identical steering vectors ⇒ a null at the mirror
IS the null at truth) but **fatal for tracking** (the MUSIC peak hops branches
and a naive CV filter differences the hops into a phantom velocity). So
`adapt_cv_init` measures the array's own mirror coherence once and, when
degenerate, folds each measurement to the branch nearer its prediction.
Consequence for reporting: **any DoA-error KPI on ManyDipoles is meaningless
unless computed modulo the fold** — its raw DRIFT DoA RMSE is 68°, median 60°.

**Regression safety is structural, not incidental.** The `min_speed_deg_s` gate
keeps the CV branch out of non-drifting runs, and STATIC / WINDOW are measured
**bit-identical** with cv on vs off (max |ΔSINR| < 1e-12).

**Measured effect (single-cell, pre-campaign):** DRIFT 2°/s 44.8 → 90.3%;
drift + 10° jump 36.6 → 86.7%. Never worse than `lcmv` at any drift rate tested
(1/2/4/8 °/s).

**Second lever found, NOT applied.** `weight_smoothing_mu` is itself a drift
cost: `lcmv` alone goes 44.8 → 55.4 → 59.1% as mu goes 0.25 → 0.5 → 1.0, and
CV+mu=1.0 reaches 93.0%. mu was tuned for other scenarios, so changing a global
default is out of scope here; recorded as a follow-up.

**New gates.** `tests/test_antijam_cv.m` — 6 gates: required-key contract,
constant-velocity recovery + lead correctness, the static guard, the outlier
gate and track drop, the mirror fold, and the azimuth wrap. All pass.

**Test infrastructure.** `run_acceptance_grid_script` gains a `GRID_OVERRIDE`
hook (whitelisted, hard-errors on an unknown field) so a campaign can vary
arms without editing it; `run_mode_c_campaign_script` drives it once per arm
over {adaptload, fixedload, cv_adaptload, cv_fixedload}. No `sim_`/`agent_`
module is modified; `adapt_predict_*` and `closed_loop_run` change only to
carry the opt-in CV path.

**RESULTS (2026-09-07).** Two arms complete at 45 cases each, 0 failed
case-seeds (`results/acceptance_grid/*_profileA_adaptload` and `*_profileA_cv_adaptload`).
Mean oracle-tracking score over the 15 cells, and cells at or above the 90 pass mark:

| scenario | lcmv | predict | predict + CV | passing (lcmv → CV) |
|---|---|---|---|---|
| STATIC | 98.3 | 98.3 | 98.3 | 15/15 → 15/15 |
| DRIFT | 55.2 | 55.0 | **90.3** | **2/15 → 11/15** |
| WINDOW | 99.2 | 99.2 | 99.2 | 15/15 → 15/15 |

- **`predict` ≡ `lcmv` at full scale** (55.0 vs 55.2), confirming the P12 degeneracy
  finding across the whole grid.
- **STATIC and WINDOW move by +0.0 / −0.0 pp**, as the speed gate guarantees.
- **Secondary metrics (DRIFT):** oracle gap 3.19 → 0.70 dB, steady-state SINR
  22.22 → 24.71 dB, beam integrity −1.03 → −1.15 dB. **Availability moves
  98.18 → 98.23% — +0.05 pp for a 35-point tracking gain**, which is the clearest
  evidence yet that availability cannot serve as the headline number.
- **Seed spread:** median 0.07 pp, p90 2.63, max 7.05 — 3 seeds confirmed ample.
- **The 4 remaining DRIFT failures are grid-limited (F7):** three are on the 5°-grid
  array; the fourth (`spacing0.6/sep45_th`, 84.4%) has perfect DoA (median 1.00°,
  presence 100%) and a lead sweep still climbing at L=24, against a truth-steered
  ceiling of 98.3%. Sub-grid MUSIC interpolation is the indicated fix.

**P9 SETTLED.** All four arms complete (180 cases, 1,620 closed-loop runs, 0 failed
case-seeds). Adaptive minus fixed diagonal loading is **+0.00 pp on all 90 cells** of the
no-CV comparison AND **+0.00 pp on all 90 cells** of the with-CV comparison — identically
zero, every cell, both times. The CV gain is also identical under both loading modes
(DRIFT +35.1 pp, 2 → 11 passing either way), so the fix is independent of the loading
question. Whole-grid pass count 64/90 → 73/90. At profile A's operating point
`loading_factor_db: 0` is a no-op, matching config.yaml's own note that it reproduces
the tuned ~10 dB in this regime. The choice can be made on simplicity. It should still
be re-read at the high-`sigma_s` corner P9 was built for, which profile A does not visit.

**TIER B STRESS AXES (2026-09-07, `results/acceptance_grid/*_profileB_cv_stressB`).**
46 cases, 414 runs, 0 failed case-seeds — the first run of these axes with the predictor
enabled. **The predictor is never worse on any of the 46 cells** (zero regress by more than
0.5 pp); mean 87.3 → 91.3, passing 34 → 35.

- *Fast drift bounds the envelope.* At 10°/s: 1.9 → 62.7 (patchs), 44.8 → 87.6
  (spacing0.6), 89.2 → 90.5 (ManyDipoles). At 20°/s: 0.8 → 38.9, 32.3 → 74.4,
  80.1 → 81.2. The reactive tracker essentially stops working at 5–10× nominal;
  the predictor recovers most of it but **does not reach the pass mark**. Honest
  statement: qualified at 2°/s, degraded but functional near 10°/s, not qualified at 20°/s.
- *Static / endfire / low-signal / grating-lobe all move 0.0 pp*, as the speed gate
  requires. The grating-lobe hunt over 10–70° scores 89–99 with no coverage hole,
  re-confirming that closed hypothesis under the new algorithm.
- *`near_guard` on ManyDipoles is 0.1% for BOTH algorithms* — the jammer sits 10° out at
  steering coherence 0.9948, effectively inside the main beam. This confirms P12's finding
  that `guard_deg = 5` is ~2× too optimistic for that array. The predictor correctly does
  not mask it. **`guard_deg` should be re-derived per array.**

**Deliverables:** `results/antijam/p12b_modec_campaign/` (report, deck, PPTX, findings).

**Exit criteria:** the four-arm profile-A campaign completes; the DRIFT column
is re-read with CV on; the P9 adaptive-vs-fixed loading verdict is settled on
the oracle-tracking score; a `lead_steps` default is recorded with its
derivation; and the full gate suite still passes.

---

### Phase O — Stationary on/off jammer, every array, every target

**Status:** in-progress (opened 2026-09-07. First campaign 2026-09-08. **Phase O2
re-run 2026-09-09 at 8 cycles REVERSES the recommendation: the repair is now ON by
default.** The graded release was built, measured worse, and rejected.)

**Motivation.** The customer asked to focus on the stationary on/off jammer and to
verify the stack works on *any* array it is handed, getting as close as possible to
each array's own potential. Both halves turned out to be untested: the anticipatory
on/off algorithm was never firing, and two of the seven exported arrays crashed the
stack outright.

**Scope.** All 7 arrays in `data/`, 5 target directions, jammer separation set as a
multiple of a DERIVED guard, 3 toggle periods (4/10/25 s), duty 0.5, 3 seeds,
{oracle, lcmv, predict}. 198 testable cases × 2 arms = 1,782 closed-loop runs,
0 failed case-seeds.

**Two axes swept that no previous campaign varied:**
- *Target direction.* Quiescent directivity toward a target swings ~18 dB and HPBW
  spans 24-120 deg across (array, target). On ManyDipoles the incumbent (90, 260) is
  the mirror-symmetry plane — that array's most favourable target.
- *Separation in units of the array's own beam*, so the same numbers mean the same
  physical difficulty everywhere.

**`guard_deg = 5` is wrong on every array.** Derived per (array, target) it spans
**16-72.5 deg**. New `kpi_array_profile` returns gain, beamwidth, derived guard,
mirror coherence and MUSIC feasibility. It also refuses cells that are not real
tests: **11 of 35 (array, target) pairs**, each with a reason (no gain, or a main
beam covering the sphere). All five `Dipole` targets are refused — correct, a
1-element array has no spatial DoF.

**TWO DEFECTS made the stack unusable on small apertures (now fixed).**
`Dipole` (1 el) and `patch_back2back` (2 el, dual-pol) previously threw on BOTH
`lcmv` and `predict`: the opt-in P9 loading precondition aborted initialization, and
MUSIC's hardcoded `n_sig = 2*n_comp` threw. Both now degrade with a warning.
`Dipole` scores **100.0** (SINR 5.92 = oracle 5.92) — with one element the quiescent
beam IS the optimum, and the metric correctly reports the array reached its
potential. P9's loading was measured at +0.00 pp on all 90 cells of the P12b
campaign, so it bought nothing anywhere and cost two arrays entirely.

**THE ON/OFF ALGORITHM WAS NEVER RUNNING.** Its anticipatory branch fired on **at
most 1.3% of steps**, and never at all outside a 10-15 s band. Two independent
causes, both arithmetic:
- *Period >= 20 s:* `buffer_len` 1024 steps = 51.2 s with `min_periods` = 3 means a
  period above ~17 s can never be trusted.
- *Period <= 5 s:* presence saturates at 100%. The covariance horizon is 0.5 s but
  the OFF phase is 1-2.5 s, so the eigengap never collapses. **The presence signal
  the periodogram consumes is itself low-pass filtered by the beamformer's own
  lambda.** One forgetting factor was serving two jobs with opposite requirements.

**Repair** (opt-in `adapt.predict.onoff`): a second short-memory covariance for
presence only, a window sized from `max_period_s`, and a lead scaled to the detected
period and capped at a few covariance horizons. Mechanism, over 198 cases —
presence error vs the true duty: 0.455/0.321/0.138 -> **0.127/0.060/0.033** at
T = 4/10/25 s; pre-null firing 0.3-1.0% -> 1.3-4.6%.

**Outcome is MIXED and the repair is NOT recommended as a default yet:**

| array | potential | lcmv | predict | predict+repair | delta |
|---|---|---|---|---|---|
| spacing0.6_disturbed3 | 30.2 dB | 56.6 | 60.4 | **71.2** | +10.8 |
| spacing0.6 | 31.3 dB | 56.9 | 60.7 | **70.3** | +9.6 |
| Monopoles | 18.4 dB | 83.6 | 84.0 | **88.5** | +4.5 |
| patchs_with_monopoles | 26.5 dB | 87.8 | 87.9 | 87.8 | -0.1 |
| patch_back2back | 8.1 dB | 87.2 | 87.2 | 87.2 | 0.0 |
| **ManyDipoles** | 20.8 dB | 83.3 | 83.0 | **79.7** | **-3.3** |

**The regression is a RELEASE-POLICY finding.** All 27 regressing cells are at the
4 s period. Two hypotheses were tested and BOTH refuted by measurement — shortening
`fast_lambda` improved presence error 0.30 -> 0.09 and cutting `lead_frac` halved
the firing rate, and in both cases the score stayed at **exactly 80.1**. The real
cause: with presence saturated, `predict` never reached its "jammer absent" branch
and silently behaved as `lcmv`. Fixing presence exposed that branch, which
**releases the null and returns to the quiescent beam** during OFF; at a 4 s period
re-acquisition costs more than the gain buys (recovery 5.0 -> 9.2 steps).

A causal release gate (release only after N covariance horizons of measured absence)
removes every regression cleanly — the worst ManyDipoles cell goes 66.4 -> 93.5 —
but costs the wins, a hard 10 s cell falling 59.8 -> 39.8. Structural: during OFF the
oracle sits at full quiescent gain, so every held step scores zero, and any fixed
threshold holds through the first N steps of EVERY OFF window. **One constant cannot
serve two regimes** — the same shape as the P12b lambda finding. Shipped defaulted
off; the graded-release replacement is the top follow-up.

**New modules:** `kpi_array_profile`, `save_comparison_video`,
`run_onoff_campaign_script`, `run_onoff_videos_script`, `tests/test_antijam_onoff.m`
(6 gates). Anti-jam suite 59/59. Five side-by-side videos in
`results/onoff_campaign/*_videos/`.

**Known limit:** runs are 4 toggle cycles and period learning needs 3, so ~75% of
each run is spent unlearned. These numbers understate the anticipatory benefit; a
longer-run re-measurement is the cheapest sharpening available.

---

### Phase O2 — graded release: built, measured, rejected; and Phase O reversed

**Status:** done (2026-09-09)

**Two open items from Phase O**, addressed by one campaign of 90 cases × 3 seeds
× 3 algorithms × 3 arms at **8 toggle cycles** (2,430 runs, 0 failed case-seeds):
the binary release policy that provably could not serve both fast and slow
toggling, and the suspicion that 4-cycle runs were too short to judge an
algorithm needing 3 cycles to learn a period.

**The graded release.** The null is relaxed CONTINUOUSLY through diagonal
loading — the physical knob that trades null depth for main-beam gain — rather
than dropped the instant presence goes false. Chosen over blending two
beamformer solutions, which are defined only up to a phase and can cancel. Once
the period is learned the ramp sizes itself to complete inside a fraction of the
predicted OFF window (`release_off_frac`), so it is short relative to a long gap
and never completes inside a short one.

**VERDICT: worse at scale. Negative result.**

| arm (predict) | mean | cells >= 90 of 90 | paired vs base |
|---|---|---|---|
| base (no repair) | 73.5 | 24 | — |
| graded release | 76.1 | 29 | +2.63 |
| **binary release** | **80.6** | **32** | **+7.10** |

Graded vs binary: **-4.46 mean, worse on 45 of 90 cells**, losing at every
toggle period. It does what it was designed to do — on the 11 cells where binary
regresses, binary averages -7.06 and graded +0.18, turning a -25.5 worst case
into +0.2 — but pays far more on the 79 cells that were never the problem.

**Why the tuning misled:** the ramp was tuned on a 5-cell probe hand-picked as
conflict cells (3 fast-toggle regressions vs 2 long-period wins) — a 60/40 split
of a population that is really 11/79. Guard not applied, and recorded for next
time: weight a tuning set by the population's own incidence before trusting it.

**THE QUESTION IS CLOSED.** Taking the better of {base, binary} PER CELL — an
oracle no real rule could beat — scores **81.5 / 32 passing** against binary's
**80.6 / 32**. Every switching, hybrid or confidence-weighted release policy is
therefore bounded at **+0.9 mean and zero additional passing cells**. Building
the graded release was worth it to establish that bound; the bound says stop.

**RETRACTION — Phase O's "regresses ManyDipoles" was a run-length artifact.**
Phase O measured 83.0 -> 79.7 on that array and advised against enabling the
repair. At 8 cycles it is **73.6 -> 77.8 (+4.2)** and the repair improves or ties
on EVERY array (spacing0.6 61.6 -> 72.1; disturbed3 60.7 -> 75.5; Monopoles
79.5 -> 84.5; patchs 90.8 -> 92.0; patch_back2back 98.9 -> 98.9). O-F4 predicted
exactly this. Recovery after turn-on also improves: 14.7 -> 9.7 steps at 10 s,
25.1 -> 16.5 at 25 s.

**config.yaml now ENABLES `adapt.predict.onoff` by default.** The graded release
ships commented out beside it, documented as the better choice only for a
deployment facing fast toggling on a coarse-grid array (ManyDipoles at 4 s:
binary -25.5, graded +0.2).

**Bug found and gated:** with the onoff block absent the release fields are NaN
and `NaN <= 0` is false, so the ramp maths ran on NaN, the loading went NaN and
the beamformer solve turned singular — the run still COMPLETED, silently
returning garbage (a 25 s cell read 12.8 instead of 88.2). Caught only because
the probe printed the un-repaired baseline alongside. `test_antijam_onoff` now
asserts finite SINR and finite weights on an un-repaired run. Suite 59/59.

---

## 5. KPIs and standard scenario suite

### KPIs (implemented in `kpi_evaluate.m` — existing `matlab_utils` metrics untouched)
1. **SINR availability** *(headline)* — fraction of timeline with SINR ≥ `sinr_min_db`.
2. **Recovery time** — updates/probes from a jammer event (jump, power step, turn-on) until SINR re-crosses threshold.
3. **Null-pointing error** — |achieved null angle − θ_j(t)|, tracked over time.
4. **Peak-gain penalty** — main-beam gain loss vs jammer-free Milestone-1 optimum (dB).
5. **Oracle gap** — SINR shortfall vs perfect-knowledge LCMV (dB), per instant and averaged.
6. **Oracle-tracking score** *(headline from P12)* — `100 * mean((oracle_sinr_db - sinr_db) <= 3)`; the fraction of the run spent within 3 dB of the perfect-knowledge LCMV. Normalized against the best achievable, so it is comparable across arrays, angles and amplitudes; the oracle scores 100 by construction.

### Standard scenario suite (defined in config; seeds fixed)
| ID | θ_j behavior | Power | Notes |
|---|---|---|---|
| S1 | Static, random angle per seed | constant, J/N = 20 dB | identification baseline |
| S2 | Linear drift 2°/s | constant | primary tracking case |
| S3 | Drift + 10° jump mid-run | constant | recovery-time case |
| S4 | Static | power step +10 dB mid-run | robustness |
| S5 | Drift, on/off toggling (duty 50%) | constant | non-stationarity stress |
| S6 | Static; silent 0–60 s, ON 60–120 s, silent 120–180 s | `window` mode | null lifecycle: null forms on turn-on, quiescent beam restored after turn-off (added 2026-07-19 per Snir; `tests/test_antijam_lifecycle.m`) |

Angles avoiding the main-beam sector by a configurable guard (jammer inside the main beam is out of scope for a single-jammer milestone — note as known limitation).

---

## 6. Config schema additions (sketch)

> **P0 note:** the schema below is now implemented in `config.yaml` (authoritative copy — it additionally carries `antijam.cut_type` / `cut_theta_deg` / `cut_phi_deg`, `antijam.algorithms`, and the full `antijam.scenarios` suite). Parse verified with `read_config_yaml` on 2026-07-18.

Parsed by the existing `read_config_yaml` — which supports nested **block** mappings, inline flow *lists* `[a, b]`, and block sequences, but **not** inline flow mappings (`{a: 1, b: 2}`). All nesting below is therefore block-style.

```yaml
antijam:
  theta_s_deg: 0.0
  sinr_min_db: 10.0
  sigma_s_db: 0.0          # signal power ref
  jn_ratio_db: 20.0        # jammer-to-noise
  guard_deg: 10.0          # jammer exclusion around main beam
sim:
  dt_s: 0.05               # closed-loop step
  duration_s: 60.0
  snapshots_per_step: 16   # Mode C
  seed: 1234
adapt:
  diagonal_loading_db: -10  # relative to noise floor
  forgetting_lambda: 0.98
  spsa:            # a_k = a/(A+k)^alpha, c_k = c/k^gamma, step norm <= step_max
    a: 2.0
    c: 0.2
    alpha: 0.602
    gamma: 0.101
    A: 15
    step_max: 0.3
agent:
  null_grid_deg: 5.0        # codebook arm spacing
  null_width_deg: 10.0
  method: thompson          # thompson | swucb
  discount: 0.97
  window: 50                # for swucb
```

---

## 7. Open decisions — RESOLVED in P0 (session 2026-07-18)

1. **`sinr_min_db` value** — ✔ default 10 dB adopted (customer may revise; plain config key).
2. **Codebook arm spacing** — ✔ default 5° adopted (`agent.null_grid_deg`).
3. **Reward definition for bandit** — ✔ SINR in dB, clipped at [−10, +40].
4. **Field convention for the SINR engine** — ✔ **config-selectable**, mirroring `run_optimization`'s `polarization` handling (`copol` / any named component / `total`). The convention enters the engine only through whether a secondary component cut is supplied (`E_secondary` empty vs not); `total` uses incoherent power sum with equal power split between components (unpolarized-source assumption — verify in P1 tests). Codebook arms are synthesized under the same `polarization` setting.
5. **Snapshot count per step (Mode C)** — ✔ default 16 (`sim.snapshots_per_step`).

---

## 8. MATLAB implementation constraints & validation

**Compatibility target: R2020a + Optimization Toolbox only** (same constraint as the Milestone-1 compatibility pass — see `docs/MATLAB_R2020a_changes.md`). No Phased Array, Signal Processing, or Statistics Toolbox. No post-R2020a syntax/functions.

- **Repo conventions apply:** flat file = function in `antijam_utils/`, module prefix in the filename, header-comment docstrings in the existing port style, 1-based indexing throughout.
- **No classes** in `adapt_*` / `agent_*` / `sim_*` — plain functions + state structs, `<name>_init` / `<name>_update` pairs.
- **Determinism:** every stochastic component seeds via `rng(seed, 'twister')` from config; all P1/P5 criteria measured under fixed seeds.
- **Complex Gaussian sampling:** `(randn(...) + 1i*randn(...))/sqrt(2)` (base MATLAB; no toolbox needed).
- **Thompson sampling:** rewards are real scalars — `randn`-based Gaussian posterior sampling only.
- The Python-era `# [MATLAB]` porting-flag convention does **not** apply here — this code is MATLAB-native.

**Validation strategy (no Python reference exists for this milestone):** unit tests in `MATLAB/tests/test_antijam_*.m` against **analytic and toy-case ground truth**, in the style of the existing test suite but with fixtures computed in-test rather than loaded from Python-generated JSON:
- closed-form oracle LCMV null depth and SINR on small arrays,
- hand-computed 2-element SINR (1e-10 relative),
- covariance-convergence rates vs theory,
- fixed-seed regression on scenario trajectories,
- codebook arm gate checks (P4 criteria) as automated assertions.

---

## 9. Risks

| Risk | Likelihood | Mitigation |
|---|---|---|
| Bandit tuning (discount vs drift rate) takes longer than planned | Medium | P3 SPSA baseline is a shippable fallback; sweep discount in P5 with automated grid |
| Codebook holes between arms (jammer between sectors) | Low–Med | Coverage plot in P4 gate; overlap arms via `null_width_deg` > spacing |
| Covariance mode over-nulls with limited snapshots | Medium | Diagonal loading swept in P2; loading level in config |
| Pattern-level sim judged insufficient by customer | Low | Interfaces designed so a signal-level engine can replace `sim_engine_step` without touching algorithms |
| `read_config_yaml` subset can't express a needed config shape | Low | Schema in Section 6 already restricted to the supported subset; verified in P0 before implementation |
| R2020a constraint blocks a convenient built-in | Low | Reimplement from definition, as done for the window functions in the Milestone-1 port |

---

## 10. Session log pointer

Per project convention, every working session on this milestone appends an entry to `docs/notes.md` referencing the phase ID (e.g., `[P2] tuned lambda sweep, chose 0.98 — oracle gap 0.7 dB on S2`). Phase `Status` fields in Section 4 are the single source of truth for progress.
