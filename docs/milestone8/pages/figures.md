# Reading the figures

Every plot the app draws has its own page: what it is for, what it shows, its controls, how to
read it, and the definitions behind it. In the app, the **?** at a plot's top-left corner (for
the tiles, at the last tile's top right) opens its page.

The colours mean the same thing on every plot, in the app, in the reports and on these pages.
The pictures are drawn in the light theme; the dark theme uses lighter shades of the same
colours.

| Line | Means |
|---|---|
| {{line:#0073B3:solid}} blue | [[gap MVDR]] |
| {{line:#D65E00:solid}} orange | [[max SINR]] |
| {{line:#404040:dotted}} dotted dark grey (white in the dark theme) | the [[oracle]]: the best fixed weights, knowing the jammer |
| {{line:#999999:solid}} grey | the [[plain beam]]: no nulling, the array steered at the signal |
| {{line:#339933:dashed}} dashed green | the [[no-jammer reference]]: the best beam with no jammer present |
| {{line:#BF1A1A:solid}} red | the jammer |

---

## Single run

::: thumb figure_tiles | figures/gui_single.png | The result tiles | Each method's loss to the oracle at a glance.
::: thumb figure_packets | figures/plot_packets.png | The MER of each packet | How each method behaves in time: settling, pulses, recovery.
::: thumb figure_jammer | figures/plot_strip.png | The jammer and gap MVDR's decisions | When the jammer was on, and what gap MVDR did about it.
::: thumb figure_spectrogram | figures/plot_spectrogram_received.png | The spectrograms | What the jammer looks like, what an element receives, and what is left after a method.
::: thumb figure_summary | figures/gui_single_table.png | The summary table | Every figure of merit of the run, in numbers.
::: thumb figure_weights | figures/plot_weights_phase.png | The weights | What each element is set to, in amplitude and phase, packet by packet.
::: thumb figure_beam | figures/plot_beam_map.png | The beam pattern | Where the beam points and where its nulls are: the map and its cuts.

## Loading calculator

::: thumb figure_window | figures/plot_window.png | The loading window | Whether max SINR's loading sits above the signal cancellation level and below the jammer.
::: thumb figure_loss | figures/plot_loss.png | The estimated loss | A rough idea of what the loading costs, before any run.
::: thumb figure_monte_carlo | figures/plot_mc.png | The Monte-Carlo check | Whether the loading formula holds on your array.

## Sweep

::: thumb figure_sweep | figures/plot_sweep_max.png | The SNR × JNR maps | The methods over every SNR and JNR at once.

## Jammer map

::: thumb figure_jammer_map | figures/plot_map_gap.png | The jammer map | The loss for a jammer at every direction, and how much of the sky is safe.

---

## The reports

**Export HTML** on the Single run tab writes one self-contained page: the summary table, the
warnings, the per-packet MER and output SINR, the jammer strip, the amplitude and phase each
method sets on every element over the first run, and each method's beam at the
last packet (the map and the cut at constant θ through the jammer), then the configuration.
On the Sweep tab it writes the settings, the warnings, and for every array the maps of the
loss to the oracle, the loss to no jammer and the mean rate, then the configuration. The
plots are the ones described here, drawn in the light theme.

## The figures of the description pages

| Figure | Page | What it shows | How to read it |
|---|---|---|---|
| The detector on one buffer | [Gap MVDR](gap_mvdr.html#the-buffer-the-head-and-the-tail) | each 4 µs block's output power against the quietest; what the buffer really held | the blocks within 3 dB of the quietest are learned; a jammed block that stays quiet is already nulled |
| The loading window | [Max SINR](max_sinr.html#the-loading-window) | as the calculator's window, for the shipped pair | the loading on the signal cancellation line; the window open above it |
| The loss against the loading | [Max SINR](max_sinr.html#the-loading-window) | the exact loss for one build as the loading varies, per SNR | too little loading cancels the signal, too much lets the jammer through; the dot is the rule |
| The timeline | [The simulator](simulator.html#the-link-idle-gaps-and-packets-on-one-clock) | gaps, packets and a pulsed jammer on one sample clock | where each pulse falls: in a gap, a packet, or both |
| The chirps | [The simulator](simulator.html#the-jammer-spectrum-and-gate) | the tone's frequency over time against the channel | where the line leaves the shaded channel, the jammer is not received |
| The jammer spectra | [The simulator](simulator.html#the-jammer-spectrum-and-gate) | the three steady spectra against the used subcarriers | how many subcarriers each jammer covers |
