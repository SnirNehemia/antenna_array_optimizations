# The jammer map

![Gap MVDR on irregular_array_4, SNR and JNR at an isotropic antenna: the MER for a jammer at every direction, the signal at θ 30°, φ 0°.](figures/plot_map_level_1.png)

![Gap MVDR on patchs_with_monopoles, in the same incoming signal and jammer, on the same colour scale.](figures/plot_map_level_2.png)

## What it is for

Where a jammer hurts, when nobody knows where it will come from. One map per method gives the
link's quality for a jammer at every direction around the array, with the signal where Setup puts
it. The summary beside it gives each array a few numbers to compare designs by.

**First choose what to compare: SNR and JNR refer to** (the [[power reference]], the same setting as
in Setup > Power).

| SNR and JNR refer to | Use it to compare | What the map's SNR and JNR are | Opens on |
|---|---|---|---|
| **isotropic** | **arrays** | what a lossless isotropic antenna (0 dBi) would receive at the array's place: the same incoming signal and jammer for every array. Each adds its own element gain toward the signal and toward each jammer direction | the level (MER) |
| **per port** (as shipped) | **algorithms** | what one element port receives: the same for every array, from every direction | the loss to no jammer |

Per port divides the element gain out. That puts the methods under the same conditions at every
direction, but it hides part of the array: gain toward the signal earns nothing, and neither does
low gain toward the jammer, such as a good front-to-back ratio. Do not choose an array by it.
[Which choice answers which question](user_guide.html#which-choice-answers-which-question) has the
full reasoning and an example.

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

**The element gain** is the mean realized gain of the array's elements in a direction, in the
component Setup reads, from the CST exports. With isotropic levels the levels per port are

$$
\text{SNR}_{\text{port}} = \text{SNR} + G(\theta_s, \phi_s)
\qquad
\text{JNR}_{\text{port}} = \text{JNR} + G(\theta_j, \phi_j)
$$

Max SINR's loading follows: when the [[loading rule]] sets it, its SNR top is read at the isotropic antenna too, so
an array is not penalised for its own gain. A loading set as a value is used as it is.

## The controls

- **SNR and JNR refer to** (left): per port or isotropic, as above. The line under it says what the
  choice is for, and the SNR and JNR fields name it. It is Setup > Power's setting: it changes there too.
- **array:** which array's maps. Before a map it lists Setup's arrays; a map runs all of them, and
  the summary table lists every one.
- **show** and **metric:** the level itself, its loss to the [[no-jammer reference]] or its loss to
  the oracle, in [[MER]] or [[output SINR]] (dB); or the rate in Mb/s. The table follows the choice.
  A loss compares each array with itself, so use the level to compare arrays.
- **colour scale:** *automatic* (losses from 0 to the methods' largest outside the guard sector,
  at least 6 dB; levels on one scale for every array of the map, up to the best level with no
  jammer; rates from 0 to the link's top rate), or the **min** and **max** typed, kept apart for
  losses, levels and rates. All the maps share it. The guard sector and the plain beam usually run
  off the automatic scale (the darkest colour); their numbers are in the panels below.
- **Hover** over a square: the panels under the maps show the jammer's direction and its angle to
  the signal; every method's value, coloured by size (under 1 dB, under 3 dB, more); the [[MER]]
  with no jammer; and a note: with isotropic levels the element gain and the JNR per port there, and
  whether the direction is inside the guard sector.
- **Click** a square: after a confirmation, the map's signal, this jammer direction and the map's
  SNR, JNR and what they refer to go into Setup and run as a single run, with Setup's jammer and
  loading, to see the packets behind the number.
- **The arrays' table** (left, above the summary): one row per array before any jammer: its
  [[array gain]] and mean element gain toward the signal, its MER with no jammer, its guard sector.
  Per port, the gains are shown but the MER does not include them.
- **leave out the guard sector:** the summary without each array's guard sector. The maps still
  show it.
- **Export CSV** writes one row per array and direction; **Export HTML** a report with the
  settings, the summaries and the maps for the level, the loss to no jammer, the loss to the oracle
  and the rate.

## Comparing arrays (isotropic, level)

Add the candidates in Setup > Arrays, choose *isotropic* and make one map. The two example arrays with gap MVDR, SNR
20 dB and JNR 30 dB at an isotropic antenna, a 5° grid:

| Array | array gain toward the signal | mean element gain | no jammer | top rate | median | worst 10 % |
|---|---|---|---|---|---|---|
| irregular_array_4 | 15.9 dBi | 6.9 dBi | 36.8 dB | 100 % | 36.4 dB | 35.3 dB |
| patchs_with_monopoles | 7.5 dBi | −0.3 dBi | 28.4 dB | 88 % | 27.9 dB | 24.7 dB |

- **no jammer** is the MER the array reaches without a jammer: its elements' gain toward the signal,
  and their number.
- **top rate** is the share of the sky at the link's top rate; **median** and **worst 10 %** are the
  MER that half and 90 % of the sky reach.
- irregular_array_4 is 8.5 dB better at the median direction. Its loss to no jammer is much like the
  other's (below), so nearly all of that is gain toward the signal: 7.2 dB from the elements' gain,
  which only isotropic levels show, and 1.2 dB from having 8 elements against 6.
- **Low element gain toward a jammer** helps most where the null is not deep: with the plain beam,
  and with max SINR. Gap MVDR nulls a strong jammer whatever its level, so there its map shows
  mostly the array's gain toward the signal and the directions it cannot separate from it.
- **patchs_with_monopoles is a V/m export**: its gain assumes CST's default 0.5 W input, and a warning
  says so. If the simulation used another power, its row moves by the difference, dB for dB.
- **Isotropic assumes** the same receiver noise at every port, stronger than the noise from outside.
- The jammer is taken in the component Setup reads. What the elements receive in the other
  polarization is not counted.

## Reading the losses

![Per port, gap MVDR on irregular_array_4: the loss to no jammer in MER.](figures/plot_map_gap.png)

![The oracle's map on the same scale: the array's own limit.](figures/plot_map_oracle.png)

- **The oracle's map is the array's own limit** with the loss to no jammer: the best any fixed
  weights could do knowing the jammer. Where it is dark, the array cannot separate the jammer
  from the signal there; no algorithm fixes that, the array's design does. A larger aperture
  narrows the dark patch around the signal. The mirror goes when the elements differ from each other
  between front and back; a front-to-back ratio all of them share does not remove it, but with isotropic
  levels it shows as a weaker jammer there.
- **A method's map against the oracle's** shows what the method itself costs. In the pictures
  (per port, irregular_array_4, SNR 20 dB, JNR 30 dB, a 5° grid) gap MVDR stays within 0.03 dB of the
  oracle over 90 % of the sky; max SINR pays its loading almost everywhere, 2.6 dB at the median
  direction.
- **A loss hides gain.** It is measured from each array's own level without a jammer, so a weak array can
  have a small loss. Compare arrays by the level, above.
- **The summary of a loss** gives the share of the sky within 1 dB and 3 dB of no jammer, the
  median loss, and the worst 10 % (the loss 90 % of the sky stays under), every number weighted
  by solid angle: how evenly the array protects the link, each against its own best. The two
  example arrays, with gap MVDR at those settings per port (the same isotropic):

  | Array | ≤ 1 dB | ≤ 3 dB | median | worst 10 % | guard sector |
  |---|---|---|---|---|---|
  | irregular_array_4 | 80 % | 97 % | 0.36 dB | 1.52 dB | 0.9 % of the sky |
  | patchs_with_monopoles | 70 % | 87 % | 0.44 dB | 3.85 dB | 7.8 % of the sky |

  The second array's wider beam (a guard sector of 32° against 11°) costs it most of the
  difference; without the guard sectors the two are 81 % and 76 % within 1 dB.
- **One map is one SNR, one JNR and one signal direction.** Move the signal to see another part of the coverage.
- **A preview** is a continuous jammer at steady state; simulate the directions that matter (click
  them). Its accuracy is on the [Validation](validation.html#the-preview-s-accuracy) page.

## Definitions

[[jammer map]], [[power reference]], [[array gain]], [[guard sector]], [[theta mirror]], [[preview]], [[oracle]],
[[no-jammer reference]], [[plain beam]], [[hardware build]], [[MER]], [[output SINR]].
