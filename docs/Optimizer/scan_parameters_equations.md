# Scan parameters in the Manual Pattern Tuner: equations and conventions

This document defines every S-parameter and scan-parameter quantity the Manual Pattern Tuner
displays, and states the assumptions behind each one. Section 9 lists the corrections to the
customer's guide "Phased Array Scan Impedance: Developer Guide"
(`docs/Optimizer/Phased Array Scan Impedance Developer Guide.pdf`), with sources.

The **optimizer does not use any of these quantities**: it optimizes directivity only. They
are a viewer for the weights currently in the tuner.

Code: `MATLAB/matlab_utils/` — `read_touchstone.m`, `load_array_sparams.m`, `scan_metrics.m`,
`scan_active_reflection.m`, `scan_sweep.m`. Tests: `MATLAB/tests/test_sparams.m`,
`MATLAB/tests/test_manual_tuner.m`.

---

## 1. Inputs and conventions

| Symbol | Meaning | Where it comes from |
|---|---|---|
| N | number of array elements (= ports) | pattern files in the data folder |
| wₙ | complex weight of element n | Element Weights panel (any overall scale; the results do not depend on it) |
| S | N×N scattering matrix at the pattern frequency f₀ | the single `.sNp` file in the data folder |
| Z₀ | reference impedance | Touchstone option line (`R 50`) |
| f₀ | frequency of the element patterns | `.ffs` header, or `sparams.pattern_frequency_hz` for `.txt` exports |
| P_rad,n, P_acc,n, P_stim,n | radiated, accepted and stimulated power of element n alone | `.ffs` header (not available for `.txt`) |

**A0 — the one assumption everything rests on.** wₙ is the *incident* power wave at port n,
at the reference plane of S, delivered by a source matched to Z₀. S is defined on power
waves [K65], [PZ §4.3]. If the real sources are not matched (source reflection Γₛ), the true
incident waves are a = (I − Γₛ S)⁻¹ w, and every quantity below would change.

**Port ↔ element mapping.** Element files are named `…[k].ffs` / `…[k].txt`, where k is the
CST port number. The Touchstone file's ports are identified from CST's comment line
`! … Ports: 1, 2, 3, 4, 24, …` when present, and otherwise numbered 1…N. S is reordered to
element order. A port-count or port-number mismatch disables the S-parameter features, and
the tool says why; it never guesses.

**Frequency unit.** If set, `sparams.freq_unit_override` replaces the unit on the Touchstone
option line. This is needed for the customer's exports, which label MHz data as `# GHZ`. If f₀
lies outside the file's band, the features are disabled and the message suggests the override.

**S at f₀.** If f₀ falls between two samples, S(f₀) is linearly interpolated in real and
imaginary parts between the bracketing samples, f_lo ≤ f₀ ≤ f_hi:

&nbsp;&nbsp;&nbsp;&nbsp;S(f₀) = S(f_lo) + (f₀ − f_lo)/(f_hi − f_lo) · [S(f_hi) − S(f_lo)]

Near a sharp resonance, a coarse frequency step limits accuracy. On the customer file
(2.7 MHz step), |S₂₄,₂₄| moves about 0.33 dB/MHz around 2.4 GHz, so the interpolated value
is good to about ±0.05 dB.

**Angles.** Phases are entered and shown in degrees and converted to radians before any
exponential: e^{jφ} uses φ_rad = φ_deg·π/180.

---

## 2. Per-port quantities (the "Scan Parameters" table)

With all ports driven at once, the wave coming back out of the ports is

&nbsp;&nbsp;&nbsp;&nbsp;**b = S w**, that is bₙ = Σₘ Sₙₘ wₘ

It contains port n's own reflection Sₙₙwₙ and the waves coupled in from every other port.

**Scan (active) reflection coefficient** [P94], [guide §2.A]

&nbsp;&nbsp;&nbsp;&nbsp;**Γₙ = bₙ / wₙ = Σₘ Sₙₘ wₘ / wₙ**, defined for wₙ ≠ 0

For an undriven port (wₙ = 0), Γₙ is undefined and the table shows "off". It also shows the
power that port's load receives, 10·log₁₀(|bₙ|² / ‖w‖²) dB relative to the total incident
power.

**Scan (active) impedance** [guide §2.B]

&nbsp;&nbsp;&nbsp;&nbsp;**Zₙ = Z₀ (1 + Γₙ) / (1 − Γₙ)**, shown as R ± jX Ω ("open" if Γₙ = 1)

**VSWR**

&nbsp;&nbsp;&nbsp;&nbsp;**VSWRₙ = (1 + |Γₙ|) / (1 − |Γₙ|)**, for |Γₙ| < 1

In an array **|Γₙ| can exceed 1**, because bₙ includes coupled waves that do not scale with wₙ.
Port n then delivers net power back towards its source (*reverse power flow*), and VSWR is
undefined; the formula would return a negative number. The table then shows **"reverse"**.

**Drive-power share**

&nbsp;&nbsp;&nbsp;&nbsp;**qₙ = |wₙ|² / ‖w‖²**, where ‖w‖² = Σₙ |wₙ|²

A weakly driven port can show a very large |Γₙ| while almost no power is involved: Γₙ is then
the ratio of two small numbers. qₙ is shown so that such ports can be recognized.

---

## 3. Array quantities

### 3.1 Scan efficiency

The power accepted by port n is |wₙ|² − |bₙ|² [K65], [PZ §4.3]. Summed over the array, the
fraction of the incident power that is not returned or coupled back out of the ports is

&nbsp;&nbsp;&nbsp;&nbsp;**η_scan = 1 − ‖S w‖² / ‖w‖² = 1 − wᴴSᴴS w / wᴴw**

This holds for any w, including undriven ports (see erratum E3). When every wₙ ≠ 0 it equals
the guide's Σ|wₙ|²(1 − |Γₙ|²) / Σ|wₙ|².

**Bound.** For any weights, η_scan ≥ 1 − σ_max², where σ_max is the largest singular value
of S. On the customer array σ_max = 0.1884, so η_scan ≥ 96.45 % (−0.16 dB) whatever the
weights.

### 3.2 Radiation efficiency (`.ffs` input only)

Each `.ffs` file gives the element's accepted and radiated power when it is driven alone, so

&nbsp;&nbsp;&nbsp;&nbsp;η_rad,n = P_rad,n / P_acc,n

For the current weights, the tool weights these by the power each port accepts *now*:

&nbsp;&nbsp;&nbsp;&nbsp;**η_rad = Σₙ η_rad,n · P_acc,n(w) / Σₙ P_acc,n(w)**, with P_acc,n(w) = max(|wₙ|² − |bₙ|², 0)

This is an approximation: it treats ohmic loss as belonging to each port separately. With
`.txt` pattern exports there is no power data, so η_rad is shown as "n/a" and taken as 1.

### 3.3 Effective gain

The tuner's pattern values are **directivity** D(θ, φ): normalized to the power actually
radiated by the array. The effective (realized) gain for the current weights is

&nbsp;&nbsp;&nbsp;&nbsp;**G_eff(θ, φ) = D(θ, φ) · η_scan · η_rad**, that is
G_eff [dBi] = D [dBi] + 10·log₁₀(η_scan · η_rad)

The toolbar toggle **"Show: Directivity ⇄ Show: Effective gain"** applies this offset to every
absolute readout:
- the heatmap in absolute mode;
- the colorbar label;
- the hover readout;
- the Metrics peak;
- the directive labels.

**Why the pattern shape does not change.** The element patterns are *embedded* patterns: each
one was computed with all other elements present and terminated in Z₀. They therefore already
contain mutual coupling [H64], [P94]. Scan mismatch is a single scalar factor for a given weight
vector, so the normalized-to-peak view is identical in both modes. Null depths in dBr do not
move either.

**Check by two independent routes.** The embedded fields E in a `.ffs` file are referenced to
the element's stimulated power P_stim (0.5 W per element here). Directly from the fields,
the realized gain is therefore

&nbsp;&nbsp;&nbsp;&nbsp;G_r = 4π · max|Σₙ wₙ Eₙ|² / (2η₀) / (‖w‖² · P_stim)

This uses no S-parameters at all (η₀ = 376.73 Ω; E is the peak amplitude). On the customer
array the two routes agree to 0.012–0.022 dB for uniform, random-phase and random weights
(test `test_two_routes_to_realized_gain`). That is within the 1° quadrature error and the
ports 1–4 S-matrix/pattern mismatch.

> Caution (erratum E8). If patterns normalized to *incident* power were used, |Σ wₙEₙ|²
> would already include scan mismatch. Multiplying by η_scan again would count it twice.

### 3.4 Pattern / S-parameter consistency check

For `.ffs` input, the tool checks per element that the patterns and the S-matrix describe the
same model. Each element's accepted fraction when driven alone must equal 1 − |Sₙₙ|²:

&nbsp;&nbsp;&nbsp;&nbsp;cₙ [dB] = 10·log₁₀[ (P_acc,n / P_stim,n) / (1 − |Sₙₙ(f₀)|²) ]

The levels are |c| ≤ `consistency_minor_db` (ok), up to `consistency_warn_db` (minor), and
above that (warn). The result is shown in the S-Parameters tab readout. On the customer array:
0.000 dB for ports 24–30, and −0.025/−0.050/−0.050/−0.025 dB for ports 1–4.

---

## 4. Mismatch flag

A driven port n is **flagged** when

&nbsp;&nbsp;&nbsp;&nbsp;**|Γₙ| ≥ Γ_th = (VSWR_th − 1) / (VSWR_th + 1)** and **qₙ ≥ q_min**

VSWR_th is `sparams.vswr_flag_threshold` (3 → Γ_th = 0.5) and q_min is
`sparams.flag_min_port_power_frac` (1 %). Both are editable in the tab. The test is on |Γₙ|,
so a port with |Γₙ| > 1 (reverse power) is always caught. The VSWR formula would return a
negative number and miss it.

| Level | Meaning |
|---|---|
| GREEN | no driven port reaches Γ_th |
| AMBER | only ports below the drive floor reach Γ_th: informational, little power involved |
| RED | at least one port with qₙ ≥ q_min reaches Γ_th; the ports are named |

The headline figure for "how much power is lost to mismatch" is η_scan, not the worst |Γₙ|.

---

## 5. Corporate-feed view

This is only meaningful if **one passive divider feeds all ports** with these weights.
Model it as matched at every port, with isolated outputs, and reciprocal. Its transmission
to the antennas is then t = w / ‖w‖, with Σ|tₙ|² = 1. The wave returning to the common port
per unit incident wave is

&nbsp;&nbsp;&nbsp;&nbsp;**Γ_total = tᵀ S t = wᵀ S w / wᴴw**, &nbsp;&nbsp;Z_total = Z₀ (1 + Γ_total) / (1 − Γ_total)

The numerator uses a plain transpose (reciprocity), the denominator the conjugate transpose.

The power budget per unit power into the common port is:

| Where it goes | Fraction |
|---|---|
| back to the source (common-port mismatch) | \|Γ_total\|² |
| absorbed in the divider's isolation resistors | ‖S t‖² − \|Γ_total\|² (≥ 0 by Cauchy–Schwarz) |
| accepted by the antennas | 1 − ‖S t‖² = **η_scan** |

The tab shows the **common-port match 1 − |Γ_total|²** and the **divider-absorbed share**.
The common-port match is ≥ η_scan always, so it is *not* the array's efficiency (E2).

---

## 6. Scan-blindness assessment (steering sweep)

Scan blindness is the condition where, at specific scan angles, |Γₙ| → 1 and the array stops
radiating in that direction. In printed arrays it is caused by a surface wave [PS84]. It is a
**dip versus scan angle**, not a fixed VSWR level, so the tool sweeps the beam. The
**"Scan sweep…"** button does the following:

1. builds the grid θ₀ = 0 : `sweep_theta_step_deg` : `sweep_theta_max_deg` and
   φ₀ = 0 : `sweep_phi_step_deg` : < 360°;
2. for each direction, keeps the **current amplitude taper** aₙ = |wₙ| and steers with phase
   only, using the measured element fields:
   &nbsp;&nbsp;wₙ(θ₀, φ₀) = aₙ · e^{−j·arg Eₙ(θ₀, φ₀)}
   This is correct for irregular arrays and CST-referenced phases, with no element positions
   needed. With the "total" polarization selected, Eₙ is the component with the larger
   Σₙ|Eₙ|² in that direction;
3. evaluates sections 2–4 at each direction.

It shows:
- a map of the **worst VSWR over the ports above the drive floor**. Its colour scale tops out
  at the flag threshold, with a contour where it is reached, '+' at the current beam peak and
  'x' at the worst point;
- **η_scan vs θ₀** on the φ₀ = 0/45/90/135° cuts and the worst over φ₀;
- **|Γₙ| vs θ₀** for a chosen element.

The summary gives the worst point, the minimum η_scan, and the **solid-angle fraction** of the
scan cone above the threshold. Each grid cell is weighted by sin θ₀, and the θ₀ = 0 row by the
area of its polar cap.

This is a finite-array, single-frequency assessment from the S-matrix at f₀. In an array of
11 elements a true blindness would appear as a smoothed dip, not a sharp null.

---

## 7. Worked example: `data/irregular_4_on_beast` at 2.4 GHz

11 elements (CST ports 1–4 and 24–30). The values are those produced by the tests.

| Quantity | Uniform weights | w = [1 1 0.1 1 0 … 0] (ports 1–4 only) |
|---|---|---|
| η_scan | 99.406 % (−0.026 dB) | 99.090 % |
| η_rad | 99.176 % | 99.201 % |
| effective-gain offset | −0.062 dB | −0.075 dB |
| worst driven port | 2 [3]: \|Γ\| = −19.6 dB, VSWR 1.23 | 2 [3]: \|Γ\| = 1.385, reverse power |
| flag (VSWR 3, floor 1 %) | GREEN | AMBER (port 3 carries 0.33 % of the drive) |
| Γ_total | 0.0525 ∠ −46.7° | 0.0373 ∠ −36.4° |
| common-port match / divider-absorbed | 99.724 % / 0.318 % | 99.861 % / 0.771 % |

The steering sweep with a uniform taper over the 0–60° cone gives:
- worst VSWR 1.585 at θ₀ = 46°, φ₀ = 25°;
- minimum η_scan 98.38 % at θ₀ = 60°, φ₀ = 315°;
- 0 % of the cone above VSWR 3.

There is **no scan-blindness risk** at 2.4 GHz. That is consistent with the strongest coupling
being −22.5 dB (ports 1–4) and with the σ_max bound of section 3.1. Directivity of the uniform
array is 19.86 dBi, and the effective gain is 19.79 dBi.

---

## 8. Configuration keys (`sparams:` section of the YAML)

All keys are required when an `.sNp` file is present; a missing key is an error naming it.

| Key | Meaning |
|---|---|
| `freq_unit_override` | `null` to use the file's unit, or `"Hz"`/`"kHz"`/`"MHz"`/`"GHz"` |
| `pattern_frequency_hz` | f₀ for `.txt` patterns (`.ffs` carry their own); `null` otherwise |
| `vswr_flag_threshold` | VSWR_th of section 4 (> 1) |
| `flag_min_port_power_frac` | q_min of section 4 (0–1) |
| `consistency_minor_db`, `consistency_warn_db` | levels of section 3.4 |
| `sweep_theta_max_deg`, `sweep_theta_step_deg`, `sweep_phi_step_deg` | sweep grid of section 6 |

---

## 9. Corrections to the customer's guide

Page and section numbers refer to the 3-page PDF. The *beast* numbers use ports 1–4 of
`data/irregular_4_on_beast` at 2.4 GHz; each one is a regression test in `test_sparams.m`.

**Correct as written:** §2.A Γ_active, §2.B Z_active, and the §2.D VSWR formula for |Γ| < 1.
The unstated assumption A0 (section 1) applies to all of it.

| # | Where | Guide | Correct | Why / evidence |
|---|---|---|---|---|
| E1 | §2.E (p. 2), §4 (p. 3) | Γ_total = WᵀSW / **WᵀW** | WᵀSW / **WᴴW** = ΣΣwₙSₙₘwₘ / Σ\|wₙ\|² | Derivation in section 5. For the guide's own example w = [1, e^{−j45°}, e^{−j90°}, e^{−j135°}], WᵀW = 1 − j − 1 + j = **0**. *Beast:* with a 44° step the guide's form gives \|Γ_total\| = 1.14 > 1, which is impossible for a passive network; the corrected value is 0.028. |
| E2 | §2.E, §4 | η_total = 1 − \|Γ_total\|² is the efficiency | it is only the common-port match | A divider matched at all ports and reciprocal cannot be lossless [PZ Ch. 7]; the isolation resistors absorb ‖St‖² − \|Γ_total\|² [PZ §7.3], [UT23]. *Beast:* η_total 0.99924 vs η_scan 0.99539. |
| E3 | §2.C (p. 1, p. 3) | η_scan = Σaₙ²(1 − \|Γₙ\|²) / Σaₙ² | 1 − ‖Sw‖²/‖w‖² | The guide drops power coupled into undriven ports (wₙ = 0, where Γₙ is undefined). *Beast, w = [1 1 0 1]:* guide 0.99698, correct 0.99002. |
| E4 | §2.D (p. 1) | flag if VSWR_max > 3 | flag if \|Γₙ\| ≥ Γ_th, ports above a drive floor | \|Γₙ\| > 1 makes the formula negative: *beast, w = [1 1 0.1 1]:* \|Γ₃\| = 1.385 → VSWR −6.2, **no flag**. Weak ports give false alarms: w₃ = 0.03 → \|Γ₃\| = 4.76 with η_scan 0.990. |
| E5 | §2.D | VSWR > 3 indicates scan blindness | blindness is \|Γ\| → 1 / an η_scan dip at specific scan angles | Surface-wave mechanism [PS84]; active element gain ∝ 1 − \|Γ(θ)\|² [P94]. It needs a sweep (section 6). |
| E6 | §1 (p. 1) | phase "in degrees" inside e^{jφ} | φ in radians | exp(j·(−45)) = 0.525 − 0.851j, not 0.707 − 0.707j. |
| E7 | §4 (p. 2) | −45° step steers a ULA to 30° | needs d = λ/4 | Progressive phase −k d sin θ₀ [BAL Ch. 6]; at d = λ/2 the step is −90°. |
| E8 | §3 (p. 2) | embedded patterns "optional" | their normalization decides the effective gain | Patterns referenced to incident power already include scan mismatch [P94], [P03]; see section 3.3. |

### Sources
- **[PZ]** D. M. Pozar, *Microwave Engineering*, 4th ed., Wiley, 2012. §4.3 (scattering matrix, power
  waves, reciprocity); Ch. 7 (power dividers); §7.3 (Wilkinson divider).
- **[K65]** K. Kurokawa, "Power Waves and the Scattering Matrix," *IEEE Trans. MTT*, 13(2):194–202,
  1965, doi:10.1109/TMTT.1965.1125964.
- **[P94]** D. M. Pozar, "The Active Element Pattern," *IEEE Trans. AP*, 42(8):1176–1178, 1994,
  doi:10.1109/8.310010.
- **[P03]** D. M. Pozar, "A Relation Between the Active Input Impedance and the Active Element
  Pattern of a Phased Array," *IEEE Trans. AP*, 51(9):2486–2489, 2003, doi:10.1109/TAP.2003.816302.
- **[H64]** P. W. Hannan, "The Element-Gain Paradox for a Phased-Array Antenna," *IEEE Trans. AP*,
  12(4):423–433, 1964, doi:10.1109/TAP.1964.1138237.
- **[PS84]** D. M. Pozar, D. H. Schaubert, "Scan Blindness in Infinite Phased Arrays of Printed
  Dipoles," *IEEE Trans. AP*, 32(6):602–610, 1984.
- **[BAL]** C. A. Balanis, *Antenna Theory: Analysis and Design*, 4th ed., Wiley, 2016, Ch. 6.
- **[UT23]** C. Furse, Univ. of Utah ECE 5320, Lecture 23 (Wilkinson even/odd-mode analysis):
  https://my.ece.utah.edu/~cfurse/ece5320/lecture/L23/L23.pdf
- **[KU723]** J. Stiles, Univ. of Kansas EECS 723, "Section 7.3 The Wilkinson Power Divider":
  https://www.ittc.ku.edu/~jstiles/723/handouts/section_7_3_The_Wilkinson_Power_Divider_package.pdf
