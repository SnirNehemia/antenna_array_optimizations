# The weights

![The amplitude gap MVDR sets on each element of irregular_array_4, a jammer switching on at 5 ms.](figures/plot_weights_amplitude.png)

![The phase, for the same run.](figures/plot_weights_phase.png)

## What it is for

What the method does at the elements: the amplitude and phase setting of every element, packet by
packet. This is what a beamformer at RF would be told to apply. The beam pattern is its result.

## What it shows

One line per element, over the whole run. The output of the array is
$y = \mathbf{w}^H\mathbf{x} = \sum_n w_n^{*}\,x_n$, so element $n$'s received signal is multiplied by
$w_n^{*}$, and that is what is drawn (the phase of $w_n$ with its sign changed):

- **Amplitude** (upper plot): in dB from the strongest element, which is at 0 dB. Lines are floored
  at −40 dB.
- **Phase** (lower plot): in degrees from element 1, which is at 0°. A line that passes 180° goes on
  from −180°.
- **The list at the right:** each element's colour, its number, and its value at the packet shown.
- **The thin vertical line and the dots:** the packet shown.
- **The dashed red line:** the jammer switching on or off, when that happens during the run.

Only differences between elements matter. The same gain and phase on every element would change
nothing at the output, so they are taken out by the two references.

The weights stay fixed during a packet and change from one packet to the next: one setting per
104 µs on the Wi-Fi 20 MHz link.

## The dials and the tiles

![The dials: max SINR's settings for one packet, the best ones as pale arrows.](figures/plot_weights_dials.png)

![The tiles: the same settings as colours.](figures/plot_weights_tiles.png)

**view** changes the lines for one packet's settings, element by element. Both follow the player, and
their title gives the packet's loss to the oracle in MER.

- **Dials:** one arrow per element. Its length is the amplitude (the rim: the strongest element; the
  dotted ring: half of it, −6 dB) and its direction the phase, 0° to the right and counted
  counterclockwise; the dotted cross marks 0°, 90°, 180° and −90° (the same as 270°). A weak element
  has a short arrow, so its phase visibly matters less. The pale, wide arrow behind is the best
  setting, the [[oracle]]'s: where the two lie on each other, the method has found it.
- **Tiles:** the amplitude as a colour's strength, and beside it the phase as a hue, read on the
  colour ring. A weak element's phase is faint. The small number is the best setting.

The best setting is drawn after the gain and phase common to all elements that bring it closest to
the method's: they change nothing at the output. What still differs is what costs MER. A best setting
can therefore pass the rim (0 dB) a little.

The elements are in the order of their numbers. The CST exports do not hold their positions, so
neither view is a picture of the array.

## The controls

[The player](user_guide.html#the-player), above the views: whose weights, which packet, play, pause and
step. **view** chooses the lines, the dials or the tiles; **seed** chooses the run.

## How to read it

- **Before the jammer** the lines are nearly flat. Gap MVDR holds the [[plain beam]]'s weights,
  with small changes from the noise in its estimate.
- **At the switch-on** they jump, within a packet or two: the array moves a null onto the jammer.
- **After it** they are nearly flat again. A steady jammer needs one setting.
- **A strong change on one element** is not a fault. A null needs only small, precise changes, but
  a weak element's amplitude in dB and its phase move a lot for a small change of its weight.
- **Compare with the oracle** (in the method menu) to see the best setting for this jammer. Max
  SINR's settings differ from it more than gap MVDR's, because of its [[diagonal loading]].

## Common questions

**With the jammer on from the start, nothing moves.** The weights settle within the first packets.
Set Setup > Jammer > **switch on** to 5000 µs to watch the change.

**Can I have the numbers?** **Export CSV** writes every element's amplitude and phase for every
packet and every run, for the methods and the oracle.

**Can I send them to phase shifters and attenuators as they are?** They are the ideal settings. The
bench does not round them to a phase shifter's or attenuator's steps, nor model a settling time.

## Definitions

[[weights]], [[steering vector]], [[packet]], [[step]], [[onset]], [[oracle]], [[plain beam]],
[[array model]], [[calibration error]].
