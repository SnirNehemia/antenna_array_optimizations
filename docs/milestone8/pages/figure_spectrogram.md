# The spectrograms

![One packet and its gap at element 1: the jammer alone, a chirp of 20 MHz in 9 µs.](figures/plot_spectrogram_jammer.png)

![Everything element 1 receives in that packet: signal, jammer and noise.](figures/plot_spectrogram_received.png)

![The array's output with gap MVDR's weights: the jammer is gone, in the gap and in the packet.](figures/plot_spectrogram_after.png)

## What it is for

Seeing the jammer: that a run used the jammer you set, what the elements received, and what is left
of the jammer after a method. It is also in Setup > Jammer, before any run.

## What it shows

- **Across:** time. **Up:** frequency, in MHz from the carrier, over the whole channel.
- **Colour:** power in dB over the receiver's noise. The noise itself is at 0 dB on average.
- **The dashed line:** the end of the idle [[gap]] and the start of the packet.

On the **Single run** tab, **plot** chooses the signal:

- **the jammer alone**, at element 1;
- **received at element 1**: signal, jammer and noise together, which is what the methods work from;
- **after the method shown**: the array's output with the weights of the method in the player's menu.
  It is scaled so that the noise is at 0 dB, as at the element.

These are the run's own samples. The bench builds the link again with the same configuration,
hardware and seed, which gives the same samples to the bit.

The signal alone is not offered: it is the same block in every packet, and it is what the last plot
shows when a method works.

## The controls

- **over:** *the packet shown* follows the player. *The whole run* shares the time axis of the
  [jammer strip](figure_jammer.html) below, with the packet shown marked.
- **seed** and the method menu: which run, and which method's output.
- **Hover** to read the time, the frequency and the level.

## How to read it

- **A CW tone** is a horizontal line. **A partial-band jammer** is a horizontal band. **Barrage**
  fills the channel.
- **A chirp** is a row of slanted lines, one per sweep, over *the packet shown*. Over *the whole
  run* a fast chirp fills the channel like barrage, because a column there averages about 10 µs.
- **A pulsed jammer** comes and goes. Setup's preview is long enough for two pulse periods, up to
  100 packets.
- **In the gap** there is no signal: what element 1 receives there is the jammer and the noise. This
  is where gap MVDR learns the jammer.
- **After a method** the gap should be dark and the packet a filled block. A trace of the jammer's
  shape is what the method left of it.

## Common questions

**Why do the edges of the channel stay dark?** The Wi-Fi signal uses 52 of the 64 subcarriers; the
rest, at the edges, are empty.

**Why does the signal look stronger after the method?** The array adds the elements' signals in
step, so the signal rises over the noise. That is the array's gain.

**Why is the tone 13 dB above its JNR?** The [[JNR]] compares powers over the whole channel. The
plot splits the channel into narrow slices, and a tone sits in one of them with little noise. The
whole-run view uses narrower slices, so a tone stands 3 dB higher there.

**Is Setup's preview what a run will transmit?** Yes, from the same simulator, received by one ideal
element. The array changes its level per element, not its shape. Pulses set to start at `random`
start elsewhere with each seed.

## Definitions

[[gap]], [[packet]], [[JNR]], [[CW jammer]], [[partial-band jammer]], [[barrage jammer]], [[chirp jammer]], [[weights]],
[[pulse period]].
