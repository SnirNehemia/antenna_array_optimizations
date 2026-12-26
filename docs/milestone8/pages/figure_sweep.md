# The SNR × JNR maps

![The preview sweep for gap MVDR: the loss to the oracle in MER, per cell.](figures/plot_sweep_gap.png)

![The same cells for max SINR, on the same colour scale.](figures/plot_sweep_max.png)

## What it is for

The methods compared over every SNR and JNR at once: where each one works, and where it loses.

## What it shows

One map per method, side by side: SNR up, [[JNR]] across, each named for what it refers to (the
[[power reference]]: per port, or at an isotropic antenna), one [[cell]] per pair of
values from the sweep's two lists. Each cell is coloured by, and labelled with, the **median
over its runs** of the chosen measure. The runs of a cell are its seeds (with their
[[hardware build|builds]]) for every direction pair of the sweep, pooled
([direction pairs](user_guide.html#direction-pairs)). The title says
*(preview)* for the analytic [[preview]]. An empty cell has no finished run (a cancelled sweep).

## The controls

- **array:** which array's maps.
- **metric** and **loss to:** the loss to the [[oracle]] or to the [[no-jammer reference]], in
  [[MER]] or [[output SINR]] (dB); or, with **metric** at *rate*, the rate in Mb/s, chosen by
  **rate**: the mean per-packet rate (the throughput) or the rate at the median MER.
- **colour scale:** *automatic* (losses from 0 to the largest loss, at least 6 dB; rates from 0
  to the link's top rate), or the **min** and **max** typed. The chosen scale is kept apart for
  the dB views and the Mb/s view, for the session; both maps always share it.
- **Hover** over a cell: the line under the maps gives all its numbers, max SINR's $L$ included.
- **Click** a cell: after a confirmation, its SNR, JNR, what they refer to, and its direction pair go into Setup and run
  as a single run, to see the packets behind the number. With several pairs, you choose one.
- **Export HTML** writes a report: the settings, the warnings, and for every array the loss to
  the oracle, the loss to no jammer and the mean rate, on the colour scales in use.

## How to read it

- **For losses**, white is no loss and darker is worse; **for rates**, brighter is higher.
- **Compare the maps cell by cell.** In the pictures gap MVDR stays within 0.1 dB of the oracle in
  every cell. Max SINR loses most where the jammer is moderate (JNR 5 to 10 dB, where it meets
  the loading: the lower edge of its [[loading window]]) and at the top of the SNR range.
- **To compare arrays**, set *SNR and JNR refer to* to **isotropic** in Setup > Power, show the **rate**, and
  switch **array**: the same cell is then the same incoming signal and jammer for both. Per port, the
  same cell gives the weaker array a stronger signal
  ([Which choice answers which question](user_guide.html#which-choice-answers-which-question)). The loss
  views compare each array with itself, so they hide gain.
- **A fixed colour scale** makes two sweeps comparable (for example 0 to 3 dB), or brings out
  small differences that the automatic scale washes out.
- **A preview** is a steady-state estimate with a continuous jammer; simulate the cells that
  matter. Its accuracy is on the [Validation](validation.html#the-preview-s-accuracy) page.
- **Max SINR loading per cell** (left): *as in Setup* uses Setup's loading in every cell, as a
  deployment would (the rule at the SNR top, or the value set there); *rule at each SNR* sets it
  at each cell's own SNR, as if the SNR were known. The line under the choice gives $L$, and the
  hover line each cell's ([User guide](user_guide.html#max-sinr-s-loading-in-a-sweep)).

## Definitions

[[cell]], [[run]], [[preview]], [[power reference]], [[port SNR]], [[JNR]], [[MER]], [[output SINR]], [[oracle]],
[[no-jammer reference]], [[rate table]], [[loading window]].
