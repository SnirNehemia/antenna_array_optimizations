# The estimated loss

![The estimated loss of both methods against the JNR, at the loading of the rule.](figures/plot_loss.png)

## What it is for

A rough idea of what the loading costs, before any simulation: where in JNR max SINR loses, and
how much.

## What it shows

The estimated loss to the [[oracle]] (dB) against the JNR per port, at the **actual SNR**, for
max SINR at the loading $L$ (orange) and for gap MVDR (blue, loading 1, no signal learned). The
estimate puts the jammer in an average sidelobe ($1/N$ of the beam's gain):

$$
\text{loss} = 10\log_{10}\frac{1 + \varepsilon^2(2y + y^2) + \text{JNR}\left(\frac{1 + L}{1 + L + N\,\text{JNR}}\right)^2}{1 - \varepsilon^2},
\qquad y = \frac{N\,\text{SNR}}{1 + L}
$$

The $\varepsilon^2$ term is the [[signal cancellation]] (max SINR only); the JNR term is the
jammer the loading lets through.

## How to read it

- **The bump** sits where the jammer crosses the loading (the window's edge): a jammer just
  strong enough to hurt, not strong enough to be nulled through the loading.
- **On the right**, the jammer is nulled and the loss settles at the level the signal cancellation costs.
- **Gap MVDR's line** stays near 0: it learns no signal, so it can load lightly.
- **At the SNR top**, the right-hand level is about 3 dB: the rule puts the loading on the
  signal cancellation level, where that term alone costs 3 dB. That is the price of nulling weak jammers;
  a heavier loading lowers it but nulls them less.
- It is a **schematic**, not a prediction for your array: a real jammer sits in a particular
  sidelobe, not an average one, and does better or worse. The measured max SINR losses on
  irregular_array_4 at SNR 20 are 2.3–6.4 dB ([Max SINR](max_sinr.html#measured-performance)).
  The [single run](figure_packets.html) and the [sweep](figure_sweep.html) give the real
  numbers.

## Definitions

[[diagonal loading]], [[signal cancellation]], [[steering mismatch]], [[loading window]],
[[oracle]], [[JNR]]. The model behind it: [Max SINR](max_sinr.html).
