# ManualWeightsTuner S-parameter work — implementation log

A running record of what was changed, how each change was tested, and what was learned along
the way. The plan of record is [`tuner_sparams_plan.md`](tuner_sparams_plan.md), approved
2026-12-11. Each stage ends in one commit on branch `tuner-sparams`, so any stage can be
reverted on its own (`git revert <hash>`).

| Stage | Plan WP | Commit | Status |
|---|---|---|---|
| 0 | Set-up (branch, this log, plan, reference data) | `04960bf` | done |
| 1 | WP1 normalization buttons, WP2 dB/linear toggle | `f8f0527` | done |
| 2 | WP3 `.ffs` loader | `fed2137` | done |
| 3 | WP4 Touchstone reader, S-parameter detection and checks | `439e123` | done |
| 4 | WP5 scan-parameter math core | `5dcfc0b` | done |
| 5 | WP6 S-Parameters tab | `49af954` | done |
| 6 | WP7 Scan Parameters tab, WP9 effective-gain toggle | `5bbfdb3` | done |
| 7 | WP8 steering sweep | `096fdf9` | done |
| 8a | WP10 equations document (md/html/pdf) | `720769f` | done |
| 8b | WP11 R2020a check, exe rebuild, user docs | `029f3af` | done |
| 9 | Round 2 (user feedback): tabs beside the pattern, matrix frequency slider, matrix hover, fixed axis limits | `1ab6366` | done |
| 10 | Round 2: equations in LaTeX (md, html, pdf) | `9b52402` | done |
| 11 | Round 2: customer data bundled in the exe and default; exe rebuild; R2020a | `7fb4377` | done |
| 12 | Round 3: compact scrollable S-param controls, compact scan table, colorbar unit on top, phase plot width | `d3c6c53` | done |
| 13 | Round 3: second customer array bundled in the exe; exe rebuild; R2020a | `34cdc33` | done |
| 14 | Delivery: exe rebuilt on the rooted-gain parser, portable launcher, packaging script | `1f3f685` | done |
| 15 | App icon (beam over array): window icon, exe file icon, assets folder | `55545d4` | done |

---

## Stage 0 — set-up (2026-12-11)

- Branch `tuner-sparams` created from `antijam-clear` @ `f70befa`. `ManualWeightsTuner.m` and
  `load_element_patterns.m` are identical to `main`, so the branch can be merged into either.
- Uncommitted work that was already in the tree (anti-jam OFDM files, the earlier parts of
  `docs/notes.md`) is **left out** of every commit on this branch. Only the files listed
  under each stage are staged.
- Reference data committed: `data/irregular_4_on_beast/` (11 `.ffs` + `.s11p`, same CST
  model) and `data/irregular_array_4/s_paramters.snp` (2-port; a negative test for the
  port-count check).

## Stage 1 — WP1 normalization buttons + WP2 dB/linear toggle

**What changed**
- `MATLAB/matlab_utils/ManualWeightsTuner.m`
  - The Element Weights panel now has a control bar above the scrolling rows:
    "Rescale amplitudes: [Σ|w|² = 1] [max|w| = 1] | [Amplitude: linear ⇄ dB]".
    The panel's grid row grew by 30 px to fit it.
  - The rescale buttons are one-shot (D1). They divide every weight by a positive real
    scalar, so phases and the pattern stay the same, and report the achieved sum or max in
    the status bar. All-zero weights give a status message, not an error.
  - The dB toggle is display and entry only; the weights stay linear. dB = 20·log10|w|.
    0 is shown as `-Inf`, and an entry ≤ −60 dB (`AMP_DB_FLOOR`) switches the element off.
    In dB mode the slider spans −40 … +6.02 dB (|w| 0.01 … 2). The amplitude column
    header switches between "Amplitude" and "Amp (dB)".
  - New hidden method `test_access()`. It is not part of the UI; it lets the headless tests
    drive the real callbacks.
- New `MATLAB/matlab_utils/max_normalize_weights.m` (errors on an all-zero vector).
- New `MATLAB/tests/test_manual_tuner.m`: 9 tests that build the real UI and drive its callbacks.

**Deviation from the plan.** WP2 planned to switch the amplitude fields to text fields so
"off" could be shown. I kept the numeric fields instead, with no `Limits`, and show `-Inf`
for off. A numeric field accepts and displays `-Inf` natively, so text parsing (a source of
bugs) isn't needed. Negative linear entries are clamped to 0 by the callback, which then
re-renders the field.

**Bug found and fixed on the way (pre-existing).** Setting an amplitude to 0 and back lost
the element's phase. The amplitude callbacks rebuilt the weight from `angle(w)`, and
`angle(0) = 0`. The phase field is now the phase source, and `sync_entries_to_weights`
leaves the phase field alone for zero weights. Covered by `test_phase_survives_off_and_on`.
This matters more now that dB entry makes "off" a one-keystroke action.

**Insight.** The plan worried that power normalization could push amplitudes past the
slider's maximum. It can't: after Σ|w|² = 1, every |wₙ| ≤ 1 < `AMP_SLIDER_MAX` = 2. Only
values typed above 2 clamp the slider, which was already the case.

**Tests.** `test_manual_tuner.m`: 9/9 pass on R2026a (≈ 2 min; each test builds a uifigure)
  and 9/9 on **R2020a** (`D:\MATLAB2020a`, headless `-batch`).
- Normalization: Σ|w|² = 1 and max = 1 to 1e-12. Phases are unchanged, and the directivity
  grid is unchanged to 1e-9 dB. A second rescale is a no-op, and all-zero weights are handled.
- dB: values agree with 20·log10, −6 dB becomes |w| = 0.501, ≤ −60 dB and `-Inf` turn the
  element off, and +12 dB clamps the slider but keeps the weight. The slider maps through dB.
  Toggling never changes the weights.
- Testing pitfall: after editing a `.m` file from the shell, MATLAB's MCP session kept running
  the *old* copy. Run `rehash; clear functions` before re-running. The first "failures" were
  this, plus a test-side complex-vs-real comparison.

## Stage 2 — WP3 `.ffs` element patterns

**What changed**
- New `MATLAB/matlab_utils/parse_ffs_file.m`: the `.ffs` twin of `parse_cst_file`. It returns
  the same struct (grids, `E_abs`, `axial_ratio`, components), plus the radiated, accepted and
  stimulated powers and the frequency from the header.
- `MATLAB/matlab_utils/load_element_patterns.m` now dispatches on folder content: `.txt` →
  the unchanged original path, `.ffs` → the new parser. Every element gains `element_index`
  (the `[N]` in the filename, i.e. the CST port number), `file_format`, `frequency_hz` and the
  three `power_*_w` (NaN for `.txt`).
  - It refuses a folder holding both formats, a `.ffs` folder with a repeated `[N]`
    (`data/Sparse_sweep` holds 5 frequencies of the same 8 elements), and `.ffs` files at
    different frequencies.
  - The change is noted in `antijam_milestone_plan.md` §3, as `CLAUDE.md` requires for any
    `matlab_utils` change.
- `ManualWeightsTuner.m`
  - It keeps the element port numbers, format, frequency and powers for later stages.
  - Element labels now read `0 [1]` … `4 [24]` …: the 0-based UI/CSV index, then the CST port
    number in brackets. The index column widened from 40 to 52 px.

**Decision taken without asking (flag for review).** A `.ffs` file gives E_θ and E_φ. The
parser returns **Theta/Phi only**, not Ludwig-3 Copol/Cross.
- The tuner's "total" polarization sums |E|² over *all* components, so returning both pairs
  would double-count.
- Copol/Cross needs a reference axis choice: `antijam_clear` uses x. That is an assumption I
  didn't want to make silently.
- Consequence: with `.ffs` data, choose Theta, Phi or total. A config `polarization: "copol"`
  plus `.ffs` data fails with a clear `get_component:NotFound` that lists Theta and Phi.

**Validation (hard rule 3, parser first)**
- Raw-file check: element [1]'s first rows (θ = 0° and θ = 8° at φ = 0°) match the parsed
  values to the printed digits. The power block reads 0.4911918 / 0.4946783 / 0.5 W at 2.4 GHz.
- Bit-for-bit equal to `antijam_clear/load_ffs_array` for Theta and Phi on `irregular_4_on_beast`.
- The `.txt` path is unchanged: `test_cst_parser` (4/4) and `test_scripts` (3/3, including
  `run_optimization` and `manual_weights_render`) pass.
- `run_optimization` runs end-to-end on the `.ffs` folder (polarization Theta). It gives a peak
  of 19.77 dBi.

**Insight: the `.ffs` fields are peak amplitudes, and the power reference checks out.**
- ∫|E|²/(2η₀) dΩ over the 1° grid reproduces the header's radiated power to 0.25–0.7 %
  (elements [1], [24], [30]).
- Element directivity is ≈ 9.5–9.8 dBi. The 11-element uniform array reaches 19.86 dBi, close
  to 10·log10 11 + 9.6, so the 19.8 dBi seen in the tuner is physical, not a bug.
- The 0.25–0.7 % quadrature error sets the tolerance for the Stage 4 "two routes to realized
  gain" test.

**Tests.** `test_manual_tuner.m` gained 5 tests: raw values, folder load and ports,
`.txt` metadata, refusing sweep and mixed folders, and the tuner on the `.ffs` folder. All pass on R2026a.

## Stage 3 — WP4 Touchstone reader, detection and checks

**What changed**
- New `MATLAB/matlab_utils/read_touchstone.m`: a hand-written Touchstone 1.x reader (no RF
  Toolbox).
  - Formats RI/MA/DB, any N, and `!` comments, including after data.
  - N is inferred from the record length, so a literal `.snp` works. A record starts on a
    line with an odd number of values (frequency plus pairs).
  - It refuses an extension/N mismatch, Touchstone 2 keywords, Y/Z/H/G parameters,
    non-increasing frequencies, and a `Ports:` list of the wrong length.
  - The optional second argument overrides the header frequency unit.
- New `MATLAB/matlab_utils/load_array_sparams.m`. It finds the one `.s*p` file next to the
  patterns, validates the `sparams:` config section, and runs the D2 port-count check. It maps
  ports to elements (CST `Ports:` comment ↔ `[N]` filenames; S is reordered to element
  order), runs the D3 band check with the override hint, interpolates S(f₀) linearly in
  Re/Im, and runs the `.ffs` power-block consistency check (ok / minor / warn).
- `MATLAB/scripts/matlab_config.yaml`: new documented `sparams:` section, shipped with
  `freq_unit_override: "MHz"`, which the customer's exports need.
- `ManualWeightsTuner.m` loads the S-parameters at start. On any failed check, the features
  are disabled (not a crash): one warning alert, the status bar says "disabled", and the full
  reason is kept for the S-Parameters tab (stage 5).

**Validation (parser first)**
- Raw-file positions on the 11-port export: S₁₁ and S₁₂ (first line), S₁,₁₁ (row wrap,
  third line), S₂₁ and S₄,₄ — all exact.
- The old 2-port file equals S[1:2, 1:2] of the 11-port file. This proves the S₁₁ S₂₁ S₁₂ S₂₂
  order for N = 2 on real data.
- At 2.4 GHz (bracket 2397.9 / 2400.6 MHz) the loader reproduces the independent Python
  numbers: |S₁₁| = −23.04 dB, |S₃₃| = −21.30 dB, σ_max = 0.1884, and the consistency
  values. Ports 1–4 come out −0.025/−0.05/−0.05/−0.025 dB and ports 24–30 0.000, so the level
  is "minor".

**Tests**
- New `MATLAB/tests/test_sparams.m` (no GUI, ≈ 5 s), 7 tests.
  - Round-trip of synthetic files for N = 1, 2, 3, 5, 8 × RI/MA/DB, written in true
    Touchstone layout with wraps and trailing comments.
  - Literal `.snp` with a `Ports:` comment, plus the unit override.
  - Six reader error cases.
  - Customer-file raw values.
  - The loader on the customer folder, port reordering, and seven loader error cases.
- `test_manual_tuner.m` gained 2 tests: S-parameters load in the tuner, and a failed
  frequency check leaves the tuner working with the reason recorded. All pass on R2026a.

**Insight.** The frequency check is what makes the customer's mislabelled exports safe. With
the header trusted, 2.4 GHz falls outside "300–3000 GHz", so the tool stops and names the
override key, rather than silently reading S at the wrong frequency.

## Stage 4 — WP5 scan-parameter math core

**What changed**
- New `MATLAB/matlab_utils/scan_active_reflection.m`: b = S·w and Γₙ = bₙ/wₙ (NaN where
  wₙ = 0), plus an `is_off` mask.
- New `MATLAB/matlab_utils/scan_metrics.m`: everything the viewer needs for one weight set,
  in the corrected forms.
  - Γₙ, Zₙ and VSWRₙ. VSWR is NaN plus `reverse_power` for |Γ| > 1, never negative (E4).
  - η_scan = 1 − ‖Sw‖²/‖w‖² (E3), and the drive-power share per port.
  - The D9 flag: green, amber (only low-drive ports reach Γ_th) or red.
  - The corrected corporate-feed view: Γ_total = wᵀSw/wᴴw (E1), common-port match, and the
    divider-absorbed fraction (E2).
  - η_rad, weighted by the power each port accepts *now*, and the effective-gain offset
    10·log10(η_scan·η_rad).
- Pure functions with no GUI, ready to be reused if the optimizer ever takes scan mismatch
  into account (plan Appendix A).

**Tests** — `test_sparams.m` gained 5 tests, 12/12 in total.
- **The guide's 4×1 example**: the code equals the guide's expanded formulas for Γ₁ and Z₁,
  and the robust η_scan equals the guide's form when every wₙ ≠ 0. WᵀW is exactly 0 for the
  guide's weights, while the corrected Γ_total is finite and passive.
- **Identities**: S = 0 gives η = 1, Γ = 0, VSWR = 1, Z = Z₀ and green. All-zero weights
  error out, and an overall weight scale makes no difference.
- **Errata numbers (plan Appendix B) reproduced on customer data**, ports 1–4:
  - |Γ_total| = 0.0277; common-port match 0.99924 vs η_scan 0.99539.
  - The guide's form with a 44° step gives |Γ_total| = 1.143.
  - With port 3 off: guide 0.99698 vs correct 0.99002.
  - |Γ₃| = 1.385: VSWR is NaN, not −6.2. Port 3 then carries 0.33 % of the drive, so it is
    "low drive" → amber. Lowering the floor to 0.1 % turns the flag red.
- **E2 on 200 random weight sets**: the divider-absorbed fraction is ≥ 0, and
  1 − |Γ_total|² ≥ η_scan.
- **Two independent routes to realized gain agree**:

  | weights | D (dBi) | η_scan | η_rad | tuner route D·η_scan·η_rad | superposition route | diff |
  |---|---|---|---|---|---|---|
  | uniform | 19.855 | 0.99406 | 0.99176 | 19.794 dBi | 19.816 dBi | −0.022 dB |
  | random phases | 16.131 | 0.98670 | 0.99175 | 16.036 | 16.049 | −0.012 |
  | random amp+phase | 17.952 | 0.99231 | 0.99209 | 17.884 | 17.903 | −0.019 |

  The superposition route is 4π·max|Σ wₙEₙ|²/(2η₀) / (Σ|wₙ|²·P_stim). It uses only the
  `.ffs` files, while the tuner route uses the S-matrix. The test tolerance is 0.05 dB.

**Insight.** The residual 0.01–0.02 dB matches two known effects. First, the 1° quadrature
puts the integrated radiated power 0.25–0.7 % above the header value. Second, ports 1–4's
S/pattern inconsistency is 0.025–0.05 dB. The effective-gain shift itself is only 0.06–0.09 dB
on this array, as the plan predicted (≤ 0.16 dB from mismatch, plus ≈ 0.03 dB ohmic). This is
the first end-to-end confirmation that the S-matrix and the `.ffs` patterns describe the
same physics.

## Stage 5 — WP6 S-Parameters tab

**What changed**
- New `MATLAB/matlab_utils/plot_sparams_element.m` draws the plots for one element (row n of S).
  - Top: |Sₙₘ| (dB) vs frequency for every m. Sₙₙ is thick, the couplings thin; the legend wraps
    into columns past 8 entries, and a dashed line marks f₀.
  - Bottom, either the phase of the same traces, or the N×N |S(f₀)| matrix as a dB image with
    row n outlined.
  - It returns an f₀ readout: |Sₙₙ|, the passive VSWR (element alone), the strongest coupling
    and to which port, and the `.ffs`-vs-S consistency value.
- `ManualWeightsTuner.m` has a new **S-Parameters** tab (4th tab).
  - Controls: element dropdown (labelled `index [CST port]`, as in the weights panel), span
    (f₀ ± 10 % by default, or the full band), lower plot (phase or matrix), and *Pop out*,
    which opens the same plots in a large resizable window.
  - Without S-parameters, the tab explains why in words: either no file, or the loader's error
    text, e.g. the frequency-unit hint.
- Fix in passing: the pattern-plot title used the TeX interpreter, so
  `irregular_4_on_beast` rendered with subscripts ("irregular₄ₒₙ_beast"). Set to
  `Interpreter none`.

**Deviations from the plan**
- Added the span control, which the plan did not have. On the customer file the band is
  300–3000 MHz with a narrow dip at 2.4 GHz, so the full-band view squeezes everything of
  interest into a few pixels. f₀ ± 10 % is the default; the y-limits follow the visible span.

**Tests** — `test_manual_tuner.m` gained 2 tests; 18/18 in total on R2026a.
- `test_sparams_tab` checks:
  - 11 traces, one of them thick;
  - the readout for element 4 [24] is |S24,24| = −21.57 dB;
  - the thick trace interpolated at 2400 MHz equals the readout;
  - the span limits: [2160 2640] by default, [300 3000] for the full band;
  - the matrix mode produces an image, and phase mode removes it;
  - Pop out opens one window with 22 lines.
- `test_sparams_tab_explains_when_disabled` checks that the tab text names
  `freq_unit_override` when the file's unit is wrong.
- Visual check via `exportapp` screenshots of the S-Parameters tab (phase and matrix views)
  and of the weights panel in dB mode. The layout fits at the default window size.

**Bugs found while testing**
- My first test expected −21.57 dB at the *nearest sample* and got −21.77. |S24,24| moves
  about 0.33 dB/MHz near the resonance and the file's step is 2.7 MHz, so the nearest sample
  is off by 0.6 MHz. The loader interpolates to f₀, and the test now does too. **Insight for
  the user:** the CST export's frequency step is coarse relative to the resonance. f₀ values
  are linearly interpolated between the bracketing samples (the plan's Finding 4), and that is
  accurate here only to about ±0.05 dB. A finer CST sweep around 2.4 GHz would remove this.

## Stage 6 — WP7 Scan Parameters tab + WP9 effective-gain toggle

**What changed** (`ManualWeightsTuner.m`)
- **Scan Parameters tab** (5th tab). It is live: `recompute_and_redraw` → `update_scan_results`
  → `scan_metrics` → `refresh_scan_panel` on every weight change.
  - **Summary**: η_scan (% and dB), η_rad (% and dB, or "n/a (.txt), taken as 1"), gain offset,
    mismatch flag (GREEN/AMBER/RED with the ports named), and the worst port above the drive
    floor.
  - **Editable** "Flag at VSWR ≥" and "min drive (%)", initialized from config. Edits change
    only the flag and table styling; the config file is not written.
  - **Table** per element: Amp, ∠w, drive %, Γ dB, Γ mag, ∠Γ, Z (R ± jX Ω), VSWR.
    - Flagged rows are red; low-drive rows grey.
    - VSWR reads "reverse" when |Γ| > 1.
    - Off ports show "off" plus the power their load receives (dB re total incident).
  - **Corporate-feed line**: Γ_total, Z_total, common-port match, and the share absorbed in the
    divider, with a tooltip citing E1/E2.
  - **Export report (CSV)**: '#' summary header lines, then one raw-value row per element.
    `export_scan_report(path)` is a hidden public method, so tests (and scripts) skip the dialog.
- **Toolbar toggle "Show: Directivity ⇄ Show: Effective gain"** (row 2). It is disabled, with a
  tooltip, when there are no valid S-parameters. In effective mode every *absolute* readout is
  shifted by 10·log10(η_scan·η_rad):
  - the heatmap (absolute mode);
  - the colorbar label: "dBi, effective gain (D·η_scan·η_rad)", or "(scan mismatch only)"
    for `.txt`;
  - the hover readout: `G_eff = … dBi`;
  - the Metrics peak ("dBi eff");
  - the inline directive labels; null depths (dBr) stay as they are.

  `obj.dbi_grid` itself stays directivity. The relative view does not move.
- **The optimizer is untouched**: `on_run_optimization` contains no gain/scan reference. After
  a run, the display simply re-evaluates the new weights.
- Refactor: `on_mouse_move` → `show_hover(phi, theta)`, so the hover text is testable
  (UIAxes `CurrentPoint` is read-only).

**Deviations**
- WP9 said "saved plots/exports" would follow the toggle too. The tuner has no plot-saving
  feature, and the optimization results folder belongs to the optimizer, which stays
  directivity by D5/D6. The only export is the scan CSV, which carries raw values plus
  `effective_offset_db`. Nothing to change.
- The table shows "Γ dB / Γ mag" rather than "|Γ| dB / |Γ|": uitable treats `|` in a column
  name as a line break, which gave a 3-line header. This is noted in the code as a `[MATLAB]`
  remark.

**Tests** — `test_manual_tuner.m` gained 5 tests; 23/23 in total, plus 12/12 in
`test_sparams` (R2026a).
- `test_scan_tab_uniform`: η_scan 0.99406 and η_rad 0.99176 (the same numbers as the stage 4
  two-routes check), green, an 11×9 table, and table cells equal to the `scan_metrics` values.
- `test_scan_tab_live_flags_and_off_ports`: the E4 case inside the GUI.
  - |Γ₃| = 1.385 shows "reverse", the flag is AMBER and names "2 [3]", and off ports show
    "off" / "load:".
  - With the floor at 0.1 %, the flag is RED and row 3 is styled.
  - With the VSWR threshold at 50 it is still RED, because |Γ| > 1 ≥ Γ_th.
  - All weights zero: no crash, and the tab explains it.
- `test_scan_export_csv`: header values, 11 rows, row values equal `scan_metrics`.
- `test_effective_gain_toggle` checks:
  - the grid equals D + offset exactly, and the stored D is unchanged;
  - the colorbar, peak, directive and hover texts;
  - the relative view is identical with the toggle on and off.
- `test_effective_gain_toggle_disabled_without_sparams`: Dipole folder.

**Bugs found while testing** (all caught by the screenshot review, none by the tests)
- The toggle button was created without `Layout.Row`. uigridlayout auto-placed it in a new
  second row, which squashed the toolbar's row 2.
- The 5-row summary plus the 3-line header left room for only 4 table rows. The summary was
  compacted to 4 rows (η_scan and η_rad on one line) and the table font set to 9 pt. With
  uniform weights, 8 of 11 rows are now visible at the default window size; the rest scroll.

**Insight.** In the E4 case, the effective-gain offset is only −0.075 dB even though one port
shows |Γ| = 1.385. The reverse-power port carries 0.33 % of the drive, so its "reflection"
is a large ratio of two small numbers. This is exactly why D9 puts a drive-power floor on
the flag, and why η_scan, not the worst |Γ|, is the headline figure.

## Stage 7 — WP8 steering sweep (scan-blindness assessment)

**What changed**
- New `MATLAB/matlab_utils/scan_sweep.m`. For each (θ₀, φ₀) of the config grid
  (`sparams.sweep_theta_max_deg / _step_deg / sweep_phi_step_deg`), it sets
  wₙ = aₙ·e^{jψₙ}: the current amplitude taper times `data_driven_steering_vector`. It then
  runs `scan_metrics` at those weights, so the definitions are identical to the live tab.
  - Returns maps of the worst VSWR and worst |Γ| over ports above the drive floor, η_scan,
    the full |Γₙ| cube, the "above threshold" mask and its **solid-angle** fraction (sin θ₀
    weights, with the θ₀ = 0 row given the exact polar-cap area), and the worst and min-η
    points.
- New `MATLAB/matlab_utils/plot_scan_sweep.m` draws three plots:
  - the worst-VSWR map, with the threshold contour, a '+' at the current beam (the global
    peak of the current pattern) and an 'x' at the worst point;
  - η_scan vs θ₀ on the φ₀ = 0/45/90/135° cuts, plus the worst over φ₀;
  - |Γₙ| (dB) vs θ₀ for a chosen element, with the flag threshold.

  It also returns a two-line text summary.
- `ManualWeightsTuner.m`: a **"Scan sweep…"** button in the Scan Parameters tab.
  - It opens the plots in their own window, with an element picker that defaults to the
    S-Parameters tab's element and a caveat text.
  - The status line reports the worst VSWR and the fraction above the threshold.
  - The main window's weights are not changed.
- Runtime: 2232 directions (0:2:60 × 0:5:355) in 1.9 s on R2026a, including the window.

**Judgement call (flag for review)**
- **Which field component sets the steering phase.** With a single polarization selected
  (Theta, Phi, …) that component is used. With **total**, each direction conjugates the
  component with the larger Σₙ|Eₙ|² there (the dominant polarization). The phase-only weights
  that maximize total power have no closed form, so this is the natural proxy and it is
  documented in `scan_sweep`'s help. The alternative is to always use one fixed component
  (e.g. Theta).

**Deviations**
- The plan put the sweep plots "in the Scan Parameters tab". The tab is about 520×470 px, too
  small for a map plus two line plots, so they open in their own window from the tab's button.
- The colour scale runs from 1 to the flag threshold, raised to the largest value seen and
  capped at 6. The top colour therefore always means "at or above the threshold". With the
  first version's fixed 1–6 scale, this well-matched array looked like a flat field.

**Tests** — 38/38 on R2026a (`test_manual_tuner` 24, `test_sparams` 14).
- `test_scan_sweep_matches_scan_metrics`: random grid points equal `scan_metrics` at
  `taper .* steering` to 1e-14; the drive floor is exercised (some ports < 1 %); the
  two-component case picks the dominant one.
- `test_scan_sweep_bounds_and_coverage` checks:
  - equal amplitudes: worst VSWR ≤ 1.685 over the whole cone (the plan's bound of 1.68 for
    *any* phases);
  - η_scan > 0.9645 (the σ_max bound) and nothing above the threshold;
  - S = 0 gives VSWR 1 and η 1 everywhere;
  - S = 0.6·I gives VSWR 4 everywhere, so the fraction above threshold is 1;
  - the solid-angle weighting reproduces the cap formula to 2e-3;
  - an all-zero taper is an error.
- `test_scan_sweep_window`: the button opens one window with 3 axes and the summary, the
  sweep grid is 31×72, the status line is set, and the element picker retitles the plot.

**Bugs found while testing**
- My first sweep test compared "worst |Γ|" with the max over *all* ports. A random 0.2–1.2
  taper puts some ports below the 1 % drive floor, which `gamma_max` correctly skips (D9).
  The test was wrong; it now asserts that the floor is actually exercised.

**Insight (customer array).** Uniform weights over the 0–60° cone:
- worst VSWR 1.585 at θ₀ = 46°, φ₀ = 25°;
- min η_scan 98.38 % at θ₀ = 60°, φ₀ = 315°;
- 0 % of the cone above VSWR 3.

**No scan-blindness risk at 2.4 GHz** for this layout. That is expected: the strongest
coupling is −22.5 dB, and σ_max = 0.188 limits every taper to η_scan ≥ 96.45 %. The φ₀ = 135°
reflection curve of port 1 has a deep null near θ₀ = 10°, where the coupled waves cancel its
own reflection.

## Stage 8a — WP10 equations document

**What changed**
- New `docs/Optimizer/scan_parameters_equations.md`, the customer-facing reference, plus
  `.html` and `.pdf` renderings next to it. Contents:
  1. inputs and conventions: A0, port mapping, frequency override, the f₀ interpolation
     formula and its accuracy, degrees → radians;
  2. per-port quantities: b = Sw, Γₙ, Zₙ, VSWR and reverse power, drive share;
  3. array quantities: η_scan (with the σ_max bound), η_rad, effective gain, the
     two-routes check, the `.ffs`/S consistency check;
  4. the mismatch flag (D9);
  5. the corporate-feed view with its derivation and power budget;
  6. the steering sweep;
  7. a worked example on the customer array, with every number taken from a test;
  8. the config keys;
  9. the errata table E1–E8, with sources.
- Rendering: neither pandoc nor the Python `markdown` package is installed (installing one
  would be a download), so a ~120-line converter for this document's Markdown subset was
  written in the session scratchpad (not committed). Headless Edge then prints the HTML to
  PDF. To regenerate, run `md2html.py` and then `msedge --headless --print-to-pdf`; or, if
  pandoc becomes available, `pandoc scan_parameters_equations.md -s -o ….html`.
- Checked visually via a headless screenshot of the HTML: headings, 6 tables, the blockquote,
  and the `\|` escapes inside table cells all render.

**Insight.** Writing section 3.2 surfaced an approximation worth stating to the customer:
η_rad is weighted by the power each port accepts. That treats ohmic loss as belonging to each
port separately, which is not exact with coupling. On this array η_rad is 99.18–99.21 % for
every weight set tried, so the approximation is worth less than 0.01 dB.

## Stage 8b — WP11 integration: R2020a, exe, user docs

**R2020a** (`D:\MATLAB2020a`, headless `-batch`, the whole `MATLAB/tests` folder, including
every anti-jam test, since `load_element_patterns` changed under them): **129 / 130 pass**.
- The one failure is `test_metrics/test_evaluate_metrics_matches_python`. It is the known
  **pre-existing** MATLAB-vs-Python `gain_dbi` discrepancy on φ-wrap null windows (task
  `task_e45fd04f`).
- It fails identically on R2026a: gain_dbi −6.7676 vs the Python reference −2.4642, the same
  digits as before this branch. `evaluate_metrics.m` is untouched here, so the
  `load_element_patterns` rewrite did not change its inputs.
- `test_manual_tuner` 24/24 and `test_sparams` 14/14 pass on R2020a. `test_sparams` was re-run
  separately after the last change below.
- R2020a-sensitive constructs used and confirmed on R2020a: `uistyle`/`addStyle`/`removeStyle`
  (R2019b+), `xline`/`yline`, uitable in uifigure, `caxis` (not `clim`), and multi-line
  cellstr labels instead of `WordWrap`. The uitable `Tooltip` is set only if the property
  exists.

**Exe.** Rebuilt with `mcc` (R2026a, Compiler licensed) using the command in
`MATLAB/exe/README.md`: 23 s, no unresolved symbols.
- All 9 new functions are in the archive (checked by name in `OptimizerApp.exe`).
- Smoke start: the process stays up, and its `MATLABWindow` child shows
  "Manual Pattern Tuner — matlab_config.yaml". It was stopped by PID afterwards. The bundled
  default is still `data/Dipole`, so the S-parameter features in the exe are exercised only
  after **Load Data Folder** on a folder with an `.sNp`; that is in the manual test list.

**Docs**
- `docs/HOW_TO_USE.md` new §2a, "MATLAB tuner: extra features": every new control, the
  `sparams:` keys, and a worked example on the customer array.
- `MATLAB/README.md`: GUI bullet extended.
- `MATLAB/exe/README.md`: `.ffs`/`.sNp` input, the config section, and the fact that the
  customer folder is not bundled.
- `docs/notes.md`: session-log entry `[Tuner]` (only that hunk is committed).

**Change found while writing the docs**
- `load_array_sparams` out-of-band hint. The shipped config sets `freq_unit_override: "MHz"`
  for the customer's mislabelled files. A *correctly* labelled file would then fall out of
  band, and the hint told the user to "set the override", which was already set. The hint now
  depends on where the unit came from: header → "set the override"; override → "if this file's
  header unit is right, set it to null". Both paths are tested in
  `test_loader_checks_and_errors`.

## Round 2 — user feedback on the first build (2026-12-12)

Seven requests after the first review. Stages 9–11 below.

## Stage 9 — S-parameter views: layout, matrix frequency, hover, axis limits

**What changed**
- **Layout.** S-Parameters and Scan Parameters are now tabs of the left column, beside
  "2-D Radiation Pattern". The right column keeps Directives / Optimization / Metrics. The
  status bar moved out of the pattern tab, so it shows on all three tabs. Each view now gets
  about 880 × 900 px instead of 530 × 550. The weights panel stays visible, so dragging a
  slider updates the Scan Parameters table while you watch it.
- **Matrix frequency.** In the "|S| matrix" view, a slider under the matrix picks the
  frequency. It snaps to the file samples inside the current span, and to f0. A dotted red
  line in the |S| plot marks the frequency shown, and a "Set to f0" button returns to f0.
  - At f0 the matrix is `S0`, the same Re/Im-interpolated matrix every scan computation
    uses. Anywhere else it is the raw file sample, never an interpolation, so the viewer
    shows only data that is in the file (`sparams_matrix_at.m`).
  - The colour scale is fixed over the span, so frames at different frequencies compare.
    It is set to [min, max] of all |S_nm| in the span, rounded outward to 10 dB. Without
    that, imagesc would rescale every frame.
- **Matrix hover.** Hovering a cell shows `|S24,3| = −51.92 dB  ∠ +86.4°  at 2300.7 MHz`
  in a label beside the slider. It uses a label, not an overlay as in the pattern, because
  an overlay would cover the cells of an 11 × 11 matrix.
- **|S| axis.** A dropdown chooses "auto" or "fixed (dB)", next to min and max fields.
  - In auto mode the fields show what auto chose (disabled), so switching to fixed starts
    from those values.
  - Fixed limits hold across element changes. They also set the matrix colour scale.
  - A lower limit at or above the upper one is refused, and the field reverts.
- **Pop out** now copies the whole current view: span, limits and matrix frequency.
- Fix found on the way: after the matrix view, switching back to phase left the
  port-number tick labels on the frequency axis. The tick modes are now reset.

**Structure.** `plot_sparams_matrix.m` is a new function, called on its own while the
slider moves, so only the matrix redraws. `plot_sparams_element` takes an `opts` struct
(`matrix_freq_hz`, `y_limits_db`) and returns an `info` struct (span, auto limits, the
frequency shown, colour limits).

**Tests** (R2026a): `test_manual_tuner` 27/27 (+3: tab placement; frequency slider + hover
+ Set to f0 against the raw `S_band` sample and `S0`; fixed limits across elements, matrix
colours, refusal of min ≥ max). `test_sparams` 14/14.

**Checked by eye** (exportapp screenshots): all three tabs at 1440 × 900. In the scan
table the columns were widened to use the extra width.

## Stage 10 — Equations in LaTeX

- `scan_parameters_equations.md` now writes every equation and symbol in LaTeX: `$…$` inline
  and `$$…$$` display blocks. GitHub and VS Code render it.
  - Inside tables, bars are written `\lvert … \rvert` and `\lVert … \rVert`, never a raw `|`,
    so the table syntax is not broken.
  - The text is unchanged except for the notation.
- The HTML/PDF copies have the same math, as MathML that Edge renders natively.
  - Installing KaTeX (npm) was refused by the session's permission check. Instead,
    `docs/Optimizer/tools/texmathml.py` converts the LaTeX subset the document uses. It has no
    dependencies.
  - It raises on any command it does not know rather than passing it through, so a typo
    shows up as an error, not as raw LaTeX in the PDF.
  - The renderer now lives in `docs/Optimizer/tools/md2html.py`, so the PDF can be rebuilt
    (usage in its docstring). Its output is byte-identical to the committed HTML.
- Rendering issues fixed on the way, all checked in Edge screenshots:
  - Plain `( ) [ ] | ‖` stretched to the height of the whole equation; they are now
    non-stretchy.
  - `\left…\right` pairs now sit in their own `mrow`, so they stretch only to what they
    enclose.
  - `\log`/`\max` get LaTeX's thin space.
  - Bold and sans-serif letters (𝐒, 𝐰, 𝖳, 𝖧) use Unicode math alphanumerics, because MathML
    Core ignores `mathvariant` other than `normal`.
- `docs/HOW_TO_USE.md` §2a uses the same inline notation, and describes the new layout and
  controls (committed with stage 11).

## Stage 11 — Customer data as the default, exe rebuild, R2020a

- `MATLAB/scripts/matlab_config.yaml`: `element_patterns_dir` is now
  `data/irregular_4_on_beast/`, with the Dipole line kept as a comment. The polarization
  (`"Theta"`) and the `sparams:` section already suited this folder. No test reads this file;
  every tuner test writes its own config.
- **Where the data goes.** A compiled MATLAB app has no data folder of its own next to the
  exe; files are bundled into the archive with `mcc -a`, as `data/Dipole` already was. So the
  folder is bundled with `-a data/irregular_4_on_beast`, and `data/Dipole` is kept for a
  quick check without S-parameters. The tuner's existing path fallback (relative to the
  bundled repo layout) finds it. No code change was needed.
  - The alternative was a real `MATLAB/exe/data/` folder resolved from the exe's location.
    It would keep the exe small, but it relies on the working directory the launcher sets.
    Bundling keeps the exe self-contained, as before.
- **Cost:** the exe grows from 1.5 MB to 27.2 MB, and it is tracked in git, so every rebuild
  adds about 27 MB to the repository history. That is still well under GitHub's 100 MB
  per-file limit.
- **Exe rebuild:** 31 s, no unresolved symbols. The two new functions and the customer
  `.ffs`/`.s11p` names are in the archive.
  - Smoke start from `Run_OptimizerApp.bat`: the window opened on "Model:
    irregular_4_on_beast" with the three left-column tabs (checked in a window capture).
  - The two processes started for the check were stopped by PID afterwards.
- **R2020a** (headless, whole `MATLAB/tests`): **132 / 133 pass**.
  - `test_manual_tuner` 27/27, `test_sparams` 14/14.
  - The one failure is again the pre-existing `test_metrics/test_evaluate_metrics_matches_python`
    (`task_e45fd04f`), unchanged.
  - R2020a-sensitive constructs added this round: `uislider` with `ValueChangingFcn` and empty
    ticks, and `caxis` on uiaxes. Both pass on R2020a.

## Round 3 — layout feedback (2026-12-12)

Five requests: compact S-Parameters control row (scroll when it does not fit), compact scan
table, colorbar label off-screen, phase plot as wide as the |S| plot, and the
`WiFi_array_2_on_beast` folder in the exe. Stages 12–13.

## Stage 12 — Layout: control row, scan table, colorbar, phase-plot width

**Method.** Every layout was checked in window captures of **R2020a** at 1280×760 and
1000×760, and also in R2026a (`exportapp`). The two releases lay out uiaxes differently.

- **Control row (S-Parameters).** Fixed compact widths (`SP_CONTROL_WIDTHS`, 648 px in
  total) instead of a `'1x'` gap, with `Scrollable = 'on'`. At 1280 px it fits.
  - When the tab is narrower, the tab's `SizeChangedFcn` adds 20 px to the row for the
    horizontal scroll bar. The tab needs `AutoResizeChildren = 'off'` for that; the grid
    still fills it.
  - The controls' own row height is fixed at 24 px. Otherwise R2020a stretches the dropdowns
    to the taller row.
  - R2020a still draws a tiny vertical arrow beside the horizontal bar, whatever the extra
    room (tried 16, 20, 28 and 30 px). It is cosmetic; R2026a shows only the horizontal bar.
- **Frequency row.** The slider and the hover readout now share the remaining width
  (`'1x'`, `'1.6x'`). The old fixed 330 px readout squeezed the slider to nothing in a
  narrow window.
- **Scan table.** Column widths cut from 784 to 546 px in total. Values still fit
  (`53.3 − j1.0`, `reverse`).
- **Colorbar label.** A uiaxes leaves room for the colorbar and its tick labels, but not for
  the rotated `Label`. The label was drawn past the cell and clipped, in R2020a and R2026a
  alike.
  - R2020a cannot fix this with positions: `InnerPosition` is read-only on uiaxes, and
    `PositionConstraint`/`ActivePositionProperty` do not exist. A manual layout inside a
    panel also clips the colorbar itself (R2026a).
  - Fix: the unit (`dB` / `dBi`) goes in the colorbar `Title`, above the bar. The full
    meaning goes in the axes title, e.g. "Array Factor — irregular_4_on_beast · dBi,
    effective gain (D · η_scan · η_rad)".
  - The matrix colorbar had the same clipped `dB` label and got the same fix. The
    `cbar_label` test hook now returns the meaning, and a new `cbar_unit` returns the unit.
- **Phase plot width.** The |S| legend (`eastoutside`) narrows the top plot box.
  - First attempt: measure both plot boxes and narrow the phase plot with a spacer grid
    column. It worked headless, but failed in a shown R2020a window, where layout is
    computed asynchronously and the positions read after `drawnow` were stale. Dropped.
  - Fix: the phase plot gets a **hidden copy of the |S| legend**. A hidden legend still
    reserves its space (checked on R2020a and R2026a), so both boxes end at the same x and
    stay aligned on resize, with no measuring.
  - The copy is built from empty solid lines (`NaN` data, `HandleVisibility 'off'`, Tag
    `width_spacer`). Legend tokens of the marker-only phase traces are about 30 px narrower
    per column in R2026a: on the 23-port array the plots were 96 px apart until this change.
  - Matrix view: no spacer legend, so the matrix keeps the full width, as asked.
  - The left edges can differ by a few px when the |S| tick labels are narrower than
    `-180`.
- **Small fixes.**
  - **Load Data Folder** opened inside the current data folder, because the configured path
    ends with `/` and `fileparts` returned the folder itself. It now opens in the parent
    folder, which in the exe lists the bundled arrays.
  - The auto upper |S| limit could show `-0`.
- **Tests.** New `test_sparams_layout_compact`:
  - fixed widths and `Scrollable`;
  - the spacer legend matches the |S| legend's entries and columns;
  - no spacer legend in matrix mode;
  - the narrow window grows the row;
  - the scan table is under 600 px.

  `test_effective_gain_toggle` checks the colorbar unit and title.
  - R2020a cannot find a uiaxes colorbar from outside (its parent is the uiaxes, and
    `findall` misses it), so the matrix `dB` title check runs only where the colorbar can be
    found.
  - The pop-out line count stayed at 22 because the spacer lines are hidden handles.
- **Results.**
  - R2026a: `test_manual_tuner` 28/28, `test_sparams` 14/14.
  - R2020a: `test_manual_tuner` 28/28. The whole folder: 133 / 134. The only failure is the
    pre-existing `test_metrics/test_evaluate_metrics_matches_python` (`task_e45fd04f`).

## Stage 13 — `WiFi_array_2_on_beast` in the exe

- **Parser check first.** The folder holds 23 `.ffs` files (2400 MHz) and one `.s23p` file
  (18 MB).
  - It loads with no code change: 23 elements, ports 1–23, f0 2400 MHz, S0 23×23, Z0 50 Ω.
  - `.ffs` vs S consistency: −0.004 to −0.059 dB.
  - Uniform weights: η_scan 98.49 %, flag GREEN.
  - The 3-column legend and the 23×23 matrix display correctly (R2020a captures).
- **Exe.** Built with an extra `-a data/WiFi_array_2_on_beast`: 27 s, nothing excluded.
  **85.0 MB** (was 27.2 MB). That is under GitHub's 100 MB per-file limit, but over its
  50 MB warning, and each rebuild adds about 85 MB to the repository history.
  - Smoke start: the window opened on irregular_4_on_beast with the new colorbar title.
  - The runtime cache held `data/Dipole`, `data/WiFi_array_2_on_beast` (24 files) and
    `data/irregular_4_on_beast`.
  - The exe uses the **R2026a** runtime, so it looks like the R2026a captures (dark theme).
    R2020a stays the minimum version for running from source.
  - The process started for the check was stopped by PID.
- The data folder itself (143 MB) is **not committed**. It is the user's untracked data; the
  exe carries a copy.


## Stage 14 — Customer delivery package (2026-12-12)

Request: deliver the exe and the source code, so the customer can build on it. Work on `main`
(`tuner-sparams` was merged as `e1d8999` and deleted).

- **The exe was older than the source.** It was built at 15:48; the gain-export fix in
  `parse_cst_file.m` (`eeb1830`) came after. The old exe squared `Dipole`'s pattern. Rebuilt
  from current source (85.0 MB, 24 s). `test_cst_parser`, `test_manual_tuner`, `test_sparams`:
  51/51 on R2026a before the rebuild.
- **Launcher.** `Run_OptimizerApp.bat` hard-coded `D:\MATLAB\runtime\win64`. It now uses
  `MATLAB_RUNTIME_DIR` if set, else the Runtime's default install folder, else `D:\MATLAB`,
  else leaves `PATH` alone (the Runtime installer adds itself). CRLF line endings. Smoke test
  through the launcher: window up on `irregular_4_on_beast`, S-parameters active.
- **`MATLAB/exe/make_delivery.ps1`** builds `dist\OptimizerApp_<date>\` and its zip (149 MB):
  `app/` (exe, launcher, exe README), `source/` (`matlab_utils`, `optimizer_app.m`,
  `matlab_config.yaml`, the three bundled data folders, in the repository's layout so the
  config's relative data path still works), `README.md` (from `DELIVERY_README.md`),
  `USER_GUIDE.md` (the tuner sections of `HOW_TO_USE.md`, extracted at build time so it
  cannot drift) and the equations `.pdf`/`.md`. It refuses when a shipped source file is
  newer than the exe or a shipped tracked file has uncommitted changes. `dist/` is ignored.
- **Not shipped:** the tests. They read five other data folders and `MATLAB/antijam_clear`, so
  they would fail outside the repository.
- **Check:** clean R2020a (`restoredefaultpath`, nothing from the repository on the path) run
  from the package's `source/`: the tuner builds on `irregular_4_on_beast` with S-parameters;
  `Dipole` reads as `sqrt_gain`, peak gain 1.595 (2.03 dBi, a half-wave dipole is 2.15 dBi).
- `HOW_TO_USE.md` named a non-existent `manual_weights_app`; it is `optimizer_app`.

## Stage 15 — App icon (2026-12-12)

The user picked option 1 of five sketches: a main beam with two side lobes over a row of five
elements, cyan and amber on navy.

- `MATLAB/assets/optimizer_app_icon.svg` is the master. `make_icon.ps1` draws the same shapes
  with GDI+ (4x oversampled, then scaled down) into `optimizer_app_icon.png` (256 px) and a
  9-size `.ico` (16 to 256 px).
- **ICO layout.** A first version stored every size as PNG; .NET's `Icon` could not read the
  small ones back ("range extends past the end of the array"). Now only 256 px is PNG and the
  others are 32-bit DIBs with an AND mask, the layout every reader accepts. All sizes read back.
- **Window icon.** New `apply_app_icon.m` sets `uifigure.Icon` on the main window and both
  pop-outs. The property exists from R2020b; on R2020a the helper does nothing. The path is
  resolved from the helper's own folder, which works inside the exe too
  (`-a MATLAB/assets/optimizer_app_icon.png` keeps the layout).
- **Exe file icon.** `mcc -r MATLAB/assets/optimizer_app_icon.ico`. Rebuilt (85.1 MB, 22 s).
- **Checks.** R2026a 52/52 (tuner, S-parameters, parser) with the new `test_app_icon` and an
  icon check on the S-parameter pop-out. The exe's file icon (extracted with
  `ExtractAssociatedIcon`) and its running window's title bar both show the new icon. The
  first exe start after a rebuild takes ~1 min while the Runtime cache unpacks.
- `make_delivery.ps1` ships `MATLAB/assets/`; both READMEs give the new build command.
- **Layout test made reliable.** On R2020a `test_sparams_layout_compact` failed one run in
  two: the tab's `SizeChangedFcn` runs one resize late there, so the row height read straight
  after `drawnow` was the previous width's. Then R2026a failed too: this session's screen is
  1280×720, Windows caps the window below the 1440 px the test asked for, and the row rightly
  stayed at 44 px. The test now waits up to 3 s for the layout (`wait_for`) and checks the rule
  against the tab's actual width (`expected_controls_row`); a 900 px window must still scroll.
  The app is unchanged. `test_manual_tuner` 29/29 on R2026a (twice) and R2020a.
