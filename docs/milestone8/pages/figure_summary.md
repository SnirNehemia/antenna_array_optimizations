# The summary table

![The Single run tab's Summary table: every figure of merit of the run.](figures/gui_single_table.png)

## What it is for

Every figure of merit of the run in numbers, to compare methods or to copy into a report (the
**Summary table** tab beside the beam pattern; **Export CSV** gives every packet).

## What it shows

One column per method, then the [[oracle]] and the [[plain beam]]. Each value is the **median
over the runs** (one run per seed), except where said:

| Row | What it is |
|---|---|
| MER (dB) | the run's [[MER]]: the mean error power over its scored packets, in dB |
| output SINR (dB) | the run's [[output SINR]]: the flat SINR with the same Shannon rate |
| loss to the oracle, MER (dB) | the oracle's MER minus the method's |
| loss to the oracle, MER, p90 (dB) | the same loss in the run at the 90th percentile of the runs: the bad case (with 3 runs, the worst) |
| loss to no jammer, MER (dB) | the [[no-jammer reference]]'s MER minus the method's |
| loss to the oracle, SINR (dB) | as above, in output SINR |
| loss to no jammer, SINR (dB) | as above, in output SINR |
| mean per-packet rate (Mb/s) | each packet's rate from the link's [[rate table]], averaged (the mean over the runs): the throughput |
| rate at the median MER (Mb/s) | the rate of a typical packet: the rate table at the median packet MER |
| time to null (µs) | see below |

**Time to null:** from the jammer's switch-on, or from the start of the step (gap and packet) whose packet it first reaches if that is later, to the end of the first packet from which the method's MER stays within 1 dB of the oracle's for 5 packets in a row. It counts the settle's packets too: a jammer on from the
start is nulled during the settle. "never (k of n)": in k of the n runs it never did, and that is at least half the runs. "–":
not measured (the oracle, the plain beam). Hover over the table for the definitions.

## How to read it

- **The loss to the oracle** is the method's own cost; **the loss to no jammer** is what the
  jammer still costs after the method. The oracle's loss to no jammer is the floor no method
  can go below.
- **The p90 against the median** shows how steady a method is across seeds: a large p90 with a
  small median means some seeds go badly.
- **The two rates** differ under a pulsed jammer: the mean counts the lost packets; the rate at
  the median MER shows a typical one.
- **Time to null** is short (about one packet) when the jammer is in the gap before the first
  packet it reaches. "never" for max SINR can be normal: it often sits 1 to 3 dB below the
  oracle for good (the [[loading window]]).

## Definitions

[[MER]], [[output SINR]], [[oracle]], [[no-jammer reference]], [[rate table]], [[time to null]],
[[run]]. The score: [The simulator](simulator.html#the-score).
