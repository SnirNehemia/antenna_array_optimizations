# The jammer map

![Gap MVDR's map: the loss to no jammer in MER, for a jammer at every direction, the signal at θ 30°, φ 0°.](figures/plot_map_gap.png)

![The oracle's map on the same scale: the array's own limit.](figures/plot_map_oracle.png)

## What it is for

Where a jammer hurts, when nobody knows where it will come from. One map per method gives the
loss for a jammer at every direction around the array, with the signal where Setup puts it.
The summary beside it gives each array a few numbers to compare designs by: how much of the sky
is safe, and how bad the rest is.

## What it shows

One map per column (gap MVDR, max SINR, the [[oracle]], the [[plain beam]]): the jammer's φ
(φj) across, its θ (θj) up, in the CST convention. Each square is one jammer direction of the map's grid,
coloured by the median over the [[hardware build|builds]] of the chosen measure, from a
[[preview]] (the steady state of a continuous jammer). The signal is the circle; the line around
it is its [[guard sector]], where no method can null a jammer without losing the signal. On an
array that cannot tell θ from 180° − θ (the [[theta mirror]]), a diamond and a dotted line mark
the signal's mirror and its sector too. A blank square was not computed (a cancelled map).

Near the poles the squares look wide but cover little sky: the whole row at θ = 0° is one
direction. The summary weighs each square by the patch of sky it stands for, so the poles count
for what they cover.

## The controls

- **array:** which array's maps. Before a map it lists Setup's arrays; a map runs all of them, and
  the summary table lists every one.
- **loss to** and **metric:** the loss to the [[no-jammer reference]] (the default) or to the
  oracle, in [[MER]] or [[output SINR]] (dB); or the rate in Mb/s. The table follows the choice.
- **colour scale:** *automatic* (losses from 0 to the methods' largest outside the guard sector,
  at least 6 dB; rates from 0 to the link's top rate), or the **min** and **max** typed, kept
  apart for dB and Mb/s. All the maps share it. The guard sector and the plain beam usually run
  off the automatic scale (the darkest colour); their numbers are in the panels below.
- **Hover** over a square: the panels under the maps show the jammer's direction and its angle to
  the signal; every method's value, coloured by size (under 1 dB, under 3 dB, more); the [[MER]]
  with no jammer; and a note, for example that the direction is inside the guard sector.
- **Click** a square: after a confirmation, the map's signal, SNR, JNR and this jammer direction
  go into Setup and run as a single run, with Setup's jammer, to see the packets behind the
  number.
- **leave out the guard sector:** the summary without each array's guard sector. The maps still
  show it.
- **Export CSV** writes one row per array and direction; **Export HTML** a report with the
  settings, the summaries and the maps for the loss to no jammer, the loss to the oracle and the
  rate.

## How to read it

- **The oracle's map is the array's own limit** with the loss to no jammer: the best any fixed
  weights could do knowing the jammer. Where it is dark, the array cannot separate the jammer
  from the signal there; no algorithm fixes that, the array's design does (a larger aperture
  narrows the dark patch around the signal; a front-to-back difference breaks the mirror).
- **A method's map against the oracle's** shows what the method itself costs. In the pictures
  (irregular_array_4, SNR 20 dB, JNR 30 dB, a 5° grid) gap MVDR stays within 0.03 dB of the
  oracle over 90 % of the sky; max SINR pays its loading almost everywhere, 2.6 dB at the median
  direction.
- **The summary compares designs:** the share of the sky within 1 dB and 3 dB of no jammer, the
  median loss, and the worst 10 % (the loss 90 % of the sky stays under), every number weighted
  by solid angle. Make the map once per candidate array, at the SNR and JNR you design for, and
  compare the rows. The two example arrays, with gap MVDR at those settings:

  | Array | ≤ 1 dB | ≤ 3 dB | median | worst 10 % | guard sector |
  |---|---|---|---|---|---|
  | irregular_array_4 | 80 % | 97 % | 0.36 dB | 1.52 dB | 0.9 % of the sky |
  | patchs_with_monopoles | 70 % | 87 % | 0.44 dB | 3.85 dB | 7.8 % of the sky |

  The second array's wider beam (a guard sector of 32° against 11°) costs it most of the
  difference; without the guard sectors the two are 81 % and 76 % within 1 dB.
- **One map is one SNR, one JNR and one signal direction.** A stronger jammer widens the dark
  patches; move the signal to see another part of the coverage.
- **A preview** is a continuous jammer at steady state; simulate the directions that matter (click
  them). Its accuracy is on the [Validation](validation.html#the-preview-s-accuracy) page.

## Definitions

[[jammer map]], [[guard sector]], [[theta mirror]], [[preview]], [[oracle]],
[[no-jammer reference]], [[plain beam]], [[hardware build]], [[MER]], [[output SINR]].
