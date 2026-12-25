# The jammer and gap MVDR's decisions

![The same run: the jammer's share of each packet (solid) and of the gap before it (dotted).](figures/plot_strip.png)

## What it is for

When the jammer was on, relative to the packets and the gaps, and what gap MVDR decided about
each packet. Read it under the [MER of each packet](figure_packets.html): they share the time
axis, edge to edge, and zooming one zooms the other.

## What it shows

- **Solid red:** the share of each packet, 0 to 1, during which the jammer transmitted.
- **Dotted red:** the share of the [[gap]] before that packet during which it transmitted. It
  appears only when the jammer reached a gap.
- **Orange triangles** (*gap MVDR on max SINR*), when there are any: packets for which gap MVDR's
  [[per-packet check]] found the packet louder than its gap and gave it max SINR's weights.
- **Grey squares**, when there are any: [[suspicious packet|suspicious packets]]: more than half
  of the buffer's tail came out quiet, so the detector could not see the packet (typically the
  first one after the jammer switches on). Gap MVDR learned from the head only.

A continuous jammer shows a flat line at 1; with no jammer the plot is empty.

## The controls

- **seed:** which run (its seed and its hardware build). The jammer's timing changes with the
  seed when the first pulse is `random`.

## How to read it

- A pulse that covers the gap **and** the packet: gap MVDR learns it in the gap and nulls it in
  the packet. Expect no dip.
- A pulse that starts **inside a packet** after a quiet gap is new to the weights. A triangle on
  that packet shows the per-packet check caught it; the dip in the MER plot is then small.
- A pulse that **ends before the packet**: gap MVDR keeps the null after the pulse (a
  [[held null]], insurance against its return, which its memory fades over many packets). It
  costs some beam gain; on patchs_with_monopoles, a pulse every 1 ms with duty 0.1 costs
  1.56–1.65 dB.
- A square usually marks the first packet after the jammer switches on.
- A [[frame-locked pulse]] (a period that is a multiple of the step, placed so that it never
  reaches the gaps) is gap MVDR's known limit. The gaps stay quiet, and the per-packet check
  catches the pulse only when it is strong: see
  [Gap MVDR: where it fails](gap_mvdr.html#where-it-fails).

## Definitions

[[gap]], [[packet]], [[step]], [[pulse period]], [[duty]], [[pulse phase]], [[per-packet check]],
[[suspicious packet]], [[head and tail]], [[quiet block]]. The detector:
[Gap MVDR](gap_mvdr.html#the-buffer-the-head-and-the-tail).
