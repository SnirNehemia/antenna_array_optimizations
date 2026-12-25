# The MER of each packet

![The MER of each packet, first seed, irregular_array_4 with a jammer pulsed every 1 ms (duty 0.3).](figures/plot_packets.png)

## What it is for

How each method behaves in time: how fast it settles at the start, what each jammer pulse does
to it, and how fast it recovers.

## What it shows

- **Across:** time, at the end of each packet (ms). One point per packet; the link sends a
  packet every [[step]] (104 µs for the validated link).
- **Up:** the packet's [[MER]] in dB, or its [[output SINR]] with **show**.
- **The lines:** gap MVDR (blue), max SINR (orange), the [[oracle]] (dotted), the
  [[plain beam]] (grey) and the [[no-jammer reference]] (dashed green, one level for the run).
- **The shaded start** is the settle: the packets the methods use to fill their memory. They are
  not scored (Setup > Run length > settle packets).

## The controls

- **plot:** this plot, or a [spectrogram](figure_spectrogram.html) in its place.
- **show:** MER or output SINR.
- **seed:** which run the plot shows: its seed (data, noise, the jammer's timing) and its hardware
  build (the simulated calibration errors; run k goes with build k). The tiles and the table
  summarise all of them.
- **Hover** over the plot: the title line gives the packet's number, its time, and every line's
  value at it.

## How to read it

- **On the oracle line:** the method nulls the jammer as well as fixed weights can.
- **On the green line:** the jammer costs nothing; the oracle gets there too when the jammer is
  off or easy to null.
- **A drop** marks packets the jammer reached before the weights nulled it. Its depth is what the
  jammer cost; its width (in packets) is how long the method took. Read it with the
  [jammer strip](figure_jammer.html) below, packet by packet.
- **The plain beam** shows the jammer's raw cost; in the picture it falls to about 10 dB in every
  pulse.
- **Gap MVDR** learns the jammer in the idle [[gap]] before each packet. A jammer present in the
  gap is nulled in the packet that follows, so its line stays on the oracle's. A jammer that
  appears mid-packet after a quiet gap is caught by its [[per-packet check]].
- **Max SINR** learns from the whole [[buffer]], signal included, so it trades some
  [[signal cancellation]] against the loading. It sits a few dB under the oracle here and dips in
  each pulse while its memory adapts.

## Common questions

**Why is there a dip at the very start?** The methods start with no memory; the settle covers
it and is not scored.

**Why is the oracle line not flat?** The oracle has one set of weights for the jammer on and one
for it off; each packet is scored with the set that matches it.

**Why does the line jump between two levels under a pulsed jammer?** Packets fully inside a
pulse, partly inside, or outside it have different jammer power; the strip below shows the
share.

## Definitions

[[MER]], [[output SINR]], [[step]], [[gap]], [[packet]], [[buffer]], [[per-packet check]],
[[forgetting factor]], [[oracle]], [[plain beam]], [[no-jammer reference]]. The methods:
[Gap MVDR](gap_mvdr.html), [Max SINR](max_sinr.html).
