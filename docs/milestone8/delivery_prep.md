# Delivery day: preparation notes

Internal. Not part of the package. Written 2026-12-18 for the delivery on Monday 28 December 2026.

These notes hold the frank version: weak spots, numbers that moved, and answers to hard questions.
The customer's pages (`Milestone 8/docs/`) are the place to point people to; every answer below
says which page backs it. Numbers are medians over runs, as loss to the oracle in dB, unless
stated.

The audience is mostly antenna engineers, with engineers who own the link protocol and the
channel beside them. Expect questions about **exports, geometry and calibration** from the first
group and about **timing, MER and other protocols** from the second.

---

## 1. The story in one minute

1. An adaptive array keeps its beam on the wanted signal and puts a null on the jammer. The hard
   part is learning the jammer without also learning, and cancelling, the signal.
2. **Gap MVDR** learns the jammer in the link's idle time, when the wanted transmitter is silent and
   the jammer is not. Its estimate never holds the signal, so it has nothing to tune and cannot
   cancel the signal. Result: within 0.3 dB of the best possible weights in all 48 test cells.
3. **Max SINR** learns from everything. It works on links that never go quiet, but it needs a
   loading, which we set with a rule from two numbers the user knows: the top of the SNR range and
   the units' calibration accuracy. It loses 2–6 dB at SNR 20 on imperfect hardware.
4. Neither method uses a preamble, pilots or frame structure, so neither is tied to Wi-Fi. Wi-Fi
   20 MHz is the yardstick because MER and data rate are familiar measures.
5. The package is a test bench: run both methods on your own CST exports, any in-band jammer, any
   pulse pattern, and read the cost in MER, output SINR and Mb/s. It reproduces our study numbers
   to 10⁻⁷ dB.

**If they remember one sentence:** *learn the jammer when your own transmitter is quiet, and the
signal can never be cancelled.*

---

## 2. Numbers to know

| What | Number | Page |
|---|---|---|
| Gap MVDR, continuous CW jammer, 2 arrays × 12 pairs, SNR 5 and 20, JNR −5 to 40, clean and with calibration errors | within **0.30 dB in 48 of 48 cells** (SNR 0: 24 of 24) | Gap MVDR, Validation |
| Gap MVDR at SNR 25 and 30 | within 0.3 dB; its check never switched | Gap MVDR |
| Any spectrum inside the channel (tone on or between subcarriers, partial band, barrage) | within **0.07 dB** | Gap MVDR |
| Pulses 8 µs and 100 µs apart, any duty | at most 0.68 dB | Gap MVDR |
| Jammer switching on (SNR 20, JNR 30–50) | **0.02 dB** over the jammed packets | Gap MVDR |
| Max SINR, irregular_array_4, SNR 20, calibration errors, JNR −5 / 0 / 5 / 10 / 20 / 40 | 2.95 / 3.79 / 5.66 / 6.39 / 3.45 / 2.27 dB | Max SINR, Validation |
| Max SINR, all continuous jammers, both arrays, calibration errors | 0.2–1.2 dB at SNR 5; 1.2–6.6 dB at SNR 20; up to 9.6 and 15 dB at SNR 25 and 30 | Max SINR |
| No mitigation (plain beam), irregular_array_4, SNR 20, JNR 20 / 40 | 19.35 / 39.31 dB lost | Validation |
| Calibration errors used throughout | 1° phase RMS, 0.5 dB gain RMS, −30 dB pattern noise | everywhere |
| The loading rule | L = ε · N · SNR_top, in noise floors | Max SINR |
| L for irregular_array_4 at SNR_top 20 dB (the app) | **50.83** (ε² = −23.94 dB, N = 8) | Loading calculator |
| The ε² formula against Monte Carlo, 7 arrays | within 0.13–0.51 dB (median over directions) | Max SINR |
| SNR set 10 dB too low / too high (max SINR) | median 8–15 dB lost / 0.1–1.1 dB | Max SINR |
| The per-packet check's threshold T1 | 2 dB; 0.74 dB margin over 322,272 packets that must not switch | Gap MVDR |
| Memory λ | 0.9: about 10 packets (≈ 1 ms on the Wi-Fi link) | Gap MVDR |
| Held null after a 40 dB jammer stops | fades 0.46 dB per packet: about 87 packets, 9 ms | Gap MVDR |
| Wi-Fi 20 link in the bench | 16 µs gap + 88 µs packet = 104 µs step; 80-sample blocks (4 µs) | Simulator |
| Rate table (MER ≥ dB → Mb/s) | 5→6, 8→9, 10→12, 13→18, 16→24, 19→36, 22→48, 25→54 | Simulator |
| Analytic MER against an ideal receiver demodulating the packets | within 0.02 dB (irregular_array_4), 0.13–0.18 dB better (patchs_with_monopoles; cause not traced) | Validation (P5) |
| Reproduction of the study numbers | 1728 runs, 48 cells, largest difference 2·10⁻⁷ dB | Validation |
| Preview against simulation | median 0.00 / 0.01 dB, worst 0.02 / 0.22 dB (gap MVDR / max SINR) | Validation |
| Tests | R2020a: 89 passed, 0 failed, 1 skipped (themes need R2025a); R2026a GUI suite 26 of 26 | Validation |
| **Comparing arrays** (jammer map, *isotropic*, gap MVDR, SNR 20 and JNR 30): MER with no jammer / median / worst 10 % | irregular_array_4 **36.8 / 36.4 / 35.3 dB**, top rate over 100 % of the sky; patchs_with_monopoles **28.4 / 27.9 / 24.7 dB**, 88 % | Jammer map figure page |
| Jammer map, *per port* (as shipped), gap MVDR, SNR 20, JNR 30, 5° grid: share of the sphere within 1 / 3 dB of no jammer | irregular_array_4 **80 % / 97 %** (median 0.36 dB, worst 10 % 1.52 dB); patchs_with_monopoles 70 % / 87 % (0.44 / 3.85 dB) | Jammer map figure page |
| Jammer map: gap MVDR against the oracle over the sphere | within 0.03 dB over 90 % of the sky (both arrays); max SINR 1.9–2.6 dB at the median direction | Jammer map figure page |
| Array gain / mean element gain toward θ 30°, φ 0° | irregular_array_4 **15.9 / 6.9 dBi**; patchs_with_monopoles **7.5 / −0.3 dBi** (V/m export: assumes CST's 0.5 W) | User guide, "Which choice answers which question" |
| Output SNR with no jammer over the channel, perfect hardware, SNR 20 **per port** / 13.1 **isotropic** (the app's SINR reads 0.9 dB more: the signal fills 52 of 64 subcarriers) | irregular_array_4 29.0 / 29.0 dB; patchs_with_monopoles 27.8 / 20.6 dB | the same |
| Guard sector, as a share of the sphere | irregular_array_4 0.9 % (11°), patchs_with_monopoles 7.8 % (32°) | Jammer map figure page |
| A 5° jammer map of the sphere | 2664 directions × 3 builds, about a minute on one core | User guide |
| Linear-phase band (no sweep) | limits a null to about −33 dB at the channel edge | Simulator |
| Measured band (with a sweep) | matches CST to −79 dB between swept points | Simulator |

**Where the method is weak (say it before they find it):**

| Case | Gap MVDR | Max SINR |
|---|---|---|
| Jammer that stays out of the idle time (locked to the packets, or reactive), SNR 20, JNR 10–20 | 1.4–16.6 dB | 2.0–6.4 dB |
| The same from JNR 40, or at SNR 5 from JNR 20 | 0.00–1.45 dB (the check catches it) | similar or worse |
| Reactive jammer, JNR 20 | 17.5–20.6 dB | |
| Slow pulses (10 ms, duty 0.1), SNR 20, JNR 20 | 2.24 dB (irr4), 3.04–3.75 dB (patchs) | about as much or more |
| Held null (patchs, 1 ms pulses, duty 0.1) | 1.56–1.65 dB; rate within 2 % of the oracle | |
| No idle time at all (continuous link), SNR 20 | 27.5 / 18.1 dB lost: use max SINR (`min_idle_us: 0`) | 2.3–5.0 dB |
| Jammer inside the main beam | no method can null it without losing the signal; the bench warns and runs | same |

---

## 3. The demo (about 10 minutes)

**Before the meeting**

- [ ] On the demo laptop: MATLAB Runtime R2026a **with the Parallel Computing Toolbox add-on**
      (product 35180) installed; unzip the package; run `app\Run_not_my_jam.bat` once.
- [ ] Run the self-check once on that laptop:
      `not_my_jam.exe ..\source\bench_config.yaml check C:\temp\check` must end with `CHECK PASSED`.
- [ ] Start the app **five minutes before** you present: the window takes 20–40 s to open, and the
      first run starts a pool of workers (another 20–30 s).
- [ ] Do one single run before the meeting, so the pool is warm and the tabs are filled.
- [ ] Keep a saved sweep ready (**Load results...** on the Sweep tab) in case **Simulate** is too
      slow to show live; the **Preview** is always fast enough.
- [ ] Open `docs/index.html` in a browser, in a second window.
- [ ] Screen: the app is laid out for 1280 × 720 and larger. On a projector, maximize it.

**The script**

1. **Setup** (1 min). *File > Open example*, irregular_array_4. Show the coloured section key:
   array, scene, methods, run. Open **Directions**, press **Check**: "the bench loads your CST
   exports and checks the geometry before it runs: the jammer is 45° away, outside the main beam;
   the guard sector is half the beamwidth."
2. **Loading calculator** (2 min). **Compute**: "this is the only number max SINR needs from you:
   your SNR range and your calibration accuracy give L = 50.8." Show the window plot: the
   signal cancellation level below, the jammer above, the loading on the cancellation level.
   Run the **Monte-Carlo check**: "Agrees".
3. **Single run** (3 min). Jammer preset *CW tone at +3.28 MHz, continuous*, SNR 20, JNR 20, run
   (Ctrl+R). The tiles: gap MVDR green, max SINR amber, then the per-packet MER. Switch the beam
   view to the 2D map: the null on the jammer (x). Then show the known weak spot: preset *CW
   pulses locked to the packets*, **JNR 40**, run. Checked on 2026-12-18 with the shipped seeds:
   - seeds 20260912 and 7: the pulse never lands in a gap, and the check gives **all 60 scored
     packets** max SINR's weights (marks under the packets): gap MVDR = max SINR, 2.76 and
     1.26 dB;
   - seed 101: the pulse covers the gap, gap MVDR learns it: 0.02 dB;
   - median: gap MVDR 1.31 dB, max SINR 2.58 dB. Use the **seed** menu to show both kinds.

   If you want to show the limit honestly, run it again at **JNR 20**: the check cannot see the
   jammer, and the two runs whose pulse misses the gap lose 17.6 dB (the plain beam's loss) while
   max SINR loses 3.8 dB. Say: "this is the case on the limits table; at SNR 5, or from JNR 40,
   the check catches it." 
4. **Sweep** (3 min). **Preview** on the shipped lists: two maps in seconds. Switch the measure to
   **rate** (Mb/s). Hover a cell. Click a cell: it becomes a single run. Mention **Simulate** for
   the real numbers, with a pool.
5. **Jammer map** (2 min). Set the step to 10° for speed (about 20 s), **Map (preview)**. "The
   signal stays where Setup puts it, and the jammer goes everywhere. Each square is one jammer
   direction." As shipped the map is **per port** and opens on the **loss to no jammer**:
   "80 % of the sky within 1 dB, 97 % within 3 dB, whatever the array's gain". Point at the oracle's
   map: "this is your array's own limit; no algorithm does better". Then gap MVDR's map, nearly the
   same. Hover the dark patch around the signal: "the guard sector, where the jammer is in your main
   beam". Click a direction to show it becomes a single run. To compare arrays, go to
   the 3-minute script below.
6. **Docs** (1 min). Press **?** on any plot: its own page. Ctrl+F: search the docs.

**Comparing two arrays in 3 minutes: per port against the same incoming signal**

*Open `docs/milestone8/demo_two_arrays.yaml`* (**Load config**): both arrays, signal θ 30°, jammer θ 75°,
SNR 12 dB, JNR 30 dB, a 15° map, shipped *per port*. SNR 12 is chosen so that the rates differ: at SNR 20
both arrays reach 54 Mb/s and the point is lost. Before the meeting: open it, press **Preview** on the
Sweep tab once and **Map (preview)** once (about half a minute each, the arrays load then), so the arrays are loaded and the per-port map is there.

1. **Setup > Power** (30 s; close *Arrays* and *Directions* to see it). It says *per port: compare
   algorithms*. "Every array gets the same level at its ports. That is the fair test for an algorithm. But look
   at the note: to give both 12 dB at the port, the second array needs 7 dB more signal in the air."
2. **Sweep, Preview** (30 s), metric **rate**, the cell SNR 12, JNR 30, gap MVDR; switch **array**:
   **36 against 32 Mb/s**. "Per port, the two arrays look nearly the same."
3. **Setup > Power: isotropic** (or the same list on the Jammer map tab). The labels change, and the Sweep tab
   says its result is outdated. **Preview** again, the same cell: **54 against 24 Mb/s**. "The same signal in
   the air for both. Now the element gain counts: 15.9 against 7.5 dBi of array gain."
4. **Jammer map, Map (preview)** (30 to 60 s on the laptop; talk over it). Read the small table first: the gains, and the MER with
   no jammer, **28.8 against 20.4 dB**. Then metric **rate**: the first array holds 54 Mb/s over **98 % of the
   sky**, the second over none of it (32 Mb/s on average).
5. **Show: loss to no jammer** (20 s): median **0.37 against 0.44 dB**, exactly as per port. "Each array against
   itself. This tells you how well it rejects the jammer; it hides the gain. For choosing an array, use the
   level or the rate."

The numbers (gap MVDR; a single run of the packets at SNR 12, JNR 30 gives the same rates as the preview):

| SNR 12, JNR 30 dB | irregular_array_4 | patchs_with_monopoles |
|---|---|---|
| per port: rate, MER | 36 Mb/s, 21.4 dB | 32 Mb/s, 19.1 dB |
| isotropic: rate, MER | **54 Mb/s, 28.3 dB** | **24 Mb/s, 18.8 dB** |
| isotropic: MER with no jammer | 28.8 dB | 20.4 dB |
| isotropic, map: sky at 54 Mb/s; mean rate | 98 %; 53.8 Mb/s | 0 %; 32.1 Mb/s |
| map, loss to no jammer, either way: within 1 dB; median | 80 %; 0.37 dB | 71 %; 0.44 dB |

**Do not press *Use this L* before switching to isotropic.** It stores a value that fits per-port levels; isotropic,
that value is too light for the first array, and even gap MVDR can lose 12 dB at SNR 20 (its check is misled by max
SINR cancelling the signal). With the loading from the *rule*, as in the demo file, this does not happen. If it
does: Setup > Methods, *loading from* → rule.
**Say before they ask:** the second array is a V/m export, so its gain assumes CST's 0.5 W input; the app warns.
**If they look at max SINR:** isotropic, on the first array it drops to 32 Mb/s (19.5 dB). Its signal is 7 dB
stronger at the ports, the rule raises the loading to L = 250 for it, and this jammer, only 20 dB at the ports, is
nulled less. Gap MVDR has no such trade. (Q&A, "max SINR got worse".)

**If something goes wrong**

- A run refused with an error: the status bar says which field; the section opens with the field
  marked. Read it out; it is the feature working.
- The app is slow: switch to the Preview and the saved sweep. Say the run time scales with seeds
  × packets, and that the pool is used when there is one.
- A question you cannot answer: "the bench can tell us; let's preview it." Most what-ifs (another
  SNR, JNR, direction, array) are one preview away.

---

## 4. Questions and answers

### 4.1 The problem and the scope

**What exactly does the package do?**
Two adaptive beamforming methods for one jammer, their description, and a bench that runs them
on your CST exports through a simulated OFDM link and scores them in MER, output SINR and Mb/s
against the best possible weights. (Overview page.)

**Is this a product we can put on our radio?**
No. It is the algorithms and a validated simulation bench. A real-time or hardware
implementation is out of scope. The methods are small (below), so porting them is not the hard
part; the receiver integration (timing, sample access per element) is.

**What is in scope, and what is not?**
In: one jammer at a time, any direction outside the main beam, any spectrum inside the channel,
any pulse period, duty and phase, a jammer switching on or off, calibration errors, real CST
patterns with their frequency dependence. Out: several simultaneous jammers, frequency hopping,
jammers outside the link's channel, packet timing and frequency synchronisation (assumed perfect),
multipath, a real-time implementation. (Overview, "Limits".)

**Why only one jammer?**
It was the agreed scope. In principle an N-element array can null up to N − 1 narrowband jammers,
and gap MVDR would learn every jammer present in the gaps. **Not tested.** A wideband jammer uses
more than one degree of freedom, so the real number is lower.

**Why do the methods need the signal's direction but not the jammer's?**
The weights are constrained to pass the signal's direction undistorted; everything else is
minimised. The jammer's direction, power and spectrum are never needed: the covariance carries
them. This is also why there is no direction finding in the package.

### 4.2 The methods

**Why MVDR at all?**
It is the textbook optimum: the smallest output power that keeps the look direction at unit gain.
With the right covariance it is the best single weight vector. Everything in the package is
about *which samples* go into that covariance and how much loading it gets.

**Why learn in the gap? (gap MVDR)**
If the covariance holds the signal (max SINR), any calibration error makes part of the signal look
like interference beside the look direction, and the solver cancels it (signal cancellation,
also called self-nulling; Cox).
The gap holds jammer and noise only, so a model error costs a little beam gain and never a
cancellation. It needs only a light loading (1 noise floor) for the estimate's own noise.

**How does gap MVDR find the gap without being told where it is?**
It is told only the link's guaranteed minimum idle time (16 µs). Each buffer runs from the end of
the previous packet to the end of this one. The first 16 µs (the head) always go in. The rest is
cut into 4 µs blocks, measured at the previous weights' output; blocks within 3 dB of the quietest
are quiet. Once the jammer is nulled, the packet stands out by the output SNR. (Gap MVDR, "The
five steps".)

**What happens when the jammer first switches on?**
The first jammed buffer looks equally loud everywhere, so it is flagged suspicious and only its
head is learned. One update at weight 0.1 is enough for a strong jammer: the first jammed packet
is already nulled. Measured: 0.02 dB over the jammed packets at JNR 30–50.

**What is the per-packet check?**
Max SINR runs alongside. Both weight vectors pass the signal equally, so in any block they differ
only by the jammer they leave. If the gap weights leave more than 2 dB more power in some 4 µs
block of the packet, that packet gets max SINR's weights. It catches a jammer that never visits
the gap, but only when it is strong enough to show (from JNR 40 at SNR 20). The check never changes
what gap MVDR learns.

**Why 2 dB?**
Measured: the largest value among 322,272 packets that must not switch is 1.26 dB (SNR 0–20), and
1.26 / 1.24 dB at SNR 25 / 30. 2 dB is the smallest round threshold with a margin.

**Why λ = 0.9? Why these block and threshold values?**
λ = 0.9 is the memory the earlier campaigns settled on: about 10 packets. A 4 µs block is one OFDM
symbol at 20 MS/s. The 3 dB quiet threshold and the gap loading of 1 come from the pilot and were
validated on the grids. They are the "validated settings": the app accepts other values and marks
every result made with them.

**Why does the null stay after the jammer stops (held null)?**
The jammer fades from memory at 0.46 dB per packet. That is deliberate. We built and measured a
fix that dropped the null as soon as the gap came back clean; intermittent jammers then returned
into an unprotected beam, losing up to 19.8 dB. The cost of keeping it is small: 1.6 dB at worst,
the rate within 2 %.

**The approved flow chart had an automatic fallback to max SINR. Where is it?**
We built it and it failed in testing: a jammer present in some gaps and absent from others locked
it into a cycle that never nulled the jammer, losing up to 42 dB. So the link's minimum idle time
is now a setting (0 = continuous link = max SINR), and the per-packet check covers the jammer that
avoids the gaps. This was disclosed on the revised plan page ("What changed since you approved
this page").

**Why max SINR at all, if gap MVDR is better?**
For links without idle time: there gap MVDR learns the signal and loses 18–28 dB. Max SINR also
runs inside gap MVDR's check.

**Why does max SINR lose 2–6 dB?**
Signal cancellation under calibration error. The loss grows with SNR (the stronger the signal, the
more there is to cancel). The loading limits it, but the loading must sit in a window: above the
signal cancellation level (ε·N·SNR) and below the jammer (N·JNR). At SNR 20 with JNR 5–10 the window closes,
and every loading loses 5–7 dB. On perfect hardware max SINR is within 0.5 dB.

**Why the rule L = ε·N·SNR_top, and why the lower edge of the window?**
The best loading rises with the JNR, which nobody knows in advance. The window's lower edge keeps
the deepest null for the weakest jammer worth nulling, at a small one-sided cost: the rule's
median cell was within 1.6 dB of the best loading, its worst within 4.2 dB; a fixed constant lost
up to 7.8 dB. ε comes from the calibration figures by a formula with no fitted constant.

**What if the user sets the SNR wrong?**
Too low is the expensive mistake (median 8–15 dB lost at 10 dB too low); too high costs 0.1–1.1 dB
in the median. Hence "configure the top of the expected SNR range".

**Why not a preamble-trained beamformer?**
We built one (training on the Wi-Fi L-LTF). It performs on a par with gap MVDR, but it ties the
method to one protocol's preamble. The requirement is protocol-agnostic, so it stays an optional
plug-in idea.

**Why not find the jammer's direction and steer a null at it?**
We did that first. On a 20 MHz band a null placed at one frequency fills in across the band
(beam squint): on an 11-element array the MER was 24 / 4 dB at jammer-to-signal +20 / +40 dB
against 38 dB for the oracle, while max SINR stayed within 0.5 dB. Learning the covariance
captures the whole band. Direction finding (MUSIC) also cost 42–126× the rest.

**How much computation per packet?**
One N × N covariance update and one N × N solve for gap MVDR, and the same again for the check
(max SINR). For N = 8 that is tiny. **We have not measured a real-time budget**; that is out of
scope.

### 4.3 For the antenna engineers

**What do I need to give the bench?**
One folder per array holding every element's CST far-field export at every frequency: the
carrier plus a sweep over the carrier ± 10 MHz, at least 3 frequencies (5 MHz steps are fine).
`.ffs` is recommended; `.txt` in V/m or realized gain (linear) also works. CST's own file names
carry the frequency `(f=2400)` and the port `[3]`; keep them. One angle grid (1°), one far-field
origin for every port and frequency, the whole array simulated with each port excited in turn.
Nothing else: no positions, no S-parameters. (Docs: "Preparing your arrays", `inputs.html`,
with a checklist and every error the loader can give.) The older two-folder layout (carrier
files, and the sweep in its own folder) still works.

**What is the difference between "folder" and "sweep folder"? What if they don't match?**
Same kind of files from the same simulation: the folder holds the carrier, the sweep folder every
frequency (carrier included). Leave the sweep folder empty if everything is in one folder. Setup
checks them from the file names at once and shows a mismatch in red; **Check files** also compares
the patterns at the carrier. (User guide, "Folder and sweep folder".)

**What happens with two arrays loaded?**
Each is run separately, never combined. The sweep and the jammer map run all of them; the single
run and the calculator use the one chosen in their array list.

**Do we need S-parameters (`.snp`)? The Milestone 7 tuner used them for scan efficiency.**
No, and adding one changes nothing. Scan (active) impedance matters when ports are driven
together, in transmit or with analog weights: the tuner's case. Here the array receives and the
weights are applied digitally after each element's own receiver, so every port stays terminated
whatever the weights, which is exactly how CST computes each embedded pattern. Read as realized
gain, those patterns already hold each port's mismatch and the power lost into its neighbours'
loads. What S-parameters would add is receive-side: receivers whose impedance differs from CST's
port impedance, and noise coupled between elements. Both also need the receivers' noise and
impedance data; ask if they have it.

**Which component?**
You choose it explicitly: Copol or Cross for patch-like arrays, Theta or Phi for dipoles. `.ffs`
Copol/Cross are Ludwig-3 referenced to x. In our two examples the main polarisation is in the
Cross column for patchs_with_monopoles; irregular_array_4 uses Copol. Use the component your
receiver chain combines.

**Does it account for mutual coupling?**
If the exports come from the full array model (each port excited, the others terminated), they are
embedded element patterns and the coupling CST computes is in them. We apply no extra correction.

**Why a frequency sweep? What if I don't have one?**
Over 20 MHz the elements' responses change with frequency; the sweep captures match, pattern drift
and coupling, interpolated to −79 dB of CST. Without a sweep the bench uses a linear-phase model
from fitted phase centres, which limits a null to about −33 dB at the channel edge. A jammer
outside the swept band is an error: the model never extrapolates.

**What are the calibration errors, and where do 1°, 0.5 dB, −30 dB come from?**
Per-element phase and gain errors plus a smooth random ripple over the sphere (pattern noise, with
a correlation length). Each run draws one "hardware build". The numbers are our working
assumption, not a measurement of your units. **Ask them for their real figures**: they set the
loading, and twice the assumed error costs max SINR about 4 dB.

**What is the "element spread" in the calculator?**
How unequally the elements receive the signal direction: 1 when all receive it equally, up to N
when one element does all the receiving. An error common to all elements is no mismatch, so a
high spread lowers ε. patchs_with_monopoles has 4.9 (one or two elements dominate).

**What is the guard sector?**
Half the wider 3 dB beamwidth around the signal. A jammer inside it cannot be nulled without
nulling the signal. The bench warns and runs, and marks the result.

**Why is θ limited to 0–180° on the map, and what is the θ mirror?**
That is the CST grid (θ from the z axis, φ from the x axis). A planar array cannot tell θ from
180° − θ: the steering vectors are identical. Harmless for nulling (a null at the mirror is the
same null), which is why our methods are unaffected; it matters only for direction finding.

**How deep is the null?**
Set by the loading and the jammer: null depth ≈ −20·log10(1 + N·JNR/(1+L)). Gap MVDR held a
40 dB CW jammer at −32.6 dB residual in the worst packet (test P3). On the linear-phase band the
edge limit is about −33 dB.

**Does array size matter?**
More elements give more gain and a narrower beam (so a smaller guard sector), and raise the
signal cancellation level ε·N·SNR that max SINR's loading must cover. Gap MVDR does not depend on
that level.
The studies used 7 arrays; the package ships two.

**Can I compare my arrays?**
Yes. Add them in Setup and choose **isotropic** in Setup > Power: every array then stands in the same
incoming signal and jammer and adds its own element gain. A sweep compares them at one jammer direction,
a jammer map over the whole sky. Compare the **rate** and the **MER with no jammer**, beside the arrays'
gains (the map tab's small table). Do not compare arrays by a loss: see the next answers.

**What does "per port" mean, and why is it the shipped choice?**
The SNR at one element's port, averaged over the elements: what a spectrum analyser on a port reads. It
puts the methods under the same conditions on any array, which is what an algorithm comparison needs, and
every number we have quoted since the studies is per port. Its price: an array with weak elements is given
a stronger signal, so it says nothing about which array is better.

**So your earlier comparison of the two arrays was unfair?**
It answered another question: how well each array *rejects the jammer*. For that, the numbers stand. For
"which array gives the better link" they do not count gain, and the isotropic setting now does. The deck's
jammer-map slide (80 % / 70 % within 1 dB) is a loss to no jammer: say "how evenly each array protects its
own link", not "which array is better".

**Why does the loss to no jammer hide gain?**
It is measured from each array's own level without a jammer. An array 8 dB weaker starts 8 dB lower and
can still lose only 0.4 dB to the jammer. Both losses are honest; neither is the link.

**What does isotropic assume about noise?**
The same receiver noise at every port, stronger than the noise the antenna picks up from outside. If
outside noise dominates, element gain raises both and the advantage shrinks. We do not model that.

**Is patchs_with_monopoles really 7 dB weaker per element?**
Only if its CST run fed 0.5 W per port. It is a V/m export, which does not record the power, so we assume
CST's default and warn. Per port this cancels; isotropic it moves that array dB for dB. An `.ffs`
export settles it. Say this before they find it.

**With isotropic, max SINR got worse on the array with more gain. Why?**
Because its signal is stronger at the ports. Max SINR loses more on a strong signal (signal
cancellation), and the rule raises its loading for it, which nulls a medium jammer less. The same
happens per port at a higher SNR. Gap MVDR learns no signal and keeps the gain.

**Gap MVDR "has nothing to tune", yet a wrong loading value hurt it?**
Its estimate has nothing to tune. Its per-packet check compares it with max SINR, and needs max SINR's
loading to be right for the top of the SNR range. Far too light a loading makes max SINR cancel the signal;
its output drops, the check reads that as less jammer, and switches. Set the SNR top honestly, or use the
rule. The same happens in every version so far (checked against the 25 December build).

**Rule or value for the loading? Fixed or per cell in a sweep? Guard sector in or out?**
Rule: each array gets its own loading, as you would build it. Value: to repeat a test. Sweep *as in
Setup*: what a receiver does; *rule at each SNR*: what max SINR could do knowing the SNR. Guard sector:
counted to compare arrays (a wide beam is the array's cost), left out to compare algorithms. (User guide,
"Which choice answers which question".)

**Where should I not let a jammer come from? (or: which directions are bad for my array?)**
The jammer map: the oracle's map with the loss to no jammer is the array's own limit, whatever
the algorithm. Its dark patches are the guard sector around the signal (main beam) and the
directions whose response looks too much like the signal's (grating-lobe-like ambiguities). A
larger aperture narrows the first; a less regular layout, or elements that differ from each other,
weakens the second. A front-to-back ratio all the elements share does not separate the two, but it
makes a jammer behind weaker, which the isotropic map shows.

**Why weight by solid angle?**
On a θ-φ grid the rows near the poles hold as many points as the equator but cover almost no
sky: the whole θ = 0 row is one direction. Each direction counts by its patch of sky,
(cos(θ − h) − cos(θ + h))·Δφ; the weights sum to 4π. Unweighted, the poles would dominate.

**Is the map simulated?**
No: each direction is a preview (the steady state of a continuous jammer), as the sweep's
Preview. A simulated 5° map would take hours. Click any direction to simulate it as a single
run. The preview's accuracy against the simulation is on the Validation page.

**The "1 dB CST vs MATLAB" question (from the November meeting).**
Without CST we checked everything CST writes into its exports: `.ffs` power matches the header to
0.05 dB; for V/m `.txt`, CST's Abs(E) is the polarisation ellipse's major axis, not the RMS total,
which differs by 0–3 dB with axial ratio (a likely cause if they compared to CST's E-field plot).
We also found and fixed a defect that read gain-unit `.txt` exports squared (12 December). None
of the headline numbers used gain-unit exports. Their reproduction case never arrived; ask for it.

### 4.4 For the protocol and channel engineers

**Why MER and not BER?**
It is your metric, read from the constellation, and it needs no channel coding. The bench's MER is
analytic (from the weights and the truth). A test that demodulates the simulated packets agrees to
0.02 dB on irregular_array_4; on patchs_with_monopoles the analytic MER is 0.13–0.18 dB better
(cause not traced; the losses to the oracle are little affected). It is the ideal-channel MER: the receiver's own channel-estimation error is not in it.

**What is "output SINR"?**
The flat SINR with the same Shannon capacity as the subcarriers. A CW tone that ruins a few
subcarriers lowers the MER much more than the output SINR. The app toggles between them.

**Where does the rate table come from?**
802.11a/g transmit EVM limits per modulation and code rate: MER ≥ 5 dB gives 6 Mb/s ... ≥ 25 dB
gives 54 Mb/s. A packet below 5 dB is lost. The table is editable per link.

**Why 16 µs of idle time? Wi-Fi at 2.4 GHz has a 10 µs SIFS.**
In 802.11g (ERP-OFDM) every OFDM frame is followed by a 6 µs signal extension in which nothing is
sent, so the gap between OFDM transmissions is at least 10 + 6 = 16 µs, as in 802.11a. **Check this
against the standard before quoting it.** The rule for any link: set `min_idle_us` to what the link
**guarantees**, not to what it usually leaves; a value that is too long lets signal into the
estimate, and the configuration warns.

**Does the jammer have to be on during the gap?**
Yes, at least sometimes: a jammer that never transmits in the gaps is never learned. That is the
reactive or frame-locked jammer, the main limit (section 2). The check catches it when it is
strong.

**Other protocols? LTE, a military data link?**
The link is configured as numbers: sample rate, FFT, prefix, used subcarriers, pilots, QAM order,
packet length, gaps and a rate table. Presets for 802.11n 40 MHz and 802.11ac 80 MHz exist. Only
Wi-Fi 20 MHz is validated; the others run the same methods and every result says "not
validated". Two quick checks on the wide presets stayed within 0.01 dB of the oracle (test P6).
For gap MVDR the protocol only has to leave guaranteed idle time, and the jammer must be in it.

**What about a continuous link (no idle time), e.g. a broadcast or full-duplex link?**
Set `min_idle_us: 0`: only max SINR runs, with the loading rule.

**How does the receiver know where the packet is, before the jammer is nulled?**
The package does not find it: gap MVDR needs the receiver to say when each packet ended, and the
bench supplies that exactly (agreed scope). As shipped it must be right within ±0.1 µs; with
`min_idle_us: 8` on a 16 µs gap, a buffer may start up to 8 µs late, never early. Max SINR needs no
timing. **Studied, not delivered:** start with max SINR, find the packet ends in its output, then
switch to gap MVDR. From a first start all 432 runs got in step with the packets (median 2, worst
13.4). After the timing was lost and found again it **failed** the 0.5 dB mark in 12.5 % of runs, all
with pulsed jammers (worst 14.6 dB). The simulator's sharp packet edges make this a best case. See
"Packet timing" and "Starting without packet timing" on the gap MVDR page. Frequency
synchronisation is assumed perfect and was not studied.

**Multipath? Fading? Doppler?**
Not modelled. Each source arrives from one direction through the array's patterns. The weights are
one vector per packet across the band. A frequency-selective channel would add spread in the
signal's arrival; untested.

**Other stations transmitting in the gaps?**
Not modelled. Gap MVDR would learn them as interference: from another direction they are nulled
like a jammer and use a degree of freedom. Untested.

**A moving jammer?**
The bench holds the directions fixed per run. By construction the covariance memory (about 10
packets, ≈ 1 ms) follows a jammer moving slower than that. Not tested in this package. (The
re-scan scheduler from the November meeting served direction-finding methods; these methods need
no direction.)

**Frequency hopping?**
Out of scope. Each hop inside the channel is a new spectrum; gap MVDR learns whatever is in the
gaps, but with a 10-packet memory the result depends on the hop rate. Not tested.

**How fast does it react, in time?**
The "time to null" is in the summary table: from switch-on to the first packet after which the
loss stays ≤ 1 dB for 5 packets. With gap MVDR the first jammed packet is already nulled when the
jammer is in its head.

### 4.5 Validation and trust

**How do we know the numbers are right?**
Three layers: (1) physics tests (the oracle bounds every method; no jammer means the plain beam is
optimal; gap MVDR learns no signal: the same loss at SNR 5 and 20; the analytic MER is within 0.25 dB
of an ideal receiver's on both arrays); (2) the bench reproduces the research studies' 1728 runs to 2·10⁻⁷ dB,
and eight new-jammer cells packet by packet to 10⁻⁶ dB; (3) the same numbers on R2020a without a
pool and on R2026a with 4 workers, to 2·10⁻¹² dB. (Validation.)

**Is the oracle achievable?**
No. It is computed from the truth (jammer direction, spectrum, power, the hardware's errors). It
is the bound: no single weight vector over the band can beat it.

**Has any of this been measured on hardware or over the air?**
No. Everything is simulation on CST patterns with modelled calibration errors. Say so plainly.

**Why these two arrays?**
They are the two with CST frequency sweeps: irregular_array_4 (8 elements, `.ffs`) and
patchs_with_monopoles (6 elements, V/m `.txt`), one of each export format.

**How sensitive is it to the seed?**
Each validation cell is a median over 36 runs (12 direction pairs × 3 seeds or builds), so one
unlucky draw does not set it; the 90th percentile is in the app's summary table. Results are
reproducible: the same seeds give the same numbers with or without a pool. Pulsed jammers with a
random phase vary most between runs (the packet-locked example in the demo: 0.02 dB in one run,
1.26–2.76 dB in the others).

**How accurate is the sweep preview?**
Median 0.00 dB (gap MVDR) and 0.01 dB (max SINR) from the simulation, worst 0.22 dB, for a
continuous jammer at steady state. It ignores pulses and onset. Use it to choose cells; quote
**Simulate**.

### 4.6 The tool

**What do we need to install?**
The free MATLAB Runtime R2026a with its Parallel Computing Toolbox add-on, for the exe. Or MATLAB
R2020a or newer for the source, with no toolbox (with the Parallel Computing Toolbox, a pool is
used).

**How long does a run take?**
A single run of 3 seeds × 90 packets is about 20 s on one core. A simulated sweep costs that per
cell × pair × seed × array; the tab estimates it from your last single run. The preview takes
seconds. A 5° jammer map of the whole sphere takes about a minute per array (10°: about 20 s).

**Can we script it, or call the methods from our code?**
Yes: `run_bench(config, 'single' | 'preview' | 'simulate', folder)`, and
`gap_mvdr_init` / `gap_mvdr_step` once per packet with an N × n buffer. Every parameter is
required; none has a default. (User guide, "From a script".)

**Why must every key be set? Why no defaults?**
A hidden default gives a plausible wrong answer. Every missing or unknown key is an error that
names the key.

**What does "outside the validated settings" mean?**
An `advanced` value (λ, block, threshold, loading, T1) other than the shipped one. Accepted, but
every result says so.

**Does it run on Linux or a Mac?**
The source is plain MATLAB and should; **only Windows was tested**, and the exe is Windows-only.

### 4.7 Hard questions

**"Your plan page showed different max SINR numbers."**
Yes, by 0.4–1.8 dB, in max SINR's favour. The first page used the packet-only covariance with
values interpolated between tested loadings; the delivered method learns from the whole buffer at
the rule's exact loading. The revised page says so. Gap MVDR's bars moved by ≤ 0.01 dB, except its two
outliers against a 40 dB jammer, which improved (0.76 and 0.11 → 0.02 and 0.01 dB).

**"So if gap MVDR loses 16 dB to a frame-locked jammer, isn't that a hole?"**
It is the stated limit: a jammer that never transmits in the idle time, on a strong link, at
moderate power. Max SINR loses 2–6 dB there. A smart jammer that follows the packets needs to
detect them first; and from JNR 40, or at SNR 5 from JNR 20, the check catches it. If that threat
matters to them, it is the first thing to work on next.

**"Why should we trust a simulator you wrote?"**
Because the bench is a clean rewrite that reproduces independent research code to 10⁻⁷ dB, the
analytic MER matches a demodulating receiver, and the physics tests encode things that must be
true whatever the implementation. But it is a simulator: the hardware test is theirs to plan.

**"What did you try that didn't work?"**
Direction finding plus steered nulls (fills in across the band), an automatic fallback (locked
into a cycle), dropping the null early (unprotected returns), and in the earlier campaigns more
elaborate release and adaptive-loading policies whose best possible gain was under 1 dB. We kept
the simple methods we could explain.

**"Is the loading rule just a fit to your two arrays?"**
No fitted constant: ε comes from the calibration figures and the element spread; it was checked on
7 arrays (within 0.13–0.51 dB of Monte Carlo). The calculator runs that check on their array.

**"What is left to do?"**
Section 6 (the next steps), and their data: their arrays, link and calibration figures.

---

## 5. What not to claim

- Not "real-time", not "tested on hardware", not "tested on multipath".
- Not "works for any protocol": say "uses no protocol structure; needs guaranteed idle time;
  validated on Wi-Fi 20 MHz".
- Not "within 0.3 dB everywhere": within 0.3 dB for **continuous** jammers; the limits table holds
  the rest.
- Not that the calibration figures (1°, 0.5 dB, −30 dB) describe their hardware.
- Not a number from the preview as a result; quote the simulation.
- Not "array A is better than array B" from a per-port result or from a loss: use *isotropic* and the rate.
- Do not describe `irregular_4_on_beast` or `WiFi_array_2_on_beast` as their arrays (they are our
  own test data and are not in the package).

---

## 6. The decisions and why (the backbone of "why did you...?")

| Decision | Why | Evidence |
|---|---|---|
| Rewrite the September stack for explainability | "A simpler algorithm that is fully understood beats a better one that is not"; the work had to be explained, not just handed over | rewrite brief |
| Score by MER/EVM on a Wi-Fi link | the customer's metric since October; no coding needed | customer request |
| Learn the covariance, don't find directions | a single-frequency null fills in across 20 MHz; DoA cost 42–126× | Oct study, Sept campaigns |
| Protocol-agnostic methods only | the objective is general links; Wi-Fi is the yardstick | Dec 9 decision |
| Gap MVDR as the main method | no signal in its estimate: nothing to tune, no cancellation | pilot, 47→48 of 48 cells |
| Max SINR for links without idle time | gap MVDR loses 18–28 dB with no gap | pre-work W2 |
| Loading rule L = ε·N·SNR_top | best loading moves with JNR; lower edge has small one-sided regret; ε from calibration, no fit | Nov loading study (7 arrays) |
| `gap_guard` detector (head only on a suspicious packet) | the pilot's detector learned the signal at onset (0.76 dB) | pre-work W1: 0.02 dB |
| No automatic fallback; idle time is a setting | the fallback locked into a cycle (37–42 dB) | pre-work W2 |
| Per-packet check (F1), head always learned (F3) | catches jammers that avoid the gap; learns pulses at the gap's end | W5 failing cells 80 → 45 of 504 |
| Keep the held null (drop F2) | dropping it early cost up to 19.8 dB on intermittent jammers | pre-work F2 |
| Oracle as the yardstick, with no-jammer and plain-beam references | scores each array against its own potential; shows what the jammer still costs and what it costs unmitigated | plan decisions 7–8 |
| Base MATLAB R2020a source; exe on Runtime R2026a | the customer's constraint (no toolboxes); the exe for users without MATLAB | customer request |
| Every key required, validated settings flagged | no silent defaults: a wrong default looks like a result | project rule |
| A jammer map over the sphere, by preview | the jammer's direction is unknown, so a design is judged over all of them; a preview is milliseconds a direction, a simulation would take hours | added 2026-12-19 |
| What SNR and JNR refer to is one setting for every run, shipped per port | per port compares algorithms and keeps every number quoted so far; isotropic compares arrays; one setting cannot disagree with itself between tabs | added 2026-12-26 |
| The map's default measure per port: loss to no jammer (isotropic: the level) | the oracle's map is then the array's own limit, which the antenna engineer can change | added 2026-12-19 |
| Summaries weighted by solid angle | a θ-φ grid over-counts the poles | added 2026-12-19 |
| No S-parameters | receive DBF: ports stay terminated whatever the weights; realized-gain embedded patterns already hold mismatch and coupling | added 2026-12-19 |
| One folder per array, every frequency in it | how CST exports by default; the two-folder layout still works | added 2026-12-19 |

---

## 7. What to ask them

- **Their arrays:** CST exports per element, with a sweep over the carrier ± 10 MHz, and which
  component their receiver combines.
- **Their units' calibration:** phase and gain spread per element, pattern error. This sets max
  SINR's loading.
- **Their link:** the guaranteed minimum idle time, the SNR range (its top), the channel width, and
  whether some links never go quiet.
- **Their threat:** jammer types they care about (continuous, pulsed, reactive), power range,
  several jammers or one.
- **Hardware:** how they plan to test (an array with per-element sampling?), and their real-time
  budget.
- **The 1 dB reproduction case** from November.

---

## 8. Where the answers are

| Topic | Page (in `Milestone 8/docs/`) |
|---|---|
| What the package is, measured results, limits | `index.html` |
| Gap MVDR: steps, check, onset, held null, limits | `gap_mvdr.html` |
| Max SINR: signal cancellation, window, rule, wrong settings | `max_sinr.html` |
| The link, the jammer, the hardware model, MER and rate, the preview | `simulator.html` |
| The app, the configuration, own exports, scripts | `user_guide.html` |
| What to export from CST, file names, folders, the loader's checks, why no S-parameters | `inputs.html` |
| Which setting answers which question (per port or isotropic, the losses, the loading) | `user_guide.html#which-choice-answers-which-question` |
| The jammer map: reading it, the summary, the two examples compared | `figure_jammer_map.html` |
| The tests and the reproduction | `validation.html` |
| Every term | `glossary.html` |
| Every plot | `figures.html` and `figure_*.html` |
| The research behind the numbers (internal) | `docs/milestone8/plan.md` §1 and §8, `MATLAB/anti-jammer-OFDM/m8_prework/README.md`, `docs/antijam_rewrite_brief.md` |
