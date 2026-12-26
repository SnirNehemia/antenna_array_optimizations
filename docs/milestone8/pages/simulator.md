# The link simulator and how it scores

The bench is the simulator behind every number in our reports, behind one configuration file
and a GUI. It builds the samples an array receives on an OFDM link with a jammer, hands each
packet's buffer to the methods, and scores the weights they return against the best possible
weights (the [[oracle]]) and against the same link with no jammer. The validated link is 20 MHz
Wi-Fi (802.11a/g); any OFDM link can be configured. Wi-Fi is the yardstick, not the scope: the
methods see only samples and never use the waveform's structure.

The code is in `source/sim/` (the link), `source/array/` (the arrays and the hardware),
`source/score/` (the score) and `source/bench/` (runs, statistics, the preview, the sweep).

---

## The link: idle gaps and packets on one clock

The link runs on one continuous sample clock at the link's sample rate: 20 MS/s for the
validated Wi-Fi link (1 µs = 20 samples). Each [[step]] is an idle [[gap]] of `link.gap_us`
followed by a [[packet]]. For the validated link:

| | Samples | Time |
|---|---|---|
| [[OFDM symbol]]: 64-point FFT + 16-sample [[cyclic prefix]] | 80 | 4 µs |
| Packet: 2 [[L-LTF]] symbols + 20 data symbols, 64-QAM | 1760 | 88 µs |
| Shipped gap | 320 | 16 µs |
| Step (gap + packet) | 2080 | 104 µs |

The packet follows the 802.11a/g [[Wi-Fi numerology]]: 52 used [[subcarrier|subcarriers]] of
312.5 kHz (48 data, 4 pilots), DC and band edges empty. The short training field and the SIGNAL
field are left out, because packet timing and frequency synchronisation are assumed perfect.
`gap_us: 0` makes a [[continuous link]]: packets back to back.

**Another OFDM link.** The link section of the configuration holds the protocol as numbers:
the sample rate (the channel's width), the FFT size, the cyclic prefix, the used subcarriers
`[first, last]` on each side of DC, the pilot subcarriers, and the [[rate table]]. The
**preset** list of Setup > Link fills them for three links. The QAM order, the packet length and
the gaps stay as you set them.

| Preset | Sample rate | FFT | Prefix | Used (data + pilots) | Rates | Validated |
|---|---|---|---|---|---|---|
| Wi-Fi 20 MHz (802.11a/g) | 20 MS/s | 64 | 16 | ±1..26 (48 + 4) | 6 to 54 Mb/s | yes |
| Wi-Fi 40 MHz (802.11n, HT40) | 40 MS/s | 128 | 32 | ±2..58 (108 + 6) | 13.5 to 135 Mb/s | no |
| Wi-Fi 80 MHz (802.11ac, VHT80) | 80 MS/s | 256 | 64 | ±2..122 (234 + 8) | 29.3 to 390 Mb/s | no |

The 40 and 80 MHz presets take the standard's subcarriers and pilots. Their rates are MCS 0 to
7 (HT) and 0 to 9 (VHT), one spatial stream, 800 ns guard interval. Each rate's MER threshold
is the standard's transmit EVM limit for its modulation and code rate. Any other OFDM protocol
(LTE, a military data link) is entered as its own numbers and rate table; the app's note under
the fields shows what they give (subcarrier spacing, symbol and packet length, data and pilot
subcarriers). A link other than the validated one runs the same methods unchanged, and every
result says it is not validated.

A non-Wi-Fi link's two training symbols carry a fixed BPSK sequence instead of the L-LTF, and its
pilots carry +1; neither changes the score. Every time in the configuration must be a whole
number of samples at the sample rate, gap MVDR's 4 µs [[block]] included (the error gives the
nearest whole number). A channel wider than an array's CST sweep needs a sweep that covers it,
or no sweep folder (the [[linear-phase band]]): the geometry check refuses the narrower sweep.
Gap MVDR needs idle time before each packet; on a continuous link (minimum idle 0) only max SINR
runs.

What a method receives is the [[buffer]]: the gap and the packet of one step, sampled on every
element. Everything else the simulator knows (where the packet starts, the jammer's direction,
spectrum and timing, the hardware's errors) goes only to the scorer and the oracle.

![Four steps of the link with a pulsed jammer (period 100 µs, duty 0.5): the gaps (light), the packets (dark) and the jammer's gate on the same clock. A period that is not a multiple of the 104 µs step drifts through gaps and packets.](figures/sim_timeline.png)

---

## The jammer: spectrum and gate

**Spectrum.** A jammer other than a chirp is a sum of spectral lines, each arriving with its own steering vector,
so a wideband jammer is not one direction across the band to the array. This is why one weight
vector cannot always null a wideband jammer as deeply as a tone.

| `jammer.spectrum` | Lines | Setting |
|---|---|---|
| [[CW jammer\|cw]] | one tone | `cw_offset_mhz`, inside the channel (±10 MHz for Wi-Fi 20) |
| [[partial-band jammer\|partial_band]] | lines tiling [low, high], 8 per subcarrier spacing | `band_mhz: [low, high]` inside the channel |
| [[barrage jammer\|barrage]] | lines tiling the whole channel | none |
| [[chirp jammer\|chirp]] | not lines: one tone that sweeps, over and over (below) | `chirp_width_mhz`, `chirp_period_us` |

The jammer's power is its total in the receiver's channel (the sample rate wide) over the noise
in that band: a tone of the same [[JNR]] is denser where it sits.

**The chirp.** One tone starts at the low end of its band, rises steadily to the high end, jumps
back and starts again. It is the common waveform of real jammers: in a published measurement of
18 GPS jammers, all swept a tone and most were chirps, with sweeps of 1 to 27 µs (9 µs on average)
and widths mostly under 20 MHz, a few near 60 MHz (Mitch et al., *Signal Characteristics of Civil
GPS Jammers*, ION GNSS 2011). With $\tau$ the time since the sweep began, $B$ the width and
$T_c$ the sweep time, the tone's offset from the carrier is

$$
f(\tau) = -\frac{B}{2} + B\,\frac{\tau}{T_c}
$$

- **Setting it.** With nothing better known, use the preset, 20 MHz in 9 µs: the channel's width
  and the average measured sweep time. No measured table for 2.4 GHz jammers was found, so this
  carries the GPS numbers over.
- **Wider than the channel.** The width may exceed the channel. The receiver's channel filter
  (ideal here) then passes the tone only while it is inside, so the jammer arrives as one short
  pulse per sweep. Its share of the time is the channel's width over the chirp's.
- **Its power.** The JNR is the tone's power while it is inside the channel.
- **Where the sweep starts**, and the tone's phase, are drawn once per run. The gate below
  applies on top, so a chirp can also be pulsed or switched on during the run.

![Two chirps against the 20 MHz channel (shaded): the typical one, 20 MHz in 9 µs, always inside it, and one of 60 MHz in 27 µs, inside it a third of the time.](figures/sim_chirp.png)

**Gate.** The jammer transmits at sample $s$ when

$$
\left(T = \infty \;\text{ or }\; \operatorname{mod}(s - s_0,\, T) < \text{duty}\cdot T\right)
\quad\text{and}\quad s_{\text{on}} \le s < s_{\text{off}}
$$

with the [[pulse period]] $T$ (`period_us`; `null` for a continuous jammer), the [[duty]]
(`duty`), the [[pulse phase]] $s_0$ (`phase_us`, or `random`: drawn once per run, uniform over
the period) and the switch-on and switch-off times (`on_us`, `off_us`). The gate runs through
gaps and packets alike, so any period and duty are allowed: pulses drift through the frame, or
keep their place in it when the period is a multiple of the step.

![The three jammer spectra against the 52 used subcarriers (shaded): a CW tone between two subcarriers, a partial-band jammer and a barrage jammer.](figures/sim_spectra.png)

---

## The array and the hardware

**The [[array model]]** is read from [[CST export|CST far-field exports]], one file per element
(`.ffs`, or `.txt` in V/m or gain units), on the CST angle grid (θ from the z axis, φ from the x
axis). The [[steering vector]] toward a direction is the [[element pattern|elements' complex patterns]]
there, at the component you choose (`Copol`, `Cross`, `Theta` or `Phi`). A planar array has a
[[theta mirror]]: it cannot tell θ from 180° − θ.

**The band.** Across the channel (20 MHz for Wi-Fi) the response changes with frequency. Two models:

- **[[measured band]]** (a sweep: the array folder holds several frequencies, or `sweep_folder` names a folder of them): CST exports at several frequencies; at each
  direction the element vectors are interpolated in frequency by the polynomial through all the
  swept points. Element match, pattern drift and coupling are all in it. Between swept points
  this matches CST to −79 dB in the worst direction. A frequency outside the sweep is an error:
  the polynomial is never extrapolated. Both example sweeps cover 2390–2410 MHz.
- **[[linear-phase band]]** (the carrier's exports only): the pattern is held at the carrier and each
  element gets a true time delay from its fitted [[phase centre]]. Good for most directions, but
  it limits a null to about −33 dB at the channel edge.

**The hardware** is not the model. Each run draws one [[hardware build]] with the
[[calibration error|calibration errors]] of `hardware`:

$$
t_n(\theta,\phi,f) = e_n(\theta,\phi,f)\; g_n\,\left(1 + \sigma\, z_n(\theta,\phi)\right)
\qquad g_n = 10^{b_n/20}\, e^{j\beta_n}
$$

$b_n$ and $\beta_n$ are Gaussian with the [[gain RMS]] and [[phase RMS]]; $z_n$ is a smooth
unit-variance random ripple over the sphere with the [[correlation length]] $\ell$, scaled by the
[[pattern noise]] $\sigma$. The error is frozen for the run and the same across the band. The
signal and the jammer reach the elements through this truth; the methods know only the model.
Build $k$ goes with run seed $k$, so the same seeds give the same hardware.

**Directions.** The configuration gives the signal and the jammer as full (θ, φ). The bench checks
the geometry before it runs: a signal direction the array does not [[illumination|illuminate]]
(more than 40 dB below its best direction) is an error; a jammer inside the [[guard sector]] (half the wider 3 dB
beamwidth around the signal) is a warning, because no method can null it without losing the
signal.

**Powers.** `power.reference` says what the configuration's SNR and JNR refer to. The noise power is 1
at every port, and a source of power $P$ reaches element $n$ as $P\,\lvert e_n\rvert^2$:

$$
\text{port:}\quad P = \frac{10^{\text{SNR}/10}}{\operatorname{mean}_n \lvert e_n\rvert^2}
\qquad\qquad
\text{isotropic:}\quad P = 10^{\text{SNR}/10}
$$

and the same for the jammer, with $e_n$ toward it. **Port** ([[port SNR]]): what one element of this array
receives, averaged over its elements; the element gain cancels. **Isotropic**: what a 0 dBi antenna
would receive at the array's place; each array's gain counts. The conversion uses the clean model, not the
calibration errors. Isotropic assumes that every port has the same receiver noise, and that it is
stronger than the noise from outside. When to use which:
[Which choice answers which question](user_guide.html#which-choice-answers-which-question).

---

## The score

The score is analytic, computed from the weights and the truth, not measured on demodulated
symbols. For each data subcarrier $k$ of each data symbol, the error-to-signal ratio is

$$
r_c = \frac{\sigma^2\lVert\mathbf{w}\rVert^2 + \sum_{\ell} P_\ell \left\lvert\mathbf{w}^{H}\mathbf{t}_j(f_\ell)\right\rvert^2 \lvert D_{\ell k}\rvert^2/64}{(64/52)\,P_s\left\lvert\mathbf{w}^{H}\mathbf{t}_s(f_k)\right\rvert^2}
$$

(64 is the validated link's FFT size $N$ and 52 its used subcarriers; another link uses its own.)
$D_{\ell k}$ is line $\ell$'s leakage into subcarrier $k$ through the receiver's $N$-sample FFT
window, with the jammer's gate inside that window: a pulse that covers part of a window leaks
into every subcarrier. (A [[chirp jammer]] is not made of steady lines. Its term is the
receiver's FFT of the beamformed jammer samples of that packet, $\lvert J_k\rvert^2/64$.) For a line $\delta = \nu_\ell - k$ bins from the subcarrier, on for the
samples $a$ to $b$ of the window ($L = b - a + 1$), the leakage is a geometric sum, computed in
closed form:

$$
D_{\ell k} = \sum_{n=a}^{b} e^{\,j2\pi n\delta/N}
= e^{\,j\pi\delta(a+b)/N}\,\frac{\sin(\pi\delta L/N)}{\sin(\pi\delta/N)}
$$

($L$ when $\delta = 0$); a window with several on-runs sums them. The memory is then one value
per subcarrier and line, whatever the FFT size. Then, per packet,

$$
\text{MER} = -10\log_{10}\left(\operatorname{mean}_c\, r_c\right)
\qquad
\text{SINR} = 10\log_{10}\left(2^{\operatorname{mean}_c \log_2(1 + 1/r_c)} - 1\right)
$$

- [[MER]] is what an [[EVM]] meter reads after the receiver: the mean error power.
- The [[output SINR]] is the capacity-equivalent [[SINR]]: the flat SINR with the same Shannon rate as
  the subcarriers. The two differ when the subcarriers differ: a CW tone that ruins a few
  subcarriers lowers the MER much more than the SINR.
- The **rate** is the highest rate of the link's [[rate table]] whose MER threshold the packet
  meets; 0 below the lowest threshold: the packet is lost. The validated link's table is the
  802.11a/g one:

| MER (dB) ≥ | 5 | 8 | 10 | 13 | 16 | 19 | 22 | 25 |
|---|---|---|---|---|---|---|---|---|
| Rate (Mb/s) | 6 | 9 | 12 | 18 | 24 | 36 | 48 | 54 |

The MER is the ideal-channel one: the receiver's own channel-estimate error is not in it. A test
demodulates the simulated packets with an ideal receiver and compares. The two agree within
0.02 dB on irregular_array_4. On patchs_with_monopoles the analytic MER is the better one, by 0.13
to 0.18 dB in the test and by up to 0.25 dB in a wider check, with or without a jammer. The cause
has not been traced. It shifts every line of a plot by about the same amount, so the losses to the
oracle are little affected.

### The references

- **The oracle**: the best single weight vector, computed from the truth (the jammer's
  direction, spectrum and power, the hardware's errors), with no signal in its covariance. On a
  packet the jammer touches it is the jammer-on optimum, otherwise the jammer-off one. For a chirp,
  which is elsewhere in the channel in each packet, it is the optimum for that packet's own jammer
  samples. No method
  can beat it with one weight vector over the band, so every method's **loss to the oracle** is
  at least 0 dB.
- **No jammer** ([[no-jammer reference]]): the same link with the jammer off, received with the jammer-off oracle: the
  best the link can do. The **loss to no jammer** is everything the jammer still costs after
  mitigation.
- **The [[plain beam]]**: the matched beam toward the signal, no nulling: what the jammer costs
  without mitigation.

---

## A run, a single run and a sweep

- A **[[run]]** is one seed: one hardware build, one random draw of data, noise, jammer phases
  and pulse phase, `settle_packets` packets that are not scored (the methods' memory fills),
  then the scored packets: at least `scored_packets_min`, and at least `jammer_periods_min`
  pulse periods (or sweeps, for a chirp). A run that would need more than `packets_max` packets is refused before it
  starts.
- **Per run**, over the scored packets: the MER with error powers averaged
  ($-10\log_{10}$ of the mean of $10^{-\text{MER}/10}$), the capacity-equivalent SINR, the mean
  per-packet rate and the rate at the median packet MER, and the losses to the oracle and to no
  jammer. The **[[time to null]]**: from the jammer's switch-on, or from the start of the step
  whose packet it first reaches if that is later, to the end of the first packet from which the
  loss to the oracle (in MER) stays at or below 1 dB for 5 packets in a row. The settle's packets
  count.
- A **single run** is the configured pair over every seed; the summary is the median over runs,
  with the 90th percentile of the loss to the oracle and the mean of the per-packet rate. If
  half the runs or more never null, the time to null is "never".
- A **sweep** repeats this over a list of SNRs × JNRs ([[cell|cells]]), for every array and
  every direction pair. Max SINR's loading is either the one configured, in every cell (what a
  deployment does), or the rule at each cell's own SNR (`sweep.loading: rule`).

The same seeds give the same numbers with a pool of workers or without one.

---

## The preview

The sweep's **[[preview]]** takes seconds instead of minutes. It treats the jammer as
continuous (no pulse, no switch-on) and each covariance as its expected value, with the truth's
steering at every subcarrier and jammer line:

$$
\mathbf{R}_{\text{gap}} = \mathbf{J} + \sigma^2\mathbf{I}
\qquad
\mathbf{R}_{\text{packet}} = \mathbf{S} + \mathbf{J} + \sigma^2\mathbf{I}
$$

Max SINR uses the gap and the packet in proportion to their lengths; gap MVDR uses the gap (and
the head's packet samples if the minimum idle time is longer than the gap), with a perfect
detector; the per-packet check compares the two methods' expected output power per block type.
It leaves out the sample covariance's own noise, the detector's mistakes, a pulse's timing and
the time to settle. It is always labelled a preview, and its accuracy against the simulation is
on the [Validation](validation.html) page.
