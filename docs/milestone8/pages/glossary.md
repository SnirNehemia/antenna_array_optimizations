# Glossary

Every term, symbol and unit the pages use, grouped by topic. Each entry lists the pages that
use it. Conventions: angles in degrees in the configuration and the displays, radians inside the
formulas; powers in dB are $10\log_{10}$ of a power ratio. **$\lambda$ is the forgetting factor**
everywhere, as in the code; the wavelength is written $\lambda_0$.

---

## The array and its signals

### Array model

What the receiver knows about its array: the complex far-field pattern of every element from CST
exports, on the CST angle grid, at the carrier and (with a sweep) across the band. The methods
compute their [[steering vector|steering vectors]] from it. The simulator's signals come instead
from the [[hardware build]], which differs from the model by the [[calibration error]].

### Element pattern

One element's complex far field $e_n(\theta, \phi, f)$, in √(realized gain), read from a CST export
at the chosen polarization component (`Copol`, `Cross`, `Theta` or `Phi`). θ is measured from the
z axis, φ from the x axis, as in CST.

### CST export

The far-field files the bench reads: one file per element, either `.ffs` (CST's far-field source
format) or `.txt` (the far-field table, with the field in V/m or in gain units). A frequency
sweep is the same at several frequencies, in the array's folder or in one of its own
([Preparing your arrays](inputs.html)).

### Embedded element pattern

One element's far field with the whole array in place and the other ports terminated, as CST
computes it when each port is excited in turn. It holds the coupling to the neighbours and the
port's own mismatch, so it is what the element receives inside the array.

### Steering vector

$\mathbf{e}(\theta, \phi, f) = [e_1, \dots, e_N]^{T}$: the elements' complex responses to a plane
wave from (θ, φ) at frequency $f$. $\mathbf{e}_s$ is the model's steering toward the signal at the
carrier; $\mathbf{t}_s$, $\mathbf{t}_j$ are the hardware's true steering toward the signal and the
jammer.

### Weights

The complex numbers $\mathbf{w}$ that combine the $N$ element signals into one output
$y = \mathbf{w}^{H}\mathbf{x}$. Every weight vector in the bench is normalised so that
$\mathbf{w}^{H}\mathbf{e}_s = 1$: the signal direction passes with unit gain.

### Measured band

The band model used when a CST frequency sweep is given: at each direction, every element's
response is interpolated across the channel by the polynomial through all the swept frequencies.
It holds element match, pattern drift and coupling. Never extrapolated beyond the sweep.

### Linear-phase band

The band model used without a sweep: each element's pattern is held at its carrier value and
delayed by its [[phase centre]]'s path length, $e_n(f) = e_n(f_0)\exp\left(j2\pi\frac{f-f_0}{f_0}\,\mathbf{d}_n\cdot\mathbf{u}\right)$, with
$\mathbf{d}_n$ in wavelengths $\lambda_0$ and $\mathbf{u}$ the direction.

### Phase centre

The point $\mathbf{d}_n$ from which an element's far-field phase looks like a spherical wave,
fitted from its carrier pattern. Used by the [[linear-phase band]].

### Port SNR

The signal power one element port receives over the receiver noise in the channel (20 MHz for Wi-Fi),
averaged over the elements: the figure a link budget or a spectrum analyser on one port gives.
Units: dB.

### Power reference

What the SNR and JNR you set refer to (`power.reference`, Setup > Power). *Port*: what one element port
receives ([[port SNR]]), the same for every array; to compare algorithms. *Isotropic*: what a lossless
0 dBi antenna would receive at the array's place, the same incoming signal for every array, whose own gain
then counts; to compare arrays. The port level is the isotropic level plus the mean element gain in
that direction.

### Array gain

The realized gain of the array's best beam toward a direction: $10\log_{10}\sum_n \lvert e_n\rvert^2$,
the mean element gain plus $10\log_{10}N$. With no jammer, the output SNR over the channel is the isotropic SNR
plus this gain. Units: dBi.

### JNR

Jammer-to-noise ratio: the jammer's total power in the channel (20 MHz for Wi-Fi) over the noise, per
element port (averaged over the elements) or at an isotropic antenna, as the [[power reference]] says. The
measured numbers on these pages are per port unless stated. Units: dB.

### Guard sector

The cone around the signal direction inside which a jammer cannot be nulled without losing the
signal: half the wider 3 dB beamwidth of the plain beam, measured in θ and across. A jammer
inside it is warned about, and the run goes on.

### Angle between directions

The true angle on the sky between two (θ, φ) directions, $\arccos(\mathbf{u}_1\cdot\mathbf{u}_2)$
(computed in an atan2 form that stays accurate near 0° and 180°). Compared with the guard sector.

### Illumination

Whether the array can receive the signal direction at all: its matched-filter power there against
the best direction on the grid. More than 40 dB below, the direction is refused.

### Theta mirror

A planar array cannot tell θ from 180° − θ: the steering vectors are identical. Harmless for
nulling (a null at the mirror is the same null); reported for the display.

---

## Covariance and weights

### Covariance

$\mathbf{R} = E[\mathbf{x}\mathbf{x}^{H}]$, the $N\times N$ matrix of the element signals'
powers and cross-correlations. The methods estimate it from samples (the sample covariance
$\frac{1}{n}\mathbf{X}\mathbf{X}^{H}$ of $n$ snapshots $\mathbf{X}$) and update it once per packet.
$\mathbf{R}_{\text{in}}$ is gap MVDR's interference-plus-noise covariance, learned without the
signal.

### Forgetting factor

$\lambda$: each update keeps $\lambda$ of the old covariance and adds $1-\lambda$ of the new
samples', so the memory is about $1/(1-\lambda)$ packets. Validated: $\lambda = 0.9$, about 10
packets.

### Noise floor

$\sigma^2$: the receiver noise power per element, read off a covariance as the median of the lower
half of its eigenvalues (the jammer and the signal take only a few). Loadings are counted in
noise floors.

### Diagonal loading

Adding $L\sigma^2\mathbf{I}$ to the covariance before inverting it: a floor under every direction.
Directions stronger than the floor are nulled, weaker ones left alone. Symbol $L$; units: noise
floors.

### Loading window

The range of loadings that work for max SINR: above the [[signal cancellation]] level
$\varepsilon N\,\text{SNR}$ and below the jammer $N\,\text{JNR}$, in noise floors.

### Loading rule

$L = \varepsilon N\,\text{SNR}_{\text{top}}$: max SINR's loading, on the window's lower edge for
the highest SNR the link expects, per port. Computed from the assumed calibration errors and the
[[element spread]].

### Steering mismatch

$\varepsilon^2 = 1 - \lvert\mathbf{e}_s^{H}\mathbf{t}_s\rvert^2/(\lVert\mathbf{e}_s\rVert^2\lVert\mathbf{t}_s\rVert^2)$:
the share of the signal that arrives outside the model's look direction. Expected value
$\varepsilon^2 = (1 - s/N)\left(\phi^2 + (\frac{\ln 10}{20}g)^2 + 10^{\sigma_p/10}\right)$. $\varepsilon$ is
its square root.

### Element spread

$s = N\sum_n\lvert e_n\rvert^4/\left(\sum_n\lvert e_n\rvert^2\right)^2$ toward the signal: 1 when
every element receives the direction equally, up to $N$ when one element does all the
receiving.

### Signal cancellation

A beamformer whose covariance contains the signal, steered with a slightly wrong
$\mathbf{e}_s$, treats the mismatched part of the signal as interference and cancels part of the
signal with it. Also called self-nulling. The cause is the [[steering mismatch]]. It grows with
the SNR; loading limits it. The signal cancellation level,
$\varepsilon N\,\text{SNR}$, is the loading at which it costs 3 dB.

---

## Calibration error

### Calibration error

How far the real units differ from the array model. Modelled per element as a frozen complex
gain error and a smooth pattern ripple ([[phase RMS]], [[gain RMS]], [[pattern noise]],
[[correlation length]]). The configuration holds two sets: the simulated hardware's (the truth)
and the ones the loading rule assumes.

### Phase RMS

The standard deviation over elements of each element's fixed phase error. Units: degrees.

### Gain RMS

The standard deviation over elements of each element's fixed gain error. Units: dB.

### Pattern noise

$\sigma_p$: the RMS size of a smooth random ripple multiplying each element's pattern,
$1 + \sigma z_n(\theta, \phi)$. Units: dB (−30 dB is a 3 % ripple in amplitude). `null`: none.

### Correlation length

$\ell$: the angular scale of the pattern ripple; two directions further apart than about $\ell$
have independent errors. Units: degrees.

### Hardware build

One draw of the calibration errors, frozen for a run: the truth the simulator receives through.
Build seed $k$ goes with run seed $k$.

---

## The methods and the references

### MVDR

Minimum-variance distortionless response: the weights that minimise the output power with the
look direction held at unit gain, $\mathbf{w} = \mathbf{R}^{-1}\mathbf{e}_s/(\mathbf{e}_s^{H}\mathbf{R}^{-1}\mathbf{e}_s)$.
On the full covariance (signal included) it is also called MPDR (minimum power).

### Max SINR

The loaded MVDR on everything the array receives, the signal included; the bench's method for
links without idle time. See [Max SINR](max_sinr.html).

### Gap MVDR

The MVDR on a covariance learned only in the link's idle time, with a per-packet check against
max SINR. See [Gap MVDR](gap_mvdr.html).

### Oracle

The best single weight vector, computed from the truth (the jammer's direction, spectrum and
power, the hardware's errors), with no signal in its covariance. The yardstick: no method can do
better with one weight vector over the band. "Loss to the oracle" is how much worse a method is.

### No-jammer reference

The same link with the jammer off, received with the best beam: what the link would deliver
without a jammer. "Loss to no jammer" is everything the jammer still costs after mitigation.

### Plain beam

The matched beam toward the signal, $\mathbf{w} = \mathbf{e}_s/\lVert\mathbf{e}_s\rVert^2$: no
nulling. Shows what the jammer costs without mitigation.

### Information rule

What a method may use: the buffer of samples, the array model, its configured settings and its
own memory. Never the jammer's direction, power or timing, nor where the packet starts.

---

## Gap MVDR's detector

### Buffer

The samples one method call receives: from the end of the previous packet to the end of this
one, on every element.

### Minimum idle time

The idle time the link guarantees before every packet (`link.min_idle_us`). Gap MVDR learns
from it without checking it, so it must not exceed what the link guarantees. 0 means a
[[continuous link]].

### Head and tail

The head is the first minimum-idle-time of the buffer, which holds no signal by the link's
guarantee; the tail is the rest (any extra idle time, then the packet).

### Block

The detector's unit of time (`advanced.block_us`): 4 µs, 80 samples at 20 MS/s, one OFDM symbol
of the validated link.

### Quiet block

A block whose power, at the output of the previous gap weights, is within the
[[quiet threshold]] of the quietest block; every block before the last quiet one counts as quiet
too.

### Quiet threshold

How far above the quietest block a block may be and still count as quiet: 3 dB (validated).

### Suspicious packet

A buffer in which more than half of the tail's blocks come out quiet: the detector could not see
the packet (typically the first one after a jammer switches on). It is learned from the head
only.

### Per-packet check

Gap MVDR's comparison with max SINR, which runs alongside: if in any 4 µs block of the tail the
gap weights' output exceeds max SINR's by more than $T_1 = 2$ dB, the packet gets max SINR's
weights. Named F1 in the studies.

### Onset

The first packets after a jammer switches on, before the methods' memory has learned it.

### Held null

A null kept on a jammer that has stopped, until the forgetting factor erases it.

### Frame-locked pulse

A pulsed jammer whose period is a multiple of the packet step, so it keeps its place in the
frame and may never reach the idle time.

### Reactive jammer

A jammer keyed by the wanted packets: on when the link transmits, off in its idle time.

### Validated settings

The `advanced` values the measured results were obtained with: $\lambda = 0.9$, 4 µs blocks, a
3 dB quiet threshold, $L_{\text{gap}} = 1$, $T_1 = 2$ dB. Other values are accepted, and every
result they produce is flagged.

---

## The jammer

### CW jammer

A single tone (continuous wave) at an offset from the carrier inside the channel.

### Partial-band jammer

Noise filling a frequency band [low, high] inside the channel.

### Barrage jammer

Noise filling the whole channel: the link's sample rate wide (20 MHz for Wi-Fi 20).

### Chirp jammer

One tone that sweeps a band from its low end to its high end, then starts again, over and over. It
is described by its width (MHz) and the time of one sweep (µs). Typical of real jammers: sweeps of
about 9 µs. A chirp wider than the channel arrives as one short pulse per sweep. See
[The simulator](simulator.html#the-jammer-spectrum-and-gate).

### Pulse period

The time from one jammer pulse's start to the next (`jammer.period_us`); `null` for a jammer
that is on all the time.

### Duty

The share of each period the jammer is on, in (0, 1].

### Pulse phase

When the first pulse starts on the link's clock (`jammer.phase_us`), or `random`: drawn once per
run, uniform over the period.

---

## Wi-Fi and OFDM

### OFDM symbol

One block of orthogonal frequency-division multiplexing: one value per subcarrier turned into
time samples by an inverse FFT, with a [[cyclic prefix]] in front. Wi-Fi 20 MHz: 64 values,
80 samples, 4 µs.

### Subcarrier

One frequency bin of an OFDM symbol; the bins are the sample rate / the FFT size apart. Wi-Fi
20 MHz has 64, 312.5 kHz apart, and uses 52: 48 carry data, 4 carry known pilots; DC and the
band edges are empty.

### Cyclic prefix

The last samples of each OFDM symbol, copied to its front, so echoes shorter than it do not mix
symbols: 16 samples (0.8 µs) for Wi-Fi 20 MHz.

### L-LTF

The legacy long training field: two known BPSK OFDM symbols at the start of a Wi-Fi packet, from
which a receiver estimates the channel.

### Wi-Fi numerology

The 802.11a/g 20 MHz frame as numbers: 20 MS/s, 64-point FFT, 16-sample cyclic prefix, 52 used
subcarriers (48 data, 4 pilots). The validated link of the bench; the methods do not use it.

### Link preset

A known OFDM link whose numbers Setup > Link fills in: Wi-Fi 20 MHz (802.11a/g, the validated
one), Wi-Fi 40 MHz (802.11n) and Wi-Fi 80 MHz (802.11ac). Any other link is entered as its own
numbers: sample rate, FFT size, cyclic prefix, used and pilot subcarriers, and rate table.

### Rate table

The rate a packet's MER supports: the highest rate whose MER threshold the packet meets; below
the lowest the packet is lost. Part of the link. The validated one is 802.11a/g's: 6, 9, 12, 18,
24, 36, 48, 54 Mb/s (BPSK 1/2 to 64-QAM 3/4) at 5, 8, 10, 13, 16, 19, 22, 25 dB.

---

## The link and the score

### Gap

The idle time before a packet, when the wanted transmitter is silent (`link.gap_us`).

### Packet

One transmission: two training symbols ([[L-LTF]] on Wi-Fi) and the data symbols. In the
shipped link, 20 data symbols of 64-QAM: 1760 samples, 88 µs.

### Step

A gap and its packet; 2080 samples (104 µs) in the shipped link.

### Continuous link

A link with no idle time between packets (`gap_us: 0`, `min_idle_us: 0`): gap MVDR cannot run,
and the bench uses max SINR.

### MER

Modulation error ratio: the received constellation's mean signal power over its mean error power,
after the receiver. Units: dB. The number an EVM meter reports.

### EVM

Error vector magnitude: the RMS error of the received constellation relative to its RMS
amplitude, in percent or dB; $\text{EVM}_{\text{dB}} = -\text{MER}$.

### SINR

Signal to interference-plus-noise ratio: the signal power over the jammer and noise power at the
beamformer's output.

### Output SINR

The capacity-equivalent SINR over the band: the flat SINR that would carry the same Shannon rate
as the packet's subcarriers. Units: dB.

### Run

One seed: one hardware build and one random draw of the link, settled for `settle_packets`, then
scored.

### Cell

One SNR × JNR point of a sweep, holding every run (pairs × seeds) at that point.

### Time to null

From the jammer's switch-on, or from the start of the step whose packet it first reaches if that
is later, to the end of the first packet from which the loss to the oracle (in MER) stays at or
below 1 dB for 5 packets in a row. The settle's packets count. "never": the method did not get
there in half the runs or more.

### Jammer map

The link's level, loss or rate for a jammer at every direction of a grid over the sky, the signal
held at one direction, one [[preview]] per direction. Its SNR and JNR follow the
[[power reference]]. Summarized per array over the sky, each direction weighted by its solid
angle: (cos(θ − h) − cos(θ + h))·Δφ for a step Δφ = 2h, clipped at the poles, so the weights sum
to 4π over the sphere.

### Preview

The sweep's fast engine: each method at the expected steady state of its covariance, with a
continuous jammer and a perfect detector, scored by the same formulas. Labelled a preview.
