# ManualWeightsTuner — customer feedback round 1: plan

**Status:** **ready for approval** (2026-12-11). No code written yet. Approval covers §0
(D1–D8 already decided, plus D9 proposed below), the work packages in §2, and the estimate in §4.
**Source:** `docs/Optimizer/Regarding the ManualWeightsTuner.txt` (customer email) and
`docs/Optimizer/Phased Array Scan Impedance Developer Guide.pdf` (the "attached document").
**Target:** MATLAB only, `MATLAB/matlab_utils/ManualWeightsTuner.m` + new helper files,
then rebuild `MATLAB/exe/OptimizerApp.exe`. The Python `scripts/manual_weights.py` stays
frozen; the two tuners will diverge from this point (to be recorded in `docs/notes.md`).
R2020a + Optimization Toolbox only. No RF Toolbox, so the Touchstone reader and any
Smith-style plot are written by hand.

---

## 0. Decisions already taken (2026-12-11)

| # | Question | Decision |
|---|---|---|
| D1 | Normalization UX | **One-shot rescale buttons**: they rescale the stored weights once, and the fields are free-form afterwards |
| D2 | `.sNp` port count ≠ element count | **Refuse with a clear error** naming both counts; S-parameter features disabled |
| D3 | Touchstone frequency unit | **Header by default.** If the pattern frequency is out of band, stop with an error that says to set `sparams.freq_unit_override`. *Re-confirmed after seeing that both customer files mislabel MHz as GHz: keep the override rather than ask for a re-export.* |
| D4 | Scan viewer scope | **Current weights + steering sweep** over (θ₀, φ₀) with phase-only steering and the current amplitude taper |
| D5 | Codebase | **MATLAB only + exe rebuild** |
| D6 | Effective gain | **D × η_scan × η_rad**. η_rad comes from the `.ffs` Radiated/Accepted powers. With `.txt` input, η_rad is unavailable and is shown as such |
| D7 | Guide §E (Γ_total) | **Include, corrected and flagged** (Wᴴ in the denominator) |
| D8 | `.ffs` loading | **Add an `.ffs` loader to matlab_utils** (port of `antijam_clear/load_ffs_array.m`) |

**Proposed with this approval:**

| # | Question | Proposal |
|---|---|---|
| D9 | Mismatch / blindness flag (the guide's §D rule fails, see Appendix B, E4) | Test **\|Γₙ\| ≥ Γ_th** directly, with Γ_th = (VSWR_th − 1)/(VSWR_th + 1) = 0.5 for VSWR 3. \|Γₙ\| ≥ 1 is flagged as "reverse power flow". The flag considers only ports carrying at least `sparams.flag_min_port_power_frac` of the total drive power (proposed 1 %). Weaker ports still show their Γ/VSWR, greyed and labelled "low drive". η_scan is the headline power-weighted figure. "Scan-blindness risk" is reserved for the sweep (WP8): \|Γₙ\| → 1 or an η_scan dip at a specific scan angle. |

## 1. Findings that shape the plan

1. **Reference dataset: `data/irregular_4_on_beast/`** (added 2026-12-11). It holds 11 `.ffs`
   files (`[1]…[4]`, `[24]…[30]`, f = 2.4 GHz) and `wifi_irregular_array_4_spacing_test.s11p`
   (11 ports, 1001 points). This is the development and validation dataset. Checked with a quick
   Python script:
   - **Port mapping:** the CST comment line `! … | Ports: 1, 2, 3, 4, 24, …, 30` lists the CST
     port numbers in file order, and they match the `.ffs` bracket indices exactly. The
     numbering is **not contiguous**, so mapping by position (k ↔ port k) would be wrong.
   - **Units: the header says `# GHz` again, but the values are 300–3000**, so they are really
     MHz. This is the second customer file with the same mislabel, so it is systematic in their
     CST export. The D3 override key will be needed for every file from this chain.
   - **Layout:** standard Touchstone v1 N-port. Each matrix row starts on a new line and wraps at
     4 complex pairs, so lines have 9, 8 or 6 fields. A token-stream parser (read all numbers,
     chunk by 1 + 2N²) handles this.
   - **Physics sanity at 2.4 GHz:** reciprocal (max|S − Sᵀ| = 5·10⁻⁴), passive (σ_max = 0.19),
     |Sₙₙ| −21…−23 dB. Ports 1–4 are a coupled cluster (≈ −22.5 dB to neighbours). Ports 24–30
     are nearly isolated (−44…−59 dB).
   - **Consistency against `.ffs`:** Accepted/Stimulated matches 1 − |Sₙₙ|² **exactly
     (0.000 dB) for ports 24–30**. **Ports 1–4 are 0.025–0.05 dB lower** (0.6–1.1 % of power).
     That is small but real, so either those four ports differ (port type, lumped loss) or their
     `.ffs` came from a slightly different run. **Ask the customer.** The WP4 warning threshold is
     set so that this level is reported as "minor" rather than hidden.
   - **Expected size of the effect:** uniform weights give VSWR_max 1.23 and η_scan = 0.994
     (−0.03 dB). **No weight vector can do worse than η_scan = 0.9645 (−0.16 dB)**, since
     1 − σ_max². With equal amplitudes and any phases, the worst |Γₙ| is −11.9 dB (VSWR 1.68,
     port 3). So on this array the effective-gain toggle moves readouts by at most ~0.16 dB plus
     the η_rad term (≈ −0.03 dB), and the blindness flag at VSWR 3 cannot trip at 2.4 GHz. The
     customer should be told this up front, so that small numbers aren't read as a bug. Over
     2.35–2.55 GHz, σ_max reaches 0.56, so the effects are much larger off-centre. That matters
     only if a frequency selector is added later (not in scope).
2. **The old `data/irregular_array_4/s_paramters.snp` is superseded.** It is a 2-port subset
   (ports 1–2 of the same CST model, with identical values at 300 MHz) next to 8 patterns from a
   different run. It stays as a negative test case for D2 (port-count mismatch).
3. **The element patterns are *embedded* patterns** (all other ports terminated in Z₀). So the
   superposition Σ wₙEₙ **already includes mutual coupling in the pattern shape**. For a fixed
   weight vector, scan mismatch changes only the *absolute level* (one scalar, η_scan), not the
   shape. In practice the "effective pattern" toggle moves every absolute-gain readout by
   10·log₁₀(η_scan·η_rad) dB, and normalized-to-peak views don't change. This must be explained to
   the customer, both in the equations document and in a tooltip.
4. **The customer guide has errors.** The full errata, with locations, proofs, numbers and
   sources, is in **Appendix B**. Four affect the implementation: E1 (the §E denominator),
   E2 (what η_total means), E3 (§C with unexcited ports) and E4 (the §D VSWR rule). The tool
   implements the corrected forms, and WP10 explains every correction to the customer.
   *(This replaces this plan's earlier wording "lossless reciprocal divider". A divider that is
   matched at all ports and reciprocal cannot be lossless; see E2.)*
5. **Γ_active,n is undefined when wₙ = 0** (Solo mode, switched-off elements). Such ports show
   "off" (with |bₙ| = |(Sw)ₙ| shown instead), and they are excluded from the flag (D9).
   Confirmed on data: the old 2-port file's second pair equals S₂₁ of the 11-port file, which
   proves the 2-port column order is S₁₁ S₂₁ S₁₂ S₂₂ (Finding 7).
6. The tuner's dBi readouts today are **directivity** (normalized by integrated radiated power,
   `recompute_and_redraw` → `compute_directivity_dbi_grid`). So mismatch and ohmic loss are
   invisible to it, which is why the toggle is needed.
7. Touchstone trap: in a **2-port** file the column order is S₁₁ S₂₁ S₁₂ S₂₂, not row-major.
   For N ≥ 3 it is row-major and wraps at 4 complex pairs per line. The file extension may be
   the literal `.snp`, so N is inferred from the record length, not from the extension.

## 2. Work packages

Hard rule 3 applies: **WP3 and WP4 (parsers) are validated on their own** (shapes, sample
values, printed against the raw file) before any GUI work starts.

### WP1 — Normalization buttons (customer item 1)
- Two buttons in the Element Weights panel header: **"Norm Σ|w|²=1"** and **"Norm max|w|=1"**.
- Each one rescales `obj.weights_complex` once (amplitudes only, phases unchanged), refreshes
  the fields and sliders, and calls `recompute_and_redraw`. The pattern and directivity don't
  change, because the optimizer and display already normalize internally; only the numbers do.
- Slider limits: if a rescaled amplitude exceeds `AMP_SLIDER_MAX` (power norm of a sparse
  vector can give values > 1), clamp the *slider* only, never the value. This reuses the
  existing "unbounded amplitude" logic.
- Reuse `power_normalize_weights.m`. Add a new `max_normalize_weights.m` (with a guard for an
  all-zero vector: raise an error rather than return NaN).

### WP2 — dB / linear amplitude toggle (customer item 2)
- A toggle button **"Amp: lin ⇄ dB"** in the same header. It is display and entry only; the
  stored weights stay linear.
- dB = 20·log₁₀(aₙ). Amplitude 0 shows as `off` (−Inf). An entry ≤ the `AMP_DB_FLOOR` UI
  constant (proposed −60 dB) sets aₙ = 0.
- In dB mode the slider range is `[AMP_DB_FLOOR_SLIDER, 20·log₁₀(AMP_SLIDER_MAX)]`, so the
  slider maps through dB.
- CSV save/load stays linear always (unambiguous), and the CSV header says so.
- Field validation: the numeric `uieditfield` can't show "off", so switch the amplitude
  fields to text fields with parse and validate (R2020a-safe).

### WP3 — `.ffs` loader in matlab_utils (D8)
- New `load_ffs_patterns.m`, ported from `MATLAB/antijam_clear/load_ffs_array.m`: Ludwig-3
  Copol/Cross, Theta/Phi, and total. It returns the same stacks as the `.txt` path, plus
  per-element `power_w = [radiated, accepted, stimulated]` and `freq_hz`.
- `load_element_patterns.m` dispatches on folder content: `.txt` → existing parser,
  `.ffs` → new parser, both present → error listing them. This **changes an existing
  matlab_utils file**, so the change goes into `antijam_milestone_plan.md` first, per CLAUDE.md.
- Elements are sorted by the `.ffs` bracket index (`[1]…[4]`, `[24]…[30]`), and the CST port
  number is kept per element (`cst_port`), because numbering may be non-contiguous. The weights
  panel shows "UI index (CST port)". The Touchstone mapping is in WP4.
- Validation gate: print grid sizes, power triplets, a few E values; compare with the
  `antijam_clear` loader on `irregular_4_on_beast` (must match bit-for-bit).

### WP4 — Touchstone reader + S-parameter detection (customer item 3, precondition)
- New `read_touchstone.m`: Touchstone v1, option line `# <unit> S <RI|MA|DB> R <Z0>`.
  It handles `!` comments, N from the extension digits (`.s11p`) or, for a literal `.snp`, from
  the record length (2-port ordering special case), and line wrapping for N ≥ 3 via a token
  stream. Version-2 keyword files (`[Version]`) raise "not supported yet".
  Returns `f_hz (F×1)`, `S (N×N×F)` complex, `z0`, and `port_ids` (N×1).
- Port mapping: if the CST comment `! … | Ports: a, b, …` is present, `port_ids` comes from it,
  and it must equal the set of `.ffs` bracket indices; S is then reordered to the element order.
  Otherwise `port_ids = 1…N`, accepted only when the `.ffs` indices are exactly 1…N; any other
  case raises an error that names both lists. The reference case is `irregular_4_on_beast`,
  where the ports are 1–4 and 24–30.
- Detection: when a data folder is loaded, glob `*.s*p` (case-insensitive; `.snp` literal
  accepted). 0 files → S-parameter UI hidden. More than 1 file → error listing them. Exactly 1 →
  parse it.
- Checks, each a descriptive error that disables the S-parameter UI and leaves the tuner usable:
  port count == element count (D2); pattern frequency inside the S band in header units, else
  the `freq_unit_override` message (D3); non-50 Ω Z₀ shown in the panel.
- `S(f₀)` at the pattern frequency: linear interpolation in Re/Im between the two bracketing
  samples (2400 MHz lies between 2397.9 and 2400.6 in the sample file). The bracketing
  spacing is shown in the panel.
- Consistency warning (not an error): for each element, compare Accepted/Stimulated from the
  `.ffs` header with 1 − |Sₙₙ(f₀)|². Show the result per element in the S-parameter tab.
  Above 0.01 dB it is marked "minor mismatch" (ports 1–4 of the reference set, 0.025–0.05 dB).
  Above 0.5 dB a warning reads "S-parameters and patterns may come from different models". Both
  limits are config keys.
- New config section `sparams:` in `matlab_config.yaml`. It is required only when an `.sNp` is
  present; a missing key raises an error that names it (hard rule 4):
  `freq_unit_override` (null or Hz|kHz|MHz|GHz; `MHz` in the shipped config for the customer's
  files), `vswr_flag_threshold` (3.0 in the shipped file), `flag_min_port_power_frac` (0.01, D9),
  `consistency_minor_db` / `consistency_warn_db` (0.01 / 0.5), `sweep_theta_max_deg`,
  `sweep_theta_step_deg`, `sweep_phi_step_deg`.
- Validation gate: print N, F, f range, Z₀, S(f₀) next to the raw lines; round-trip
  test on a synthetic 3-port and 8-port file written by the test itself.

### WP5 — Scan-parameter math core (customer items 3b/3c)
Pure functions with no GUI, so they are unit-testable and later reusable by the optimizer:
- `scan_active_reflection.m`: `b = S*w`; Γₙ = bₙ/wₙ for wₙ ≠ 0, NaN otherwise.
- `scan_metrics.m`: returns a struct with Γₙ, Z_active,n = Z₀(1+Γₙ)/(1−Γₙ), VSWRₙ,
  η_scan = 1 − ‖Sw‖²/‖w‖² (E3), the per-port drive-power share |wₙ|²/‖w‖², the D9 flag
  (|Γₙ| ≥ Γ_th on ports above the power-share floor), Γ_total = wᵀSw / wᴴw (E1), Z_total,
  η_total labelled "common-port match" plus the divider-dissipated fraction
  ‖Sw‖²/‖w‖² − |Γ_total|² (E2), and η_rad = Σ η_rad,n·Pacc,n / Σ Pacc,n
  (accepted-power-weighted, `.ffs` only).
- Edge cases: |Γₙ| = 1 gives Z → ∞ and VSWR → ∞ ("total reflection"). For |Γₙ| > 1, VSWR is
  reported as "reverse power flow" and never as the negative number the formula gives (E4).
  wᴴw = 0 raises an error. Phases go through `deg2rad` before `exp` (E6).
- Tests in `MATLAB/tests/`: the guide's 4×1 example, run with a hand-built S and checked
  against the expanded formulas in §4 of the guide; identity checks (S = 0 → η = 1, Γ = 0;
  reciprocity Sᵀ = S); the equivalence of the robust and guide η_scan forms when all wₙ ≠ 0;
  **errata regressions**: Wᵀ W = 0 for the guide's own weights (E1); the beast ports 1–4 numbers
  in Appendix B for E1–E4, reproduced to 4 digits; Cauchy–Schwarz η_total ≥ η_scan on random w (E2);
  and the exact check from Finding 3: with `.ffs` patterns referenced to stimulated power,
  |Σ wₙEₙ|²/(‖w‖²·P_stim)-based realized gain must equal D·η_scan·η_rad. This runs on
  `irregular_4_on_beast`. The expected residual is at the ports 1–4 mismatch level (≤ 0.05 dB),
  and the test tolerance is set from that.

### WP6 — S-parameter panel (customer item 3a)
New right-panel tab **"S-Parameters"**, shown only when the `.sNp` loaded cleanly:
- Element dropdown. Top axes: |Sₙₘ| (dB) vs frequency for all m. Sₙₙ is bold, coupling
  traces are thin, a legend is shown, and a vertical marker sits at f₀.
- Bottom axes: phase of the same traces (selectable), plus a small **N×N |S(f₀)| dB heatmap**
  of the whole coupling matrix with the chosen row highlighted.
- A readout row at f₀ for the chosen element: |Sₙₙ| dB, passive VSWR, and the strongest
  coupled neighbour.
- (Optional, not in the estimate: a hand-drawn Smith-chart grid, since `smithplot` needs RF Toolbox.)

### WP7 — Scan-parameter viewer, current weights (customer items 3b, 3c.1–4)
New tab **"Scan Parameters"**, updated from `recompute_and_redraw`, so it is live with the
sliders:
- A per-element table: wₙ (amp, phase), drive-power share, |Γₙ| (dB and lin), ∠Γₙ,
  Z_active,n (R + jX Ω), and VSWRₙ. Rows above Γ_th are highlighted red. "Low drive" rows are
  greyed and "reverse power" rows marked (D9). Off ports show "off" and |bₙ|.
- A summary block: η_scan (% and dB), η_rad, effective-gain offset (dB), worst |Γₙ| / VSWR
  among the flagged ports, a **mismatch flag** (green/amber/red per D9), and editable
  VSWR-threshold and power-floor fields initialized from config.
- A "Corporate-feed view" sub-block (guide §E, corrected): Γ_total, Z_total, the common-port
  match 1 − |Γ_total|², and the divider-dissipated fraction. A ⓘ tooltip cites E1/E2.
- An "Export scan report (CSV)" button: per-element table + summary at f₀.

### WP8 — Steering sweep for scan-blindness assessment (D4, customer item 3c.4)
- In the Scan Parameters tab, a "Run scan sweep" button. Over a (θ₀, φ₀) grid from config,
  the weights are wₙ = aₙ·e^{jψₙ(θ₀,φ₀)}, with the **current amplitude taper** and the
  phase from `data_driven_steering_vector` (correct for irregular, CST-referenced arrays).
  For each grid point, `scan_metrics` is evaluated.
- Plots: a VSWR_max(θ₀, φ₀) map with the threshold contour (blindness region) and a marker at
  the current beam direction; η_scan vs θ₀ on selected φ₀ cuts; and |Γₙ| vs θ₀ for the
  element chosen in WP6.
- A summary: worst scan angle, minimum η_scan, and the fraction of the scan volume above the
  threshold. Cost: one 8×8 mat-vec per grid point, which is trivial (≈ 32k points in milliseconds).
- Caveat text: this is a finite-array, single-frequency assessment. Blindness appears as
  |Γₙ| → 1 and an η_scan dip, not as a surface-wave mode solution.

### WP9 — "Effective pattern / gain" toggle across all panels (customer item 3b)
- A toolbar toggle **"Show: Directivity ⇄ Effective gain"**. It is enabled only with valid
  S-parameters; η_rad is applied only with `.ffs` input, and otherwise the label says
  "scan-mismatch only".
- In effective mode, every absolute readout is offset by 10·log₁₀(η_scan·η_rad): the heatmap
  in "absolute" mode, the colorbar label ("dBi, effective"), the hover readout, the metrics peak,
  the inline directive gain labels, and saved plots/exports. Normalized-to-peak mode is unchanged
  by construction, and a tooltip says why (Finding 3).
- **The optimizer is not touched**: `on_run_optimization` / `build_cost_function` keep using
  directivity. After an optimization the toggle simply re-evaluates the new weights.

### WP10 — Equations document for the customer (customer item 3b)
`docs/Optimizer/scan_parameters_equations.md`, plus a PDF/HTML export. It contains: the
notation and conventions (e^{jωt}, Z₀ from the file, port ↔ element mapping); all equations
used (Γₙ, Zₙ, VSWRₙ, η_scan in both forms, η_rad, effective gain, corrected Γ_total/Z_total/η_total);
why the embedded-pattern pattern shape is unchanged (Finding 3); the corrections to the
guide (Appendix B, E1–E8, with the sources); the steering-sweep definition; the guide's 4×1 worked
example reproduced numerically; the data-export requirements (full N-port, correct units, same
CST model as the patterns); and the stated limitations.

### WP11 — Integration, R2020a check, exe, docs
- Run the R2020a compatibility checks on all new code (see the memory note on the verify harness).
- Add tests to `MATLAB/tests/test_scripts.m` and run the full suite.
- Rebuild `OptimizerApp.exe`. `irregular_4_on_beast` is 65 MB, so the exe keeps bundling only
  `data/Dipole`, and the customer loads the folder with "Load Data Folder…". The tests use the
  repo copy.
- Update `docs/HOW_TO_USE.md`, `MATLAB/exe/README.md`, the `docs/notes.md` session log, and the
  `antijam_milestone_plan.md` note on matlab_utils changes.

## 3. Order and dependencies

```
WP1, WP2 (independent, ship first: quick customer win)
WP3 ─┐
WP4 ─┴─> WP5 ─> WP7 ─> WP8
          │      └──> WP9
          └─> WP6
WP10 written alongside WP5 (equations are fixed by then); WP11 last.
```
Data dependency: **resolved** by `data/irregular_4_on_beast/` (11 ports matching 11 `.ffs`
files, from the same model). Still open with the customer: (a) fixing the `GHz` label in their
export, otherwise the override key stays in every config; (b) why ports 1–4 differ by
0.025–0.05 dB between `.s11p` and `.ffs`.

## 4. Effort estimate

| WP | Content | Dev-days |
|---|---|---|
| WP1 | Normalization buttons | 0.5 |
| WP2 | dB/linear toggle (text fields, slider mapping, off state) | 1 |
| WP3 | `.ffs` loader + dispatch + validation | 1–1.5 |
| WP4 | Touchstone reader, detection, checks, config, interpolation | 1.5–2 |
| WP5 | Scan math core + unit tests | 1 |
| WP6 | S-parameter tab | 1–1.5 |
| WP7 | Scan-parameter tab (live table, summary, flag, export) | 1.5 |
| WP8 | Steering sweep + plots | 1.5–2 |
| WP9 | Effective-gain toggle across panels | 1 |
| WP10 | Customer equations document | 1–1.5 |
| WP11 | R2020a check, tests, exe rebuild, docs | 1–1.5 |
| | **Total** | **≈ 12–15 dev-days (≈ 3 weeks for one engineer)** |

With Claude doing the implementation in reviewed sessions, expect roughly **5–7 working days
of calendar time**. Most of that is your review and GUI checks in the running app, which can't
be automated. Add the wait for the customer's 8-port export before final sign-off. WP1 + WP2
alone can ship in 1–2 days.

**Main risks:** GUI layout in the fixed-pixel weights panel (WP2's text fields, and two more
buttons in a crowded header), R2020a UI gaps (checked in WP11), and data provenance. If S and
the patterns come from different CST runs, the effective-gain numbers are internally
inconsistent, and the WP4 warning is the only guard.

---

## Appendix A (not part of the plan): including scan mismatch in the optimization itself

Asked for as an assessment only. **Difficulty: low to moderate**, depending on what "include"
means.

1. **Optimize realized gain instead of directivity — easy (≈ 1–2 days).** With embedded
   patterns referenced to stimulated power, realized gain toward a direction is
   |eᵀ(θ,φ)·w|² / (wᴴw), up to a constant. This is *simpler* than today's directivity (no
   spherical integral), smooth, and has a closed-form gradient. Equivalently, multiply the
   current objective by η_scan(w) = 1 − wᴴSᴴSw / wᴴw, a Rayleigh quotient with an analytic
   gradient. It is a cost-function swap behind a config flag. Null directives are unaffected
   (Finding 3), so the effect is a gain-level trade-off: the optimizer would prefer weightings
   that reflect less power.
2. **Limit per-port VSWR during optimization — moderate (≈ 3–5 days including tuning).**
   |Γₙ| ≤ Γ_max becomes |(Sw)ₙ|² − Γ_max²|wₙ|² ≤ 0, written multiplied out to avoid dividing
   by wₙ. These are N smooth nonconvex quadratic inequality constraints. `fmincon`, already used
   by `run_optimizer.m`, takes them directly as `nonlcon` with gradients. The effort goes into
   feasibility (deep nulls plus tight VSWR can conflict), multi-start behaviour, and
   reporting which constraint is active.
3. **What makes it hard — anything beyond a single frequency or an ideal source.** The S-matrix
   varies across the band while the patterns are single-frequency, so a robust wideband
   treatment needs patterns at several frequencies and a min-over-band objective. Non-ideal
   transmit sources that re-reflect (a = (I − Γ_s S)⁻¹ w) are still linear and easy *if* Γ_s is
   known, but that requires PA/source data the customer doesn't have yet. These are the
   multi-week items.

Recommendation, if the customer asks next: item 1 as an opt-in checkbox ("optimize realized
gain"), then item 2 as an optional VSWR cap. Both reuse the WP5 functions unchanged.

---

## Appendix B — Errata to the customer's "Phased Array Scan Impedance: Developer Guide"

Locations refer to the PDF in `docs/Optimizer/` (3 pages). Numbers marked *beast* use
`data/irregular_4_on_beast` at 2.4 GHz, ports 1–4 (the coupled cluster). They were produced by a
throwaway check script and will become the WP5 regression tests.

**Correct as written:** §2.A Γ_active,n = Σₘ Sₙₘwₘ / wₙ (for wₙ ≠ 0), §2.B Z_active,n, and the
§2.D VSWR formula for |Γ| < 1. These match the standard active-reflection-coefficient
definition [P94] with S defined on power waves [K65], [PZ §4.3].

**Unstated assumption, A0, applies to everything.** wₙ must be the *incident* wave at the
reference plane of the S-matrix, delivered by sources matched to Z₀. If the transmit sources are
not matched (source reflection Γ_s), the true incident waves are a = (I − Γ_s S)⁻¹ w, not w.

### E1 — §2.E (p. 2, top) and its expansion in §4 (p. 3): wrong denominator in Γ_total
- **Guide:** Γ_total = WᵀSW / **WᵀW** = ΣΣ wₙSₙₘwₘ / **Σ wₙ²**.
- **Correct:** Γ_total = WᵀSW / **WᴴW** = ΣΣ wₙSₙₘwₘ / **Σ |wₙ|²**. The numerator's plain
  transpose is right; the denominator is not.
- **Derivation.** Model the corporate feed as a divider with common port 0, matched at all ports,
  with outputs isolated from one another, and reciprocal. Then S₀ₙ = Sₙ₀ = tₙ (reciprocity,
  S = Sᵀ [PZ §4.3]), and Σ|tₙ|² = 1 (all power entering a matched port 0 leaves the outputs).
  A wave a₀ produces incident waves a = t·a₀ at the antennas. They reflect as b = S·a, and the
  divider carries back to port 0 b₀ = Σ tₙbₙ = a₀·tᵀSt. So Γ_total = tᵀSt. Writing the
  weights as w = c·t gives t = w/‖w‖, so Γ_total = wᵀSw / ‖w‖² = wᵀSw / wᴴw. The guide's Σwₙ²
  is a complex number that equals ‖w‖² only for real weights.
- **Evidence from the guide's own example (§4).** w = [1, e^{−j45°}, e^{−j90°}, e^{−j135°}] gives
  Σwₙ² = 1 + (−j) + (−1) + (+j) = **0**, so Γ_total is a division by zero for the very
  example the guide uses. *Beast:* the corrected value is |Γ_total| = 0.028 (−31.2 dB). With a
  44° phase step the guide's form gives |Γ_total| = **1.14**, which is impossible: a passive
  network cannot reflect more power than it receives (|Γ| ≤ 1).

### E2 — §2.E (p. 2) and §4 (p. 3): η_total = 1 − |Γ_total|² is not the array's efficiency
- 1 − |Γ_total|² is the **match at the common port**: the fraction of power that doesn't return
  to the source. It is not the fraction accepted by the antennas.
- A divider that is matched at all ports and reciprocal **cannot be lossless** [PZ Ch. 7]. The
  Wilkinson divider meets the first two conditions by adding an isolation resistor, which
  absorbs all odd-mode power [PZ §7.3], [UT23], [WK].
- **Power budget**, per unit incident power at port 0:
  returned to the source = |tᵀSt|²; absorbed in the divider = ‖St‖² − |tᵀSt|²;
  accepted by the array = 1 − ‖St‖² = η_scan. The absorbed fraction is ≥ 0 by
  Cauchy–Schwarz (|tᵀSt| ≤ ‖t‖‖St‖), so **η_total ≥ η_scan always**, and the guide's η_total
  overstates efficiency.
- *Beast, guide weights:* η_total = 0.99924, while η_scan = 0.99539. The 0.39 % difference is
  heat in the divider.
- **Fix:** show 1 − |Γ_total|² labelled "common-port match", show the divider-absorbed fraction,
  and use η_scan (§C, corrected per E3) as the efficiency.

### E3 — §2.C (p. 1) and its expansion (p. 3): η_scan drops power coupled into unexcited ports
- **Guide:** η_scan = Σ aₙ²(1 − |Γₙ|²) / Σ aₙ².
- When wₙ ≠ 0, aₙ²|Γₙ|² = |bₙ|², so the formula equals 1 − Σ|bₙ|² / Σ|wₙ|². When wₙ = 0
  (element off), Γₙ is undefined. The term "aₙ²·(…)" is then taken as 0, which **drops |bₙ|²**:
  power coupled into that port's matched load, which is lost to radiation.
- **Correct for all w:** η_scan = 1 − ‖Sw‖² / ‖w‖² = 1 − wᴴSᴴSw / wᴴw. This follows from the
  net power into port n being |aₙ|² − |bₙ|² for power-wave S-parameters [K65], [PZ §4.3].
- *Beast, w = [1, 1, 0, 1]:* the guide gives 0.99698; the correct value is **0.99002**. The guide
  hides 0.70 % of the input power (0.03 dB here). It grows with coupling, and the tool's Solo and
  nulling modes switch elements off routinely.

### E4 — §2.D (p. 1): the VSWR > 3 rule can miss the worst port, and can raise false alarms
- **Silent miss.** In an array, |Γ_active,n| **can exceed 1**: bₙ contains the coupled terms
  Σ_{m≠n} Sₙₘwₘ, which don't scale with wₙ, so |bₙ| > |wₙ| is possible. The port then delivers
  net power *out* (reverse power flow). The guide's (1 + |Γ|)/(1 − |Γ|) is then **negative**,
  so "VSWR_max > 3" is false and the port with the worst condition goes unflagged.
  *Beast, w = [1, 1, 0.1, 1]:* |Γ₃| = 1.385, and the formula gives **−6.2**, so no flag.
- **False alarm.** A weakly driven port has a huge |Γₙ| even though almost no power is involved.
  *Beast, w = [1, 1, 0.03, 1]:* |Γ₃| = 4.76, yet port 3 carries 0.03 % of the drive power and
  η_scan = 0.990. Amplitude tapers and null-steering weights, which this tool produces, trigger
  this routinely.
- **Fix:** see D9. Compare |Γₙ| against Γ_th, handle |Γₙ| ≥ 1 explicitly, apply the test only
  above a drive-power floor, and lead with the power-weighted η_scan.

### E5 — §2.D (p. 1): VSWR > 3 is a mismatch criterion, not scan blindness
- Scan blindness is the condition where, at a specific scan angle, |Γ_active| → 1 and the
  active element pattern drops to a null. In printed arrays it comes from coupling between a
  Floquet mode and a substrate surface wave [PS84]. For infinite arrays, the active element
  gain is proportional to 1 − |Γ(θ)|² [P94], so blindness is a *dip vs scan angle*, not a fixed
  VSWR level.
- Assessing it needs a sweep over scan angle (WP8), looking for |Γₙ| → 1 and η_scan dips. A
  single weight vector compared with VSWR 3 measures only mismatch. In a small finite array,
  such as the 11 elements here, a true blindness shows up only as a smoothed dip.

### E6 — §1 (p. 1): phase "in degrees" inside e^{jφ}
- e^{jφ} needs φ in radians, so φ_rad = φ_deg·π/180. A literal `exp(1j*phi_deg)` turns the
  guide's −45° into 0.525 − 0.851j instead of 0.707 − 0.707j. This is notation, but it is easy
  to implement wrongly.

### E7 — §4 (p. 2): the example's steering claim implies an unstated spacing of λ/4
- Steering a ULA to θ₀ needs the progressive phase −k·d·sin θ₀ [BAL Ch. 6]. A −45° step at 30°
  means k·d·0.5 = 45°, so **d = λ/4**. At the usual d = λ/2, the step would be −90°. The example
  is self-consistent only with an unstated λ/4 spacing.

### E8 — §3 (p. 2): embedded element patterns are called "optional", but how they are normalized decides the effective gain
- Embedded (active) element patterns already contain mutual coupling [H64], [P94]. If they are
  normalized to **incident (stimulated) power**, |Σ wₙEₙ|² / ‖w‖² is already the *realized gain
  including scan mismatch* [P94], [P03]. Multiplying it by η_scan again counts the loss twice.
  The tuner shows directivity, normalized to *radiated* power, so D·η_scan·η_rad is correct for
  it (D6). WP5 checks the two routes against each other.

### Sources
- **[PZ]** D. M. Pozar, *Microwave Engineering*, 4th ed., Wiley, 2012. §4.3 The Scattering
  Matrix (wave definitions, reciprocity S = Sᵀ, power); Ch. 7, Power Dividers (a reciprocal
  three-port matched at all ports cannot be lossless); §7.3 The Wilkinson Power Divider
  (pp. 318–323 per [KU723]). The guide itself cites the 2011 printing.
- **[K65]** K. Kurokawa, "Power Waves and the Scattering Matrix," *IEEE Trans. MTT*, vol. 13,
  no. 2, pp. 194–202, Mar. 1965, doi:10.1109/TMTT.1965.1125964.
- **[P94]** D. M. Pozar, "The Active Element Pattern," *IEEE Trans. AP*, vol. 42, no. 8,
  pp. 1176–1178, Aug. 1994, doi:10.1109/8.310010.
- **[P03]** D. M. Pozar, "A Relation Between the Active Input Impedance and the Active Element
  Pattern of a Phased Array," *IEEE Trans. AP*, vol. 51, no. 9, pp. 2486–2489, Sep. 2003,
  doi:10.1109/TAP.2003.816302.
- **[H64]** P. W. Hannan, "The Element-Gain Paradox for a Phased-Array Antenna," *IEEE Trans. AP*,
  vol. 12, no. 4, pp. 423–433, Jul. 1964, doi:10.1109/TAP.1964.1138237.
- **[PS84]** D. M. Pozar, D. H. Schaubert, "Scan Blindness in Infinite Phased Arrays of Printed
  Dipoles," *IEEE Trans. AP*, vol. 32, no. 6, pp. 602–610, Jun. 1984.
- **[BAL]** C. A. Balanis, *Antenna Theory: Analysis and Design*, 4th ed., Wiley, 2016, Ch. 6
  (linear arrays, progressive phase).
- **[KU723]** J. Stiles, Univ. of Kansas EECS 723 handout, "Section 7.3 The Wilkinson Power
  Divider": https://www.ittc.ku.edu/~jstiles/723/handouts/section_7_3_The_Wilkinson_Power_Divider_package.pdf
- **[UT23]** C. Furse, Univ. of Utah ECE 5320 Lecture 23 (Wilkinson even/odd-mode analysis;
  odd-mode power is dissipated in the resistor): https://my.ece.utah.edu/~cfurse/ece5320/lecture/L23/L23.pdf
- **[WK]** "Wilkinson power divider," Wikipedia (a divider cannot be matched, reciprocal and
  lossless at once): https://en.wikipedia.org/wiki/Wilkinson_power_divider
- E1, E3, E4, E6 and E7 are also proved directly above from the definitions, so they don't
  depend on any one source.
