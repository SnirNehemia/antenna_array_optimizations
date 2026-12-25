# Gap MVDR

Gap MVDR learns the jammer in the link's idle time, when the wanted transmitter is silent and
the jammer is not, and nulls it during the packet. Its estimate never contains the signal, so
an error in the array model cannot make it cancel the signal: the most it costs is a little
beam gain. It runs on any link that leaves idle time before its packets. A link that never goes
quiet uses [Max SINR](max_sinr.html) instead.

The code is `methods/gap_mvdr_init.m` and `methods/gap_mvdr_step.m`. One call per packet:

```
state = gap_mvdr_init(model, params)
[weights, state, info] = gap_mvdr_step(state, buffer, model, params)
```

| What it needs | |
|---|---|
| The [[array model]] (your CST exports) | yes |
| The direction of the wanted signal | yes |
| Idle time before each packet, with the jammer still on | yes: the [[minimum idle time]] |
| Packet timing: when the previous packet ended | yes, from your receiver's synchronisation: within ±0.1 µs as shipped ([Packet timing](#packet-timing)) |
| The top of the expected SNR range, the calibration accuracy | only for the [[per-packet check]] |
| The jammer's direction, power or spectrum | no |

---

## Why learn in the gap

An adaptive array combines its $N$ element signals $\mathbf{x}$ with complex [[weights]]
$\mathbf{w}$ into one output $y = \mathbf{w}^{H}\mathbf{x}$. The [[MVDR]] beamformer picks the
weights that make the output power as small as possible while passing the look direction
unchanged:

$$
\min_{\mathbf{w}} \; \mathbf{w}^{H}\mathbf{R}\,\mathbf{w} \quad \text{subject to} \quad \mathbf{w}^{H}\mathbf{e}_s = 1
\qquad\Rightarrow\qquad
\mathbf{w} = \frac{\mathbf{R}^{-1}\mathbf{e}_s}{\mathbf{e}_s^{H}\mathbf{R}^{-1}\mathbf{e}_s}
$$

$\mathbf{R}$ is the [[covariance]] of what the array receives and $\mathbf{e}_s$ the
[[steering vector]] toward the signal, taken from the array model.

Which samples go into $\mathbf{R}$ decides everything:

- **Samples that contain the signal** (what [Max SINR](max_sinr.html) uses). The true steering
  of the hardware, $\mathbf{t}_s$, is never exactly $\mathbf{e}_s$ (calibration error). The
  part of the signal along $\mathbf{t}_s - \mathbf{e}_s$ looks to the solver like interference
  arriving from just beside the look direction, and it cancels it: the
  [[signal cancellation]] (self-nulling). A [[diagonal loading]] limits it, and the right loading
  depends on the SNR and the calibration (the [[loading window]]).
- **Samples with jammer and noise only.** Then $\mathbf{R}_{\text{in}} = \mathbf{J} +
  \sigma^2\mathbf{I}$ holds nothing of the signal, and minimising the output power minimises the
  jammer and the noise alone. A model error now only points the beam slightly off
  $\mathbf{t}_s$: a small loss of gain, never a cancellation. The weights need no loading to
  protect the signal, only a light one ($L_{\text{gap}} = 1$) for the estimate's own noise.

Any half-duplex or bursty radio leaves such samples: Wi-Fi waits at least 16 µs before each
transmission, and time-slotted links have guard times. A jammer that transmits through those
gaps is in them; the wanted transmitter is not. That is all gap MVDR relies on. It is not tied
to Wi-Fi: it uses no preamble, no pilot and no frame structure, only the idle time.

---

## The buffer, the head and the tail

Each call receives the [[buffer]]: every sample since the end of the previous packet, up to the
end of this one. The method is told the [[minimum idle time]] the link guarantees before each
packet (`link.min_idle_us`, 16 µs in the shipped configuration), and nothing else about the
timing: not the actual gap length, not where this packet starts, nothing about the jammer.
This is the [[information rule]]: a method sees the buffer, the array model, its configured
settings and its own memory.

The first `min_idle_us` of the buffer is the [[head and tail|head]]: by the link's guarantee it
holds no signal. The rest is the **tail**: any extra idle time, then the packet.

![The detector on one buffer of a settled run on irregular_array_4 (SNR 20, JNR 20, a jammer pulsed every 100 µs). Top: the output power of each 4 µs block at the previous packet's gap weights, against the quietest block; blocks within 3 dB of it are quiet. Bottom: what the buffer actually held, which the method is not told. The jammer is on from 12 to 62 µs, but the weights already null it: the jammed gap blocks stay quiet, and the packet stands about 29 dB above them whether the jammer is on or not.](figures/gap_buffer.png)

---

## Packet timing

Gap MVDR does not find the packets. It trusts that each buffer starts where the previous packet
ended, and your receiver's synchronisation has to supply that moment. In the bench the simulator
supplies it, exactly. If the buffer starts at the wrong time, part of a packet lands in the head,
the head is learned without a check, and gap MVDR then cancels part of the signal.

How exact the timing must be depends on how much of the real gap the method is told about:

| Setting | The buffer may start | Beyond that, at SNR 20 |
|---|---|---|
| `min_idle_us: 16` on a 16 µs gap (shipped) | within ±0.1 µs (2 samples) of the packet's end | 1 µs off: 2.6–2.8 dB more loss in the median run, 5.8 dB in the worst case |
| `min_idle_us: 8` on a 16 µs gap | 0 to 8 µs after the packet's end, never before it | 1 µs early: 2.0 dB in the median run, 5.4 dB in the worst case |

![Extra loss of gap MVDR against the timing error of its buffers. Solid: the median run; dashed: the worst case (the highest median among the 24 combinations of array, jammer and JNR). Left, told all 16 µs of the gap, as shipped: any error puts part of a packet in the head, and past ±0.1 µs that costs more than 0.5 dB in some cases. Beyond about 4 µs the per-packet check often switches to max SINR, and the loss levels off near max SINR's own. Right, told 8 µs: the head stays inside the gap while the buffer starts 0 to 8 µs late. Lines join the tested errors; nothing was tested between 8 and 16 µs. 432 runs: both example arrays, 3 hardware builds with the shipped calibration errors, 3 direction pairs, JNR 5 to 40, CW, barrage and pulsed jammers.](figures/gap_timing.png)

**What to ask of your synchronisation.** If it finds the packet's end to a few µs, tell gap MVDR
less than the real gap and start its buffer late on purpose. With a 16 µs gap, `min_idle_us: 8`
and a start 4 µs after the estimated end leave ±4 µs for the estimate's error. The price is a
shorter head to learn from: with no timing error at all, 4 of the 432 runs lost more than 0.5 dB
(up to 2.1 dB, all with weak pulsed jammers at SNR 5), against none as shipped.

At SNR 5 the timing matters little: 4 µs off costs about 0.1 dB in the median run.

### Starting without packet timing

> **A study result, not a feature of the package.** The bench, the app and the two methods do not
> do this, and the package holds no packet detection. The procedure is recommended for the
> **first start only**: getting the timing back after losing it did not pass (below).

A receiver that switches on with the jammer already there can get its packet timing from
[Max SINR](max_sinr.html), which needs none:

1. **Start with max SINR** on fixed chunks of 100 µs, cut anywhere.
2. **Look for packet ends in its output power**: a drop of at least 3 dB that lasts the link's real
   guaranteed idle time (16 µs here). The study looked at the last 400 µs of output.
3. **From the first end found, run gap MVDR** from one packet end to the next, and find each new end
   in gap MVDR's own output. Expect small errors in the ends: `min_idle_us: 8` with each buffer
   started 4 µs late, as above, leaves room for them.
4. **If no end comes for 500 µs**, the timing is lost: go back to step 1.

Each of the 432 runs of the timing study was started at a random moment, with the jammer on, and
compared with gap MVDR given the exact timing. The marks were set before the runs:

| Mark | `min_idle_us: 16`, no late start | `min_idle_us: 8`, started 4 µs late |
|---|---|---|
| In step with the packets within 20 packets | every run; median 2, worst 13.4 | every run; median 2, worst 11.4 |
| First start: loss within 0.5 dB of the exact timing's | every run, worst 0.03 dB | 98.8 % of runs, worst 1.45 dB |
| **After losing the timing: the same** | **failed: 87.5 % of runs, worst 14.6 dB** | **failed: 87.5 % of runs, worst 12.4 dB** |

**Losing the timing.** For the last row the transmitter fell silent for 10 packet steps and came back at a
random moment. The timing was found again as quickly, but every run that failed had a pulsed jammer.
The main cause is memory, not timing: gap MVDR restarts empty, and until a pulse falls in a gap it
does not know the jammer. Restarted the same way with exact timing, it was over 0.5 dB as often (54 of the
144 runs with a pulsed jammer). The largest losses are not fully explained by this. From the 21st packet
after the return, every run was within 0.3 dB. The timing was also lost now and then with no
interruption, in about 1 run in 20.

**A best case.** The simulator's packets start and stop perfectly sharply, at one power and one length, with no
multipath, no clock drift and no other station in the gaps. Its packet ends were found within 0.1 µs in
96.5 % of cases, and all within 3.7 µs; about 1 % were missed, all at SNR 5 on patchs_with_monopoles. Real
hardware will do worse, so measure it on your receiver before relying on this. The
8 µs setting is the safer choice there, although the 16 µs one lost less in this ideal case.

---

## The five steps, once per packet

**1. Quiet blocks.** The buffer is cut into [[block|blocks]] of 80 samples (4 µs, one OFDM
symbol at 20 MS/s). Each block's power is measured at the output of the *previous* packet's gap
weights $\mathbf{w}_{\text{prev}}$:

$$
P_b = \frac{1}{80}\sum_{n \in b} \left\lvert \mathbf{w}_{\text{prev}}^{H}\mathbf{x}_n \right\rvert^2
$$

Once the jammer is nulled, the output holds noise in the gap and signal plus noise in the
packet, so the packet stands out by about the array's output SNR. A block is [[quiet block|quiet]]
if $10\log_{10}(P_b / \min_{b'} P_{b'}) < 3$ dB (the [[quiet threshold]]). Every block before the
last quiet one is counted as quiet too: the packet is the buffer's final busy stretch, so a
jammer pulse inside the gap is still learned.

**2. The head always goes in** (named F3 in the studies). The head holds no signal by the link's
guarantee, so it is learned even when the detector would call it busy, for instance when a
pulse covers only the end of the gap.

**3. Suspicious packet.** If more than half of the tail's blocks come out quiet, the detector
could not see the packet. That happens on the first packet after a jammer switches on: the
un-nulled jammer swamps the output, and the whole buffer looks equally loud. Learning all of it
would put the signal into $\mathbf{R}_{\text{in}}$. A [[suspicious packet]] is learned from the
head only; the next packet, with the jammer nulled, is seen normally.

**4. Update and weights.** With $\mathbf{X}_q$ the $n_q$ samples taken as quiet and
$\lambda$ the [[forgetting factor]]:

$$
\mathbf{R}_{\text{in}} \gets \lambda\,\mathbf{R}_{\text{in}} + (1-\lambda)\,\frac{1}{n_q}\mathbf{X}_q\mathbf{X}_q^{H}
\qquad
\mathbf{w}_{\text{gap}} = \frac{(\mathbf{R}_{\text{in}} + L_{\text{gap}}\sigma^2\mathbf{I})^{-1}\mathbf{e}_s}{\mathbf{e}_s^{H}(\mathbf{R}_{\text{in}} + L_{\text{gap}}\sigma^2\mathbf{I})^{-1}\mathbf{e}_s}
$$

$\sigma^2$ is the [[noise floor]] read off $\mathbf{R}_{\text{in}}$ (the median of the lower half
of its eigenvalues), so $L_{\text{gap}} = 1$ means one noise floor whatever the receiver gain.
$\lambda = 0.9$ gives a memory of about $1/(1-\lambda) = 10$ packets.

**5. The per-packet check** (named F1 in the studies). Max SINR runs alongside on the whole
buffer, with its own covariance, the configured [[loading rule|loading]] and the same
$\lambda$, giving $\mathbf{w}_{\text{ms}}$. Both weight vectors pass $\mathbf{e}_s$ undistorted,
so in any block of the tail their output powers differ only by what each leaves of the jammer.
If

$$
\max_{b \,\in\, \text{tail}} \; 10\log_{10}\frac{P_b(\mathbf{w}_{\text{gap}})}{P_b(\mathbf{w}_{\text{ms}})} > T_1 = 2\ \text{dB}
$$

this packet is received with $\mathbf{w}_{\text{ms}}$. A jammer that stays out of the idle time
never reaches $\mathbf{R}_{\text{in}}$, but max SINR sees it in the packet. The detector and
$\mathbf{R}_{\text{in}}$ keep using the gap weights whatever the packet got, so one switch does
not change what gap MVDR learns.

`info` reports each step's decision: the quiet blocks, `suspicious`, the largest block ratio
`f1_ratio_db`, `f1_switched` and which weights the packet `used`. The Single run tab draws
them under the packets.

---

## How the check's threshold was set

The ratio in step 5 is $(S + N + J_r)/(S + N)$ at the output, with $J_r$ the jammer the gap
weights leave. It exceeds $T_1 = 2$ dB when $J_r > 0.58\,(S + N)$: the check fires only when the
left-over jammer pulls some 4 µs block's output SINR below about 2.3 dB.

$T_1$ was set once, from a measuring pass, as the smallest threshold with a margin over every
packet that must not switch (packets whose jammer gap MVDR had already nulled):

- at port SNR 0–20 dB the largest ratio among 322,272 such packets is 1.26 dB, so 2 dB leaves a
  margin of 0.74 dB;
- at port SNR 25 and 30 dB the largest values are 1.26 and 1.24 dB, and none of 147,744 packets
  at each SNR switches.

The ratio of a nulled packet is not 0 dB because max SINR, with the signal in its covariance,
cancels a little of the signal and so has a slightly lower output. That floor levels off above
SNR 20, because the loading rule's $L$ grows with the SNR.

Two consequences:

- Gap MVDR's own weights take no loading to tune, but the check runs max SINR, so a packet link
  is configured with the top of its SNR range and its calibration figures too (the
  [Max SINR](max_sinr.html) page explains them).
- On a strong link the signal dominates the output, so a weak jammer that gap MVDR has missed
  barely moves the ratio: see the limits below.

---

## Memory, onset and release

- **[[Onset]].** When a jammer switches on, the first jammed buffer is suspicious and its head goes
  into $\mathbf{R}_{\text{in}}$ before that packet's weights are computed, so the first jammed
  packet is already nulled when the jammer was on in its head. A jammer strong enough to matter
  dominates $\mathbf{R}_{\text{in}}$ even at the weight $1 - \lambda = 0.1$ of one update. On irregular_array_4 at port SNR 20 with calibration
  errors, the mean loss over the jammed packets of the switch-on runs is 0.02 dB at JNR 30, 40
  and 50.
- **Release: the [[held null]].** When the jammer stops, its part of $\mathbf{R}_{\text{in}}$ shrinks
  by $\lambda$ per packet, 0.46 dB each: a jammer 40 dB above the noise takes about 87 packets
  (9 ms) to fade to the noise level. Until then the array keeps a null that is no longer
  needed. This is deliberate insurance against the jammer's return; a fix that dropped the null
  as soon as the head came back clean (named F2) was measured and rejected, because
  intermittent jammers came back into an un-nulled beam (up to 19.8 dB lost).

---

## Measured performance

Median loss against the [[oracle]] over runs, from the studies the package reproduces (the
[Validation](validation.html) page). Port SNR and JNR per element. "Calibration errors" is the
shipped hardware: 1° phase, 0.5 dB gain, −30 dB pattern noise.

| Case | Result |
|---|---|
| Continuous CW jammer, 2 arrays × 12 direction pairs × 3 seeds or builds, SNR 5 and 20, JNR −5 to 40, clean and calibration errors | within 0.30 dB in 48 of 48 cells (SNR 0: 24 of 24) |
| The same at SNR 25 and 30 | within 0.3 dB; the check never switched |
| Jammer spectrum: CW between and on subcarriers, CW outside the occupied band, partial band (centre, edge), barrage | within 0.07 dB in every cell |
| [[chirp jammer\|Chirp jammer]], 2 arrays × 8 direction pairs × 3 builds, SNR 5 and 20, JNR 10, 20 and 40: 20 MHz in 9 µs (typical) / the other measured or assumed kinds, 1–27 µs per sweep, 10–100 MHz wide | within 0.04 dB / 0.34 dB in every cell |
| Actual gap twice the configured minimum idle time | within 0.07 dB |
| Pulses 8 µs and 100 µs apart, any duty | at most 0.68 dB (100 µs, duty 0.1: 0.17 / 0.34 dB on the two arrays) |
| Pulse over the end of the gap and the start of the packet | 0.04–0.09 dB |
| Duty 0.9 at any period | at most 0.21 dB |
| Jammer switching on (onset), SNR 20, JNR 30–50 | 0.02 dB over the jammed packets |

Gap MVDR's loss is the same at SNR 5 and SNR 20 wherever the check does not switch (276 cell
pairs, difference 0.00 dB): its weights never see the signal.

---

## Where it fails

- **No idle time.** On a continuous link the gap holds signal. Gap MVDR without idle time lost
  27.5 dB (irregular_array_4) and 18.1 dB (patchs_with_monopoles) at SNR 20. Set
  `min_idle_us: 0`: the bench then runs max SINR only.
- **A minimum idle time longer than the link guarantees.** The head then holds part of the
  packet, and gap MVDR learns the signal like max SINR without its loading. The configuration
  warns when `min_idle_us` exceeds the simulated `gap_us`. Set it to what the link guarantees,
  not to what it usually leaves.
- **Starting without sync.** A receiver that switches on with the jammer already there, or loses
  the packets, does not know where the buffers start, and gap MVDR cannot tell it. With the
  buffers cut at a random place in the packet step, it lost 4.0 dB more than with the right timing
  in the median run at SNR 20, 0.6 dB at SNR 5, and 16 dB in the worst run. The package holds no
  packet detection: the timing has to come from your receiver ([Packet timing](#packet-timing)).
  [Max SINR](max_sinr.html) does not need it: on chunks of 50, 100 or 200 µs from a random start
  its median loss was within 0.1 dB of its loss with packet-timed buffers. A study used it to find the
  timing at the first start; after the timing was lost, the same procedure failed with some pulsed
  jammers ([Starting without packet timing](#starting-without-packet-timing)).
- **A jammer that stays out of the idle time on a strong link.** A [[frame-locked pulse]]
  (period equal to the 104 µs packet step) or a [[reactive jammer]] keyed by the packets never
  reaches the gap. At SNR 20 and JNR 10–20 the check cannot see it (above): 1.4–16.6 dB lost,
  where max SINR loses 2.0–6.4 dB. From JNR 40, or at SNR 5 from JNR 20, the check catches it
  and the loss is max SINR's or less (0.00–1.45 dB). A reactive jammer at JNR 20 costs
  17.5–20.6 dB.
- **A slow chirp on a strong link.** A sweep as long as a packet or longer can behave like a slow or
  frame-locked pulse. A 1 ms sweep costs up to 2.0 dB. A sweep of exactly one packet step costs up
  to 2.4 dB (20 MHz wide), and a 100 MHz one placed so that it never crosses the gap costs about
  13 dB (median, at SNR 20, JNR 20). Real jammers were measured at 27 µs or faster.
- **Slow pulses on a strong link.** A 10 ms period with duty 0.1 is forgotten between pulses:
  at SNR 20, JNR 20, 2.24 dB (irregular_array_4) and 3.04–3.75 dB (patchs_with_monopoles); max
  SINR loses about as much or more.
- **The held null** (above): on patchs_with_monopoles, a jammer pulsed every 1 ms with duty 0.1
  costs 1.56–1.65 dB in every cell; the rate at SNR 20 stays within 2 % of the oracle's.
- **A jammer inside the main beam** ([[guard sector]]): no method can null it without losing the
  signal. The bench warns and runs.
- **Not tested:** several jammers, frequency-hopping jammers, jammers outside the link's
  channel, links with less than 16 µs of idle time, and links other than 20 MHz Wi-Fi beyond the
  two checks of the [Validation](validation.html) page (P6).

---

## Settings

| Key | Shipped | Meaning |
|---|---|---|
| `link.min_idle_us` | 16 | the guaranteed idle time before each packet; 0 for a continuous link |
| `advanced.forgetting_lambda` | 0.9 | $\lambda$, both methods' memory |
| `advanced.block_us` | 4 | the detector's block |
| `advanced.quiet_threshold_db` | 3 | a block is quiet within this of the quietest |
| `advanced.gap_mvdr_loading` | 1 | $L_{\text{gap}}$, in noise floors |
| `advanced.f1_threshold_db` | 2 | $T_1$, the per-packet check |

The `advanced` values are the [[validated settings]]: any other value is accepted, and every
result it produces is flagged as outside them.
