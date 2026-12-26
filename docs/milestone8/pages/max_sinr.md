# Max SINR and its loading

Max SINR learns from everything the array receives, signal included, so it works on any link,
also one that never goes quiet. Because the signal is in its estimate, an error in the array
model makes it cancel part of the signal. A [[diagonal loading]] prevents that, and the right
loading depends on the link's SNR and on how well the units are calibrated. This page explains
the method, why the loading sits in a window, the rule that sets it, and what it costs to set it
wrong. The bench runs max SINR on its own (`methods.max_sinr`) and inside
[Gap MVDR](gap_mvdr.html)'s [[per-packet check]].

The code is `methods/max_sinr_init.m`, `methods/max_sinr_step.m` and `methods/loading_rule.m`:

```
state = max_sinr_init(model, params)
[weights, state, info] = max_sinr_step(state, buffer, model, params)
[L, eps2] = loading_rule(n_elements, element_spread, assumed, snr_top_db)
```

---

## The method

Every sample of the [[buffer]] (the idle time and the packet) goes into the
[[covariance]], with the [[forgetting factor]] $\lambda$:

$$
\mathbf{R} \gets \lambda\,\mathbf{R} + (1-\lambda)\,\frac{1}{n}\mathbf{X}\mathbf{X}^{H}
\qquad
\mathbf{w} = \frac{(\mathbf{R} + L\sigma^2\mathbf{I})^{-1}\mathbf{e}_s}{\mathbf{e}_s^{H}(\mathbf{R} + L\sigma^2\mathbf{I})^{-1}\mathbf{e}_s}
$$

$\mathbf{e}_s$ is the model's [[steering vector]] toward the signal, $\sigma^2$ the
[[noise floor]] of $\mathbf{R}$ and $L$ the loading in noise floors. With a perfect model this is
the [[MVDR]] solution on the full covariance (also called MPDR), and it gives the highest output
SINR of any weight vector: hence the name.

---

## Why the loading is mandatory: signal cancellation

The hardware's true steering $\mathbf{t}_s$ differs a little from the model's $\mathbf{e}_s$:
every unit has its own phase, gain and pattern errors ([[calibration error]]). The
[[steering mismatch]]

$$
\varepsilon^2 = 1 - \frac{\lvert \mathbf{e}_s^{H}\mathbf{t}_s \rvert^2}{\lVert\mathbf{e}_s\rVert^2\,\lVert\mathbf{t}_s\rVert^2}
$$

is the share of the signal that arrives outside the look direction. The solver cannot tell it
from interference arriving beside the signal, so it cancels it, and with it part of the signal:
the [[signal cancellation]] (self-nulling) described by Cox for a mismatched MVDR. With
$y = N\cdot\text{SNR}/(1+L)$, the signal's SINR loss is about

$$
10\log_{10}\left(1 + \varepsilon^2 y^2\right)\ \text{dB}
$$

It grows with the SNR: the stronger the signal, the more of it the solver sees as interference.
The loading raises a floor of $(1+L)\,\sigma^2$ under every direction: whatever is weaker than
the floor is left alone, whatever is stronger is nulled.

---

## The loading window

Two things sit on either side of that floor, in noise-floor units:

- the **signal cancellation level**, about $\varepsilon N\,\text{SNR}$: the loss above reaches 3 dB when $1 + L = \varepsilon N\,\text{SNR}$, half-way in
  dB between the signal $N\,\text{SNR}$ and its mismatched part $\varepsilon^2 N\,\text{SNR}$;
- the **jammer**, at about $N\,\text{JNR}$ (its eigenvalue). Its null depth is
  $-20\log_{10}\left(1 + N\,\text{JNR}/(1+L)\right)$ dB, so every 10 dB of extra loading costs
  about 20 dB of null depth.

The loading must sit in the [[loading window]], above the signal cancellation level and
below the jammer. When the two are at the same level (strong link, weak jammer, calibration errors) the
window is closed and no loading avoids a loss.

![The loading window for irregular_array_4 with the signal at θ = 30°, φ = 0°, at the shipped calibration errors and SNR 20 dB (the Loading calculator tab draws the same plot). The loading set by the rule sits on the signal cancellation level; the window, shaded, is open wherever the jammer is above it.](figures/max_sinr_window.png)

![The loss against the oracle as a function of the loading L, computed exactly on irregular_array_4 with one simulated hardware build (signal θ = 30°, jammer θ = 75°, CW jammer at the carrier). Too little loading cancels the signal, too much lets the jammer through; the best loading moves with the SNR and the JNR. The dot marks the rule's L for each SNR.](figures/max_sinr_loading.png)

---

## The loading rule

The bench sets $L$ on the window's lower edge for the highest SNR the link expects:

$$
L = \varepsilon\,N\,\text{SNR}_{\text{top}}
$$

$\varepsilon$ comes from the calibration accuracy of the units, with no fitted constant. For
independent per-element errors of RMS phase $\phi$ (radians), RMS gain $g$ (dB) and pattern noise
$\sigma_p$ (dB), the expected mismatch toward the signal is

$$
\varepsilon^2 = \left(1 - \frac{s}{N}\right)\left(\phi^2 + \left(\frac{\ln 10}{20}\,g\right)^2 + 10^{\sigma_p/10}\right)
\qquad
s = \frac{N\sum_n \lvert e_n\rvert^4}{\left(\sum_n \lvert e_n\rvert^2\right)^2}
$$

$s$ is the [[element spread]] toward the signal: 1 when every element receives the direction
equally, up to $N$ when one element does all the receiving. An error common to all elements is
no mismatch, so the more unequal the elements, the less of the error counts.

| | irregular_array_4 | patchs_with_monopoles |
|---|---|---|
| Elements $N$ | 8 | 6 |
| Element spread $s$ | 1.0 | 4.9 (one or two elements dominate) |
| $\varepsilon^2$ at the shipped errors, formula, median over directions | −23.9 dB | −30.5 dB |
| $\varepsilon^2$, Monte Carlo over simulated builds (the studies) | −23.5 dB | −29.6 dB |
| $L$ at $\text{SNR}_{\text{top}} = 20$ dB, formula / studies | 51 / 53.5 | 18 / 19.9 |

Over 7 arrays at half, one and two times these errors, the formula is within 0.13–0.51 dB
(median over directions) and 0.35–0.76 dB (90th percentile) of the mismatch averaged over 20
simulated builds. One build can differ much more: a real unit's mismatch is a draw, the formula
its expected value. The Loading calculator runs this Monte-Carlo check on your array.

**The SNR here is per port**, because the loading works on what the ports receive. When the SNR and JNR
refer to an isotropic antenna ([[power reference]]), the bench converts the SNR top first:
$\text{SNR}_{\text{top}} + G$, with $G$ the array's mean element gain toward the signal. So an array
with more gain gets more loading, as its stronger signal needs, and is not penalised for its gain. All the
numbers on this page are per port.

**Why the lower edge.** The best loading sits inside the window and rises with the JNR, which
the rule cannot know in advance. The edge keeps the deepest null for the weakest jammer worth
nulling, at the price of a small, one-sided regret. Measured against the best loading in each
SNR × JNR cell (2026-11 loading study, 7 arrays, packet covariance): the rule's median cell is
within 1.6 dB of the best loading and its worst within 4.2 dB; at half or twice the calibration
error, within 3.5–3.9 dB in the worst cell, where a single fixed constant lost up to 7.8 dB. On
irregular_array_4 the rule was below the best loading in 23 of 24 packet cells (median regret
1.3 dB); on patchs_with_monopoles it was centred (0.1 dB).

**No assumed error, no rule.** With all assumed errors zero the rule gives $L = 0$, which leaves
max SINR unprotected; the bench refuses it and asks for a loading value
(`methods.max_sinr_loading.source: value`).

---

## What a wrong setting costs

From the same loading study (packet covariance; the delivered whole-buffer version was not
re-run on this grid, so read these as the relative cost of a wrong setting):

| Setting | Median cell | Worst cell |
|---|---|---|
| SNR configured 10 dB too **low**: loading too light, the signal is cancelled | 8–15 dB | 17–30 dB |
| SNR configured 10 dB too **high**: loading too heavy, weak jammers are nulled less | 0.1–1.1 dB | 11–18 dB |
| The top of a 10 dB SNR range, link anywhere in it | 0.3–0.4 dB | 3.8–5.8 dB (top 20 dB); 12 dB (top 30 dB) |
| Loading set for calibration errors, hardware in fact perfect | 0.1 dB | 17.5 dB |
| Hardware with twice the assumed error | 4.1 dB | |

Under-estimating the SNR is the expensive mistake, so **configure the top of the expected SNR
range** (`snr_top_db`). The calibration figures matter as much: ask for the units' phase and
gain spread and pattern error.

---

## Measured performance

Median loss against the [[oracle]], the delivered method (whole buffer, the rule's exact $L$):

| Case | Loss |
|---|---|
| irregular_array_4, SNR 20, calibration errors, CW jammer, JNR −5 / 0 / 5 / 10 / 20 / 40 | 2.95 / 3.79 / 5.66 / 6.39 / 3.45 / 2.27 dB |
| Both arrays, continuous jammers of every spectrum, calibration errors, SNR 5 | 0.2–1.2 dB |
| The same at SNR 20 | 1.2–6.6 dB |
| [[chirp jammer\|Chirp jammer]] (20 MHz in 9 µs), both arrays, SNR 5 and 20, JNR 10, 20 and 40 | up to 5.7 dB, as a CW tone or a barrage in the same cells (6.3 and 5.6 dB) |
| Continuous CW jammer at SNR 25 and 30 | up to 9.6 and 15 dB |

On clean hardware the lightest loading is always the best one (loading study): the loss above is
the price of calibration error at high SNR, where [Gap MVDR](gap_mvdr.html) holds 0.3 dB.

## Where it fails

- **Strong links on imperfect hardware**, above: the loss grows with the SNR.
- **A wrong SNR or calibration figure**, above.
- **The closed window**: SNR 20 and JNR 5–10 with calibration errors, where every loading lost
  5–7 dB in the loading study.
- **Memory.** Like gap MVDR it forgets with $\lambda = 0.9$; a jammer that switches on is nulled
  as its eigenvalue rises above the loading floor in $\mathbf{R}$.
