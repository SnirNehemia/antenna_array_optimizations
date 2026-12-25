# The beam pattern

![Gap MVDR's pattern at packet 60: the signal (o) in the main beam, the jammer (x) in a null.](figures/plot_beam_map.png)

![The same weights on the cut at constant φ = 0°, through both the signal and the jammer.](figures/plot_beam_cut.png)

## What it is for

Where the adapted beam points and where its nulls are: did the method put a null on the jammer
while keeping the signal in its beam?

## What it shows

The power pattern of one set of [[weights]], $\lvert\mathbf{w}^H\mathbf{e}(\theta,\phi)\rvert^2$,
at the carrier, in dB from its maximum.

- **The 2D map:** θ up (0 to 180°), φ across (0 to 360°), floored at −50 dB. The white circle is
  the signal, the red cross the jammer.
- **A cut:** the same pattern along one circle, floored at −60 dB. At constant θ, φ runs 0 to
  360°; at constant φ, θ runs 0 to 180°. The cut is taken at the grid angle nearest the one asked
  for. The signal (green circle) and the jammer (red cross) are marked, each with a dashed line
  at its angle and its level in the legend, when they lie on the cut; the title says when one of
  them does not. A level of −60.0 dB means a null at least that deep.

## The controls

- **The player's method menu** (above the view): whose weights: a method, the [[oracle]] (its weights for the jammer state of that
  packet), or the [[plain beam]] (steered at the signal, no nulling).
- **[The player](user_guide.html#the-player):** which packet's weights, in the run chosen by **seed**. Play
  shows the pattern packet by packet.
- **view:** the 2D map, a cut at constant θ, or a cut at constant φ.
- **through:** where the cut passes: through the jammer (the default: where the null should be),
  through the signal, at the angle typed beside it, or through the point last clicked on the map.
- **Click the map:** opens the cut through the clicked point, of the kind last shown (constant θ
  at first).
- **Hover:** the title's last line gives the level under the mouse.

## How to read it

- **The signal** should sit in a bright region, within a few dB of 0. A signal well below 0 dB
  means the method gave up beam gain; the loss shows in the MER.
- **The jammer** should sit in a dark null, well below the sidelobes around it. A cut through the
  jammer reads the depth directly; a stronger jammer needs a deeper null.
- **Compare with the plain beam** to see what the method moved; with the oracle, to see the best
  null for this jammer.
- **A planar array** cannot tell θ from 180° − θ (the [[theta mirror]]): a null at the jammer
  also appears at its mirror.

## Common questions

**The null looks deep but the MER still dropped.** The pattern is drawn from the
[[array model]] (the CST exports the methods know) at the carrier. The simulated hardware
differs from the model by its [[calibration error]], and a wideband jammer needs a null across
the whole channel, not only at the carrier. The scores include both; the picture does not.

**What do the elements do to make this pattern?** The [Weights](figure_weights.html) view shows
their amplitudes and phases, at the same packet.

## Definitions

[[weights]], [[steering vector]], [[array model]], [[hardware build]], [[guard sector]],
[[theta mirror]], [[oracle]], [[plain beam]], [[measured band]], [[linear-phase band]].
