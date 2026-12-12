# Scan parameters in the Manual Pattern Tuner: equations and conventions

This document defines every S-parameter and scan-parameter quantity the Manual Pattern Tuner
displays, and states the assumptions behind each one. Equations are written in LaTeX
(`$…$` inline, `$$…$$` display); GitHub, VS Code and the HTML/PDF copies render them. Section 9 lists the corrections to the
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
| $N$ | number of array elements (= ports) | pattern files in the data folder |
| $w_n$ | complex weight of element $n$ | Element Weights panel (any overall scale; the results do not depend on it) |
| $\mathbf{S}$ | $N \times N$ scattering matrix at the pattern frequency $f_0$ | the single `.sNp` file in the data folder |
| $Z_0$ | reference impedance | Touchstone option line (`R 50`) |
| $f_0$ | frequency of the element patterns | `.ffs` header, or `sparams.pattern_frequency_hz` for `.txt` exports |
| $P_{\text{rad},n}$, $P_{\text{acc},n}$, $P_{\text{stim},n}$ | radiated, accepted and stimulated power of element $n$ alone | `.ffs` header (not available for `.txt`) |

**A0 — the one assumption everything rests on.** $w_n$ is the *incident* power wave at port
$n$, at the reference plane of $\mathbf{S}$, delivered by a source matched to $Z_0$.
$\mathbf{S}$ is defined on power waves [K65], [PZ §4.3]. If the real sources are not matched
(source reflection $\Gamma_s$), the true incident waves are
$\mathbf{a} = (\mathbf{I} - \Gamma_s \mathbf{S})^{-1} \mathbf{w}$, and every quantity below
would change.

**Port ↔ element mapping.** Element files are named `…[k].ffs` / `…[k].txt`, where $k$ is the
CST port number. The Touchstone file's ports are identified from CST's comment line
`! … Ports: 1, 2, 3, 4, 24, …` when present, and otherwise numbered $1 \dots N$. $\mathbf{S}$ is reordered to
element order. A port-count or port-number mismatch disables the S-parameter features, and
the tool says why; it never guesses.

**Frequency unit.** If set, `sparams.freq_unit_override` replaces the unit on the Touchstone
option line. This is needed for the customer's exports, which label MHz data as `# GHZ`. If $f_0$
lies outside the file's band, the features are disabled and the message suggests the override.

**$\mathbf{S}$ at $f_0$.** If $f_0$ falls between two samples, $\mathbf{S}(f_0)$ is linearly
interpolated in real and imaginary parts between the bracketing samples
$f_{\text{lo}} \le f_0 \le f_{\text{hi}}$:

$$
\mathbf{S}(f_0) = \mathbf{S}(f_{\text{lo}}) + \frac{f_0 - f_{\text{lo}}}{f_{\text{hi}} - f_{\text{lo}}} \left[ \mathbf{S}(f_{\text{hi}}) - \mathbf{S}(f_{\text{lo}}) \right]
$$

Near a sharp resonance, a coarse frequency step limits accuracy. On the customer file
(2.7 MHz step), $\lvert S_{24,24} \rvert$ moves about 0.33 dB/MHz around 2.4 GHz, so the interpolated value
is good to about ±0.05 dB.

**Angles.** Phases are entered and shown in degrees and converted to radians before any
exponential: $e^{j\varphi}$ uses $\varphi_{\text{rad}} = \varphi_{\text{deg}} \cdot \pi / 180$.

---

## 2. Per-port quantities (the "Scan Parameters" table)

With all ports driven at once, the wave coming back out of the ports is

$$
\mathbf{b} = \mathbf{S} \mathbf{w}, \qquad b_n = \sum_{m=1}^{N} S_{nm} w_m
$$

It contains port $n$'s own reflection $S_{nn} w_n$ and the waves coupled in from every other port.

**Scan (active) reflection coefficient** [P94], [guide §2.A]

$$
\Gamma_n = \frac{b_n}{w_n} = \frac{1}{w_n} \sum_{m=1}^{N} S_{nm} w_m , \qquad w_n \ne 0
$$

For an undriven port ($w_n = 0$), $\Gamma_n$ is undefined and the table shows "off". It also
shows the power that port's load receives,
$10 \log_{10} \left( \lvert b_n \rvert^2 / \lVert \mathbf{w} \rVert^2 \right)$ dB relative to the
total incident power.

**Scan (active) impedance** [guide §2.B]

$$
Z_n = Z_0 \, \frac{1 + \Gamma_n}{1 - \Gamma_n}
$$

shown as $R \pm jX$ Ω ("open" if $\Gamma_n = 1$).

**VSWR**

$$
\text{VSWR}_n = \frac{1 + \lvert \Gamma_n \rvert}{1 - \lvert \Gamma_n \rvert}, \qquad \lvert \Gamma_n \rvert < 1
$$

In an array **$\lvert \Gamma_n \rvert$ can exceed 1**, because $b_n$ includes coupled waves
that do not scale with $w_n$. Port $n$ then delivers net power back towards its source (*reverse power flow*), and VSWR is
undefined; the formula would return a negative number. The table then shows **"reverse"**.

**Drive-power share**

$$
q_n = \frac{\lvert w_n \rvert^2}{\lVert \mathbf{w} \rVert^2}, \qquad \lVert \mathbf{w} \rVert^2 = \sum_{n=1}^{N} \lvert w_n \rvert^2
$$

A weakly driven port can show a very large $\lvert \Gamma_n \rvert$ while almost no power is
involved: $\Gamma_n$ is then the ratio of two small numbers. $q_n$ is shown so that such ports
can be recognized.

---

## 3. Array quantities

### 3.1 Scan efficiency

The power accepted by port $n$ is $\lvert w_n \rvert^2 - \lvert b_n \rvert^2$ [K65], [PZ §4.3]. Summed over the array, the
fraction of the incident power that is not returned or coupled back out of the ports is

$$
\eta_{\text{scan}} = 1 - \frac{\lVert \mathbf{S} \mathbf{w} \rVert^2}{\lVert \mathbf{w} \rVert^2} = 1 - \frac{\mathbf{w}^{\mathsf{H}} \mathbf{S}^{\mathsf{H}} \mathbf{S} \mathbf{w}}{\mathbf{w}^{\mathsf{H}} \mathbf{w}}
$$

This holds for any $\mathbf{w}$, including undriven ports (see erratum E3). When every
$w_n \ne 0$ it equals the guide's
$\sum_n \lvert w_n \rvert^2 (1 - \lvert \Gamma_n \rvert^2) / \sum_n \lvert w_n \rvert^2$.

**Bound.** For any weights, $\eta_{\text{scan}} \ge 1 - \sigma_{\max}^2$, where
$\sigma_{\max}$ is the largest singular value of $\mathbf{S}$. On the customer array
$\sigma_{\max} = 0.1884$, so $\eta_{\text{scan}} \ge 96.45\,\%$ (−0.16 dB) whatever the
weights.

### 3.2 Radiation efficiency (`.ffs` input only)

Each `.ffs` file gives the element's accepted and radiated power when it is driven alone, so

$$
\eta_{\text{rad},n} = \frac{P_{\text{rad},n}}{P_{\text{acc},n}}
$$

For the current weights, the tool weights these by the power each port accepts *now*:

$$
\eta_{\text{rad}} = \frac{\sum_n \eta_{\text{rad},n} \, P_{\text{acc},n}(\mathbf{w})}{\sum_n P_{\text{acc},n}(\mathbf{w})}, \qquad P_{\text{acc},n}(\mathbf{w}) = \max\left( \lvert w_n \rvert^2 - \lvert b_n \rvert^2 , \, 0 \right)
$$

This is an approximation: it treats ohmic loss as belonging to each port separately. With
`.txt` pattern exports there is no power data, so $\eta_{\text{rad}}$ is shown as "n/a" and taken as 1.

### 3.3 Effective gain

The tuner's pattern values are **directivity** $D(\theta, \varphi)$: normalized to the power actually
radiated by the array. The effective (realized) gain for the current weights is

$$
G_{\text{eff}}(\theta, \varphi) = D(\theta, \varphi) \cdot \eta_{\text{scan}} \cdot \eta_{\text{rad}}
\quad \Longleftrightarrow \quad
G_{\text{eff}}\,[\text{dBi}] = D\,[\text{dBi}] + 10 \log_{10}\left( \eta_{\text{scan}} \, \eta_{\text{rad}} \right)
$$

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

**Check by two independent routes.** The embedded fields $\mathbf{E}_n$ in a `.ffs` file are
referenced to the element's stimulated power $P_{\text{stim}}$ (0.5 W per element here).
Directly from the fields, the realized gain is therefore

$$
G_r = \frac{4 \pi \, \max_{\theta, \varphi} \left\lVert \sum_n w_n \mathbf{E}_n(\theta, \varphi) \right\rVert^2 / (2 \eta_0)}{\lVert \mathbf{w} \rVert^2 \, P_{\text{stim}}}
$$

This uses no S-parameters at all ($\eta_0 = 376.73$ Ω; $\mathbf{E}$ is the peak amplitude). On the customer
array the two routes agree to 0.012–0.022 dB for uniform, random-phase and random weights
(test `test_two_routes_to_realized_gain`). That is within the 1° quadrature error and the
ports 1–4 S-matrix/pattern mismatch.

> Caution (erratum E8). If patterns normalized to *incident* power were used,
> $\lVert \sum_n w_n \mathbf{E}_n \rVert^2$ would already include scan mismatch. Multiplying by
> $\eta_{\text{scan}}$ again would count it twice.

### 3.4 Pattern / S-parameter consistency check

For `.ffs` input, the tool checks per element that the patterns and the S-matrix describe the
same model. Each element's accepted fraction when driven alone must equal
$1 - \lvert S_{nn} \rvert^2$:

$$
c_n\,[\text{dB}] = 10 \log_{10} \left[ \frac{P_{\text{acc},n} / P_{\text{stim},n}}{1 - \lvert S_{nn}(f_0) \rvert^2} \right]
$$

The levels are $\lvert c_n \rvert \le$ `consistency_minor_db` (ok), up to `consistency_warn_db` (minor), and
above that (warn). The result is shown in the S-Parameters tab readout. On the customer array:
0.000 dB for ports 24–30, and −0.025/−0.050/−0.050/−0.025 dB for ports 1–4.

---

## 4. Mismatch flag

A driven port $n$ is **flagged** when

$$
\lvert \Gamma_n \rvert \ge \Gamma_{\text{th}} = \frac{\text{VSWR}_{\text{th}} - 1}{\text{VSWR}_{\text{th}} + 1}
\qquad \text{and} \qquad q_n \ge q_{\min}
$$

$\text{VSWR}_{\text{th}}$ is `sparams.vswr_flag_threshold` (3 → $\Gamma_{\text{th}} = 0.5$) and
$q_{\min}$ is `sparams.flag_min_port_power_frac` (1 %). Both are editable in the tab. The test
is on $\lvert \Gamma_n \rvert$, so a port with $\lvert \Gamma_n \rvert > 1$ (reverse power) is
always caught. The VSWR formula would return a
negative number and miss it.

| Level | Meaning |
|---|---|
| GREEN | no driven port reaches $\Gamma_{\text{th}}$ |
| AMBER | only ports below the drive floor reach $\Gamma_{\text{th}}$: informational, little power involved |
| RED | at least one port with $q_n \ge q_{\min}$ reaches $\Gamma_{\text{th}}$; the ports are named |

The headline figure for "how much power is lost to mismatch" is $\eta_{\text{scan}}$, not the
worst $\lvert \Gamma_n \rvert$.

---

## 5. Corporate-feed view

This is only meaningful if **one passive divider feeds all ports** with these weights.
Model it as matched at every port, with isolated outputs, and reciprocal. Its transmission
to the antennas is then $\mathbf{t} = \mathbf{w} / \lVert \mathbf{w} \rVert$, with
$\sum_n \lvert t_n \rvert^2 = 1$. The wave returning to the common port per unit incident wave is

$$
\Gamma_{\text{total}} = \mathbf{t}^{\mathsf{T}} \mathbf{S} \, \mathbf{t} = \frac{\mathbf{w}^{\mathsf{T}} \mathbf{S} \mathbf{w}}{\mathbf{w}^{\mathsf{H}} \mathbf{w}},
\qquad
Z_{\text{total}} = Z_0 \, \frac{1 + \Gamma_{\text{total}}}{1 - \Gamma_{\text{total}}}
$$

The numerator uses a plain transpose (reciprocity), the denominator the conjugate transpose.

The power budget per unit power into the common port is:

| Where it goes | Fraction |
|---|---|
| back to the source (common-port mismatch) | $\lvert \Gamma_{\text{total}} \rvert^2$ |
| absorbed in the divider's isolation resistors | $\lVert \mathbf{S} \mathbf{t} \rVert^2 - \lvert \Gamma_{\text{total}} \rvert^2$ ($\ge 0$ by Cauchy–Schwarz) |
| accepted by the antennas | $1 - \lVert \mathbf{S} \mathbf{t} \rVert^2 = \eta_{\text{scan}}$ |

The tab shows the **common-port match** $1 - \lvert \Gamma_{\text{total}} \rvert^2$ and the
**divider-absorbed share**. The common-port match is $\ge \eta_{\text{scan}}$ always, so it is *not* the array's efficiency (E2).

---

## 6. Scan-blindness assessment (steering sweep)

Scan blindness is the condition where, at specific scan angles, $\lvert \Gamma_n \rvert \to 1$ and the array stops
radiating in that direction. In printed arrays it is caused by a surface wave [PS84]. It is a
**dip versus scan angle**, not a fixed VSWR level, so the tool sweeps the beam. The
**"Scan sweep…"** button does the following:

1. builds the grid $\theta_0$ = 0 : `sweep_theta_step_deg` : `sweep_theta_max_deg` and
   $\varphi_0$ = 0 : `sweep_phi_step_deg` : < 360°;
2. for each direction, keeps the **current amplitude taper** $a_n = \lvert w_n \rvert$ and steers
   with phase only, using the measured element fields:
   $w_n(\theta_0, \varphi_0) = a_n \, e^{-j \arg E_n(\theta_0, \varphi_0)}$.
   This is correct for irregular arrays and CST-referenced phases, with no element positions
   needed. With the "total" polarization selected, $E_n$ is the component with the larger
   $\sum_n \lvert E_n \rvert^2$ in that direction;
3. evaluates sections 2–4 at each direction.

It shows:
- a map of the **worst VSWR over the ports above the drive floor**. Its colour scale tops out
  at the flag threshold, with a contour where it is reached, '+' at the current beam peak and
  'x' at the worst point;
- **$\eta_{\text{scan}}$ vs $\theta_0$** on the $\varphi_0$ = 0/45/90/135° cuts and the worst over $\varphi_0$;
- **$\lvert \Gamma_n \rvert$ vs $\theta_0$** for a chosen element.

The summary gives the worst point, the minimum $\eta_{\text{scan}}$, and the **solid-angle
fraction** of the scan cone above the threshold. Each grid cell is weighted by
$\sin \theta_0$, and the $\theta_0 = 0$ row by the area of its polar cap.

This is a finite-array, single-frequency assessment from the S-matrix at $f_0$. In an array of
11 elements a true blindness would appear as a smoothed dip, not a sharp null.

---

## 7. Worked example: `data/irregular_4_on_beast` at 2.4 GHz

11 elements (CST ports 1–4 and 24–30). The values are those produced by the tests.

| Quantity | Uniform weights | w = [1 1 0.1 1 0 … 0] (ports 1–4 only) |
|---|---|---|
| $\eta_{\text{scan}}$ | 99.406 % (−0.026 dB) | 99.090 % |
| $\eta_{\text{rad}}$ | 99.176 % | 99.201 % |
| effective-gain offset | −0.062 dB | −0.075 dB |
| worst driven port | 2 [3]: $\lvert \Gamma \rvert$ = −19.6 dB, VSWR 1.23 | 2 [3]: $\lvert \Gamma \rvert$ = 1.385, reverse power |
| flag (VSWR 3, floor 1 %) | GREEN | AMBER (port 3 carries 0.33 % of the drive) |
| $\Gamma_{\text{total}}$ | 0.0525 ∠ −46.7° | 0.0373 ∠ −36.4° |
| common-port match / divider-absorbed | 99.724 % / 0.318 % | 99.861 % / 0.771 % |

The steering sweep with a uniform taper over the 0–60° cone gives:
- worst VSWR 1.585 at $\theta_0$ = 46°, $\varphi_0$ = 25°;
- minimum $\eta_{\text{scan}}$ 98.38 % at $\theta_0$ = 60°, $\varphi_0$ = 315°;
- 0 % of the cone above VSWR 3.

There is **no scan-blindness risk** at 2.4 GHz. That is consistent with the strongest coupling
being −22.5 dB (ports 1–4) and with the $\sigma_{\max}$ bound of section 3.1. Directivity of the uniform
array is 19.86 dBi, and the effective gain is 19.79 dBi.

---

## 8. Configuration keys (`sparams:` section of the YAML)

All keys are required when an `.sNp` file is present; a missing key is an error naming it.

| Key | Meaning |
|---|---|
| `freq_unit_override` | `null` to use the file's unit, or `"Hz"`/`"kHz"`/`"MHz"`/`"GHz"` |
| `pattern_frequency_hz` | $f_0$ for `.txt` patterns (`.ffs` carry their own); `null` otherwise |
| `vswr_flag_threshold` | $\text{VSWR}_{\text{th}}$ of section 4 (> 1) |
| `flag_min_port_power_frac` | $q_{\min}$ of section 4 (0–1) |
| `consistency_minor_db`, `consistency_warn_db` | levels of section 3.4 |
| `sweep_theta_max_deg`, `sweep_theta_step_deg`, `sweep_phi_step_deg` | sweep grid of section 6 |

---

## 9. Corrections to the customer's guide

Page and section numbers refer to the 3-page PDF. The *beast* numbers use ports 1–4 of
`data/irregular_4_on_beast` at 2.4 GHz; each one is a regression test in `test_sparams.m`.

**Correct as written:** §2.A $\Gamma_{\text{active}}$, §2.B $Z_{\text{active}}$, and the §2.D VSWR formula for $\lvert \Gamma \rvert < 1$.
The unstated assumption A0 (section 1) applies to all of it.

| # | Where | Guide | Correct | Why / evidence |
|---|---|---|---|---|
| E1 | §2.E (p. 2), §4 (p. 3) | $\Gamma_{\text{total}} = \mathbf{W}^{\mathsf{T}}\mathbf{S}\mathbf{W} / \mathbf{W}^{\mathsf{T}}\mathbf{W}$ | $\mathbf{W}^{\mathsf{T}}\mathbf{S}\mathbf{W} / \mathbf{W}^{\mathsf{H}}\mathbf{W} = \sum_n \sum_m w_n S_{nm} w_m / \sum_n \lvert w_n \rvert^2$ | Derivation in section 5. For the guide's own example $\mathbf{w} = [1, e^{-j45°}, e^{-j90°}, e^{-j135°}]$, $\mathbf{W}^{\mathsf{T}}\mathbf{W} = 1 - j - 1 + j = 0$. *Beast:* with a 44° step the guide's form gives $\lvert \Gamma_{\text{total}} \rvert = 1.14 > 1$, which is impossible for a passive network; the corrected value is 0.028. |
| E2 | §2.E, §4 | $\eta_{\text{total}} = 1 - \lvert \Gamma_{\text{total}} \rvert^2$ is the efficiency | it is only the common-port match | A divider matched at all ports and reciprocal cannot be lossless [PZ Ch. 7]; the isolation resistors absorb $\lVert \mathbf{S}\mathbf{t} \rVert^2 - \lvert \Gamma_{\text{total}} \rvert^2$ [PZ §7.3], [UT23]. *Beast:* $\eta_{\text{total}}$ = 0.99924 vs $\eta_{\text{scan}}$ = 0.99539. |
| E3 | §2.C (p. 1, p. 3) | $\eta_{\text{scan}} = \sum a_n^2 (1 - \lvert \Gamma_n \rvert^2) / \sum a_n^2$ | $1 - \lVert \mathbf{S}\mathbf{w} \rVert^2 / \lVert \mathbf{w} \rVert^2$ | The guide drops power coupled into undriven ports ($w_n = 0$, where $\Gamma_n$ is undefined). *Beast, $\mathbf{w} = [1, 1, 0, 1]$:* guide 0.99698, correct 0.99002. |
| E4 | §2.D (p. 1) | flag if $\text{VSWR}_{\max} > 3$ | flag if $\lvert \Gamma_n \rvert \ge \Gamma_{\text{th}}$, ports above a drive floor | $\lvert \Gamma_n \rvert > 1$ makes the formula negative: *beast, $\mathbf{w} = [1, 1, 0.1, 1]$:* $\lvert \Gamma_3 \rvert = 1.385$ → VSWR −6.2, **no flag**. Weak ports give false alarms: $w_3 = 0.03$ → $\lvert \Gamma_3 \rvert = 4.76$ with $\eta_{\text{scan}}$ = 0.990. |
| E5 | §2.D | VSWR > 3 indicates scan blindness | blindness is $\lvert \Gamma \rvert \to 1$ / an $\eta_{\text{scan}}$ dip at specific scan angles | Surface-wave mechanism [PS84]; active element gain $\propto 1 - \lvert \Gamma(\theta) \rvert^2$ [P94]. It needs a sweep (section 6). |
| E6 | §1 (p. 1) | phase "in degrees" inside $e^{j\varphi}$ | $\varphi$ in radians | $e^{-45j} = 0.525 - 0.851j$, not $0.707 - 0.707j$. |
| E7 | §4 (p. 2) | −45° step steers a ULA to 30° | needs $d = \lambda/4$ | Progressive phase $-k d \sin \theta_0$ [BAL Ch. 6]; at $d = \lambda/2$ the step is −90°. |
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
