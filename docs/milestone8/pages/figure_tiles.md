# The result tiles

![The Single run tab after a run: the four tiles sit under the run bar.](figures/gui_single.png)

## What it is for

The answer to "how did each method do?" in one glance, before reading any plot: one number per
method, coloured by how good it is.

## What it shows

One tile per method, then the [[oracle]] and the [[plain beam]], left to right. In a method's
tile:

- **the large number** is the method's loss to the oracle: how many dB of [[MER]] (or of
  [[output SINR]], with **show**) the method gives up against the best fixed weights that know
  the jammer. It is the median over the runs (one run per seed). Its colour: **green** under
  1 dB, **amber** from 1 to 3 dB, **red** from 3 dB;
- **the line under it**: the method's own MER (or SINR), its mean per-packet rate (Mb/s, from
  the link's [[rate table]]) and its loss to the [[no-jammer reference]].

The oracle's tile shows the oracle's own level instead of a loss, its rate, and its loss to no
jammer: the best any fixed weights could do against this jammer. The plain beam's tile shows
what the jammer costs with no nulling at all.

## The controls

- **show** (the run bar): MER or output SINR, for the tiles and the plots.
- **seed** does not change the tiles: they summarise every run.

## How to read it

- Read the method tiles against the oracle's. A green method is as good as fixed weights can
  be here; its loss to no jammer is then the jammer's unavoidable cost, which the oracle's tile
  shows too.
- A large oracle loss to no jammer means no beam can separate this jammer from the signal, for
  example a jammer inside the [[guard sector]]: no method can fix that.
- The plain beam's loss shows how much nulling was worth.
- The tiles hide the time behaviour: a method can have a small median loss but long dips when a
  pulse arrives. The [MER of each packet](figure_packets.html) shows it, and the
  [summary table](figure_summary.html) gives the 90th percentile and the [[time to null]].

## Common questions

**Can the loss to the oracle be negative?** No: the oracle is the best single weight vector
over the band for each jammer state, computed from the truth, so no method can beat it (the test
P1 checks this). A loss of 0.00 means the method matched it.

**Why do MER and SINR give different losses?** A CW tone between subcarriers ruins a few
subcarriers. The MER, a mean of error powers, suffers a lot. The output SINR, a
capacity-weighted mean, suffers less. See [[output SINR]].

## Definitions

[[MER]], [[output SINR]], [[oracle]], [[plain beam]], [[no-jammer reference]], [[rate table]],
[[run]]. How the score is computed: [The simulator](simulator.html#the-score).
