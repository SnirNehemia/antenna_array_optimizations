# User guide

How to start the bench, what each tab does, how to put your own CST exports through it, and how
to run it from a script. The methods and the simulator are explained on their own pages; the
[Glossary](glossary.html) defines every term.

---

## Starting

**The app (no MATLAB needed).** Install the free MATLAB Runtime R2026a with its Parallel
Computing Toolbox add-on (`app/RUNTIME.md` says where), then run `app\Run_not_my_jam.bat`. It
opens the shipped configuration, `source/bench_config.yaml`. To check an installation, the exe
has a self-check that drives its own window and writes a log (`app/RUNTIME.md`).

**From MATLAB R2020a or newer.** In MATLAB, change to `source/` and run

```
not_my_jam                         % the shipped configuration
not_my_jam('../examples/patchs_with_monopoles.yaml')
```

No toolbox is needed. With the Parallel Computing Toolbox, runs use a pool of workers.

Nothing is loaded at start: an array is read the first time something needs it (the geometry
check, the calculator, a run), and kept for the session.

---

## The window

One configuration sits behind five tabs. **Load config**, **Save** and **Save as** at the top
read and write it; a `*` after its name means unsaved changes. Every change is checked at once.
An error appears in red in the status bar at the bottom, with where to fix it
(*Setup > Jammer > duty*); its section opens, its field turns red, and the run buttons stay off
until it is fixed (their tooltip says why). Warnings appear in amber, and every result keeps them.

Every field has a tooltip: what it is, its unit, and the validated value where there is one.
Every plot has a **?** at its top-left corner (the tiles have one, at the last tile's top right)
that opens its own page: what the plot is for, its controls, how to read it, and the definitions
behind it ([Reading the figures](figures.html)).

**Search.** Every page of this documentation has a search box at the top right; in the app,
**Help > Search the documentation** (Ctrl+F) searches the same pages and opens the browser at the
section chosen. A section is found when it holds every word typed (filler words such as "the"
or "what" are skipped); a word in its heading ranks it higher.

**Menus.**

- **File:** open a configuration, one of the examples, or a recent one; save; save as.
- **View:** the dark theme (on by default; MATLAB R2025a or newer, which the app is); open or
  close every section.
- **Run** (see [The Run menu](#the-run-menu) below): this tab's action, or any run from any tab.
- **Help:** this tab's help, the search, every page of this documentation, the keyboard
  shortcuts.

**Keyboard:**

| Key | Action |
|---|---|
| Ctrl+O | open a configuration |
| Ctrl+S | save it |
| Ctrl+R | run this tab: the single run on Setup and Single run; compute on Loading calculator; the preview on Sweep; the map on Jammer map |
| Ctrl+F | search the documentation |
| F1 | this tab's help |

A field's new value counts once you press Enter or leave the field.

The window opens maximized (the title bar and the taskbar stay); its restore button gives a
normal window that fits the screen. It remembers its theme, maximized or normal (with the normal
size and place), the tab and the open sections, and the recent configurations, between sessions
(MATLAB preferences, group `not_my_jam`).

### The Run menu

| Item | What it does |
|---|---|
| Run this tab (Ctrl+R) | the action of the tab in front: the single run on Setup and Single run, Compute on the Loading calculator, the preview on Sweep, the map on Jammer map |
| Single run | runs the single run and shows the Single run tab |
| Sweep: preview | runs the sweep's preview and shows the Sweep tab |
| Sweep: simulate | simulates the sweep and shows the Sweep tab |
| Jammer map | makes the jammer map and shows the Jammer map tab |
| Loading calculator: compute | computes the loading and shows the Loading calculator tab |
| Check the geometry | the Directions section's **Check**: loads the array and checks the signal and jammer directions against it, then opens Setup > Directions on the result |

The items are off while the configuration has an error.

### Setup

![The Setup tab.](figures/gui_setup.png)

The settings are in sections. Click a section's title to open or close it; a closed section
shows its settings on its title line, so the whole setup reads at a glance. **Arrays** and
**Directions** are open at the first start; after that the window remembers. Each section's
**?** opens its part of this documentation.

The titles are coloured by what they set, with the key above the sections:

| Colour | Group | Sections |
|---|---|---|
| teal | the array | Arrays, Simulated hardware |
| violet | the scene | Directions, Power, Jammer, Link |
| pink | the methods | Methods, Advanced settings |
| grey | the run | Run length and seeds |

Red is kept for errors only: a field with an error, and the status bar's message.

- **Arrays.** One row per array: a name, its **folder**, its **sweep folder** (often empty) and
  the polarization component to read. **Add array** picks a folder; **Change folder** points the
  selected row at another (use it when a configuration's folder is not found); **Sweep folder**
  sets its sweep; **Check files** reads every array again and compares its two folders. See
  [Folder and sweep folder](#folder-and-sweep-folder) and [Several arrays](#several-arrays).
- **Directions.** The signal and the jammer as (θ, φ), CST convention. **Check** (the geometry
  check; also **Run > Check the geometry**) loads the array chosen on the Single run tab and
  reports, in the note under the directions, the
  [[angle between directions|angle between the directions]], the [[guard sector]], the
  beamwidths, how well the array sees the signal direction ([[illumination]]), and the
  [[element spread]]. A jammer inside the guard sector is a warning: the run goes on, marked
  "jammer inside the main beam". Once checked, the closed section's title says so ("checked:
  outside the main beam"). After the array is loaded, every change of direction is checked at
  once.
- **Link.** The protocol and its timing. **preset** fills the protocol's numbers for one of
  the [[link preset|presets]] (Wi-Fi 20, 40 or 80 MHz); any other OFDM protocol is entered as its
  own numbers: its name, the sample rate (the channel's width), the FFT size, the cyclic prefix,
  the used subcarriers `[first, last]` on each side of DC, the pilot subcarriers, the QAM order,
  the data symbols per packet, and the [[rate table]] (MER thresholds and their rates). The note
  under the fields shows what they give: the subcarrier spacing, the symbol and packet length,
  the data and pilot subcarriers, the rates, and whether this is the validated link (Wi-Fi
  20 MHz). Then the simulated idle time before each packet (`gap_us`) and the
  [[minimum idle time]] the receiver is told (`min_idle_us`). Set the second to what your link
  guarantees; 0 makes a continuous link, which runs max SINR only. The bench always gives gap MVDR
  the exact end of the previous packet; a real receiver has to find it (see
  [Packet timing](gap_mvdr.html#packet-timing)). A wider channel needs a CST
  sweep that covers it, or no sweep folder (see [The simulator](simulator.html#the-link-idle-gaps-and-packets-on-one-clock)).
- **Power.** The SNR and [[JNR]] of the single run, and **what SNR and JNR refer to** (the
  [[power reference]]): *per port*, to compare algorithms, or *isotropic*, the same incoming signal for
  every array, to compare arrays. That choice holds for every run: the single run, the sweep, the
  jammer map and max SINR's SNR top. The note under it gives, for each loaded array, its element gains
  and the levels both ways. [Which choice answers which question](#which-choice-answers-which-question)
  explains it.
- **Methods.** Which methods run, and where max SINR's loading comes from: the rule (from the
  Loading calculator's inputs) or a value.
- **Jammer.** Its [spectrum](simulator.html#the-jammer-spectrum-and-gate) (a tone, a band, the whole
  channel, or a [[chirp jammer|chirp]]) and its timing: continuous, or pulsed with a period, a duty and a
  first-pulse time (or `random`), switched on and off at given times. **Preset** fills the fields
  with one of the settings the studies measured: a continuous CW tone, partial band or barrage;
  the typical chirp (20 MHz in 9 µs);
  CW pulses every 8 µs (duty 0.5), every 104 µs locked to the packets (duty 0.5, a known limit of
  gap MVDR), or every 10 ms (duty 0.1), each with a random first pulse. The power stays as set.
  Under the fields, a [spectrogram](figure_spectrogram.html) shows the jammer you have set, before any
  run, from the packet it switches on in.
- **Simulated hardware.** The calibration errors of the hardware the simulator receives through,
  and one build seed per run seed: the build seeds draw each run's hardware errors, while the run
  seeds (Run length and seeds) draw its data, noise and jammer timing. Run k uses build k: in
  the examples, run seed 20260912 goes with build 20261104, 7 with 20261105 and 101 with
  20261106. The Single run tab names both.
- **Run length and seeds.** One run per seed. `settle_packets` are not scored; then at least
  `scored_packets_min` packets and at least `jammer_periods_min` pulse periods (or chirp sweeps) are scored. The
  line under it gives the run length this makes.
- **Advanced settings.** The [[validated settings]], each with its validated value beside it.
  Any other value is accepted and flags every result; the closed section's title then says
  which values changed.

#### Folder and sweep folder

Both hold the same kind of files, from the same CST simulation of the same array. They differ in
the frequencies:

| | Holds | Used for |
|---|---|---|
| **folder** | every element at the carrier | the array's pattern: steering, beams, the geometry check |
| **sweep folder** | every element at several frequencies, **the carrier included** | how each element changes across the channel, which limits how deep a null can be |

**When to set the sweep folder:** only when the sweep is in a folder of its own. If you exported
every frequency into one folder, choose it as the **folder** and leave the sweep folder empty: the
bench finds the frequencies in the file names. With one frequency and no sweep folder there is no
sweep, and the band is a [[linear-phase band]].

**How they must match.** The note under the table shows the result for every array, and a mismatch
is an error in red, there and in the status bar:

| Must match | Checked |
|---|---|
| the same elements (the numbers in `[ ]`) in the folder and at every sweep frequency | at once, from the file names |
| the carrier in the folder, and among the sweep's 3 or more frequencies | at once, from the file names |
| only one of the two holds a sweep | at once, from the file names |
| the sweep covers the whole channel (a warning; a run is then refused) | at once, from the file names |
| the same angle grid, and **the same patterns at the carrier** (to 1 part in a million) | by **Check files**, and by any run |

The last row catches two arrays with the same number of elements, or different export settings,
which the names cannot show. Until then the note says "patterns not compared yet"; afterwards,
"all matches". An array with an error cannot run; the others still can.

#### Several arrays

Each row of the table is an array of its own, with its own folder, sweep folder and component.
They are never combined: every array is run separately, on the same signal, jammer, link and
carrier.

| Tab | With two arrays or more |
|---|---|
| Single run, Loading calculator | the one chosen in the tab's **array** list |
| Setup > Directions, **Check** | the one chosen on the Single run tab |
| Sweep, Jammer map | **all of them**, so the time adds up; the **array** list then chooses whose maps to show, and the jammer map's table has a row for each |

The names must be different. The carrier is shared, so every array needs files at it.

### While a run is in progress

The run's name, a progress bar and **Cancel** appear at the top of the window, and the window stays
usable: switch tabs, hover over the last results, play the last single run, change what a plot shows,
edit Setup.

![A jammer map in progress, with the last single run open.](figures/gui_run.png)

- **The run keeps the settings it started with.** What you change in Setup meanwhile counts for the
  next run.
- **One run at a time.** The run buttons are off until it ends, and another configuration cannot be
  opened.
- **Cancel** stops it; a sweep or a map keeps what is finished. Closing the window stops it too.
- The packet player moves more slowly than usual meanwhile. If you started it during a run, it pauses
  when the run ends.
- Two steps hold the window for a while: reading an array's files (a few seconds, once per array),
  and starting the workers (up to a minute, at the first sweep or long run). A run without workers
  answers between seeds only, about a second each in a single run.

### Loading calculator

![The Loading calculator tab.](figures/gui_calc.png)

It computes max SINR's loading from the **assumed** calibration errors of your units (not the
simulated ones; **Copy from Setup** copies them) and the top of your SNR range, at the signal
direction of Setup: the [[steering mismatch]] $\varepsilon^2$, $\varepsilon$ and
$L = \varepsilon N\,\text{SNR}_{\text{top}}$. The SNRs you type are as Setup > Power refers them; with
*isotropic* the calculator adds the array's mean element gain toward the signal and says so, since the
rule needs the SNR at the port. The plots are per port: they show [the loading window](figure_window.html)
against the JNR and [the estimated loss](figure_loss.html) of both methods at an SNR you choose;
the loss is a schematic, not a prediction for your array. **Use this L** writes the loading into the configuration as a value,
to 4 significant figures. See [Max SINR](max_sinr.html) for what the numbers mean.

**Monte-Carlo check** compares the formula's $\varepsilon^2$ with its average over 20 simulated
builds of your array, with the assumed errors (about a minute). It shows:

- a verdict in colour: **Agrees** (green) when the formula and the average differ by 1 dB or
  less, **Close** (amber) up to 2 dB, **Disagrees** (red) above; above 1 dB it suggests setting
  the loading from the average;
- a table: the formula, the average of the builds with its own uncertainty (± one standard
  error: 20 builds do not pin the average down exactly), the difference, and the lowest and
  highest single build, each as $\varepsilon^2$ and as the loading L it gives;
- a plot: each build, the running average and the formula
  (see [The Monte-Carlo check](figure_monte_carlo.html)).

On the shipped configuration the formula is 0.35 dB above the average of the 20 builds, within
the average's own ±0.35 dB: they agree. From the average, L would be 4 % lower. The validation
found the formula within 0.13 to 0.51 dB of the average on 7 arrays (median over the
directions).

### Single run

![The Single run tab after a run with a pulsed jammer.](figures/gui_single.png)

**Run** simulates the configured pair once per seed (opening another configuration clears the
results shown). The tab then shows:

- **what it ran with**, in the line under **Run**: the jammer, the SNR and JNR, the directions and the
  array. A run takes Setup as it is when it starts. If you change Setup afterwards, the line says
  which section changed, until you run again or undo the change. The Sweep and Jammer map tabs have
  the same line for their jammer;
- one [tile](figure_tiles.html) per method at the top: its loss to the oracle in large (green
  under 1 dB, amber under 3, red above), and its MER or SINR, mean rate and loss to no jammer;
  the oracle's tile shows its own level;
- the [per-packet MER](figure_packets.html) or output SINR (toggle **show**) of each method, the
  oracle, the plain beam and the no-jammer level, for the run chosen by **seed** (it names the
  run's seed and its hardware build); the settle is
  shaded. Hover over it: the title gives every line's value at that packet. **plot** puts a
  [spectrogram](figure_spectrogram.html) in its place: the jammer alone, all that element 1
  receives, or the array's output after the method shown, over the packet shown or the whole run;
- under it, [the jammer's share](figure_jammer.html) of each packet and of its gap, and gap
  MVDR's decisions: the packets its [[per-packet check]] gave max SINR's weights, and its
  [[suspicious packet|suspicious packets]];
- on the right, [the player](#the-player) and the three views it moves:
  - **Beam pattern**: the [beam](figure_beam.html) of any method at any packet of the run chosen
    by **seed**, in dB from its maximum, with the signal (o) and the jammer (x). **view** chooses the 2D
    map over θ and φ, or one cut: at constant θ (φ from 0 to 360°) or at constant φ (θ from 0 to
    180°). **through** places the cut through the jammer (the default), through the signal, at
    the angle typed beside it, or through the point last clicked. Click the map to open the cut
    through that point; hover to read the level under the mouse;
  - **Weights**: [the amplitude and phase each element is set to](figure_weights.html): lines over
    the run, or the packet shown as dials or as tiles (**view**);
  - **Summary table**: [every figure of merit](figure_summary.html), the median over the runs:
    MER, output SINR, losses to the oracle (median and 90th percentile) and to no jammer, the
    mean per-packet rate, the rate at the median MER, and the [[time to null]].

**Export CSV** writes one row per packet, with the amplitude (dB) and phase (deg) of every element
for each method and the oracle; **Export HTML** writes a report with the summary, the warnings, the
configuration and the plots, in one file.

![A chirp jammer at packet 60: what element 1 receives, and gap MVDR's settings as dials.](figures/gui_single_dials.png)

#### The player

![The Weights view at the packet the jammer switches on in.](figures/gui_single_weights.png)

The bar above the views steps through the run packet by packet, like a video. From left to right:

- whose beam and weights to show: a method, the oracle or the plain beam;
- **<** and **>**: one packet back, one forward;
- **Play** and **Pause**: play from the packet shown to the last one; at the last packet, from the
  start;
- the slider and the packet number: go to any packet;
- the speed: slow, normal or fast (at most 3, 8 or 15 packets a second, fewer on a slower computer;
  a real packet takes 0.1 ms).

The open view follows, and so do the thin vertical line on the two plots at the left and a
spectrogram of the packet shown. After a
run the player stands at the packet in which the jammer switches on, or at the last packet when
the jammer is on from the start.

**To watch a method react**, let the jammer switch on during the run. In Setup > Jammer set
**switch on** to 5000 µs (after the 30 settle packets, which take 3120 µs), run, open **Weights**
and press **Play**. With the jammer on from the start the weights settle within the first packets
and then barely move.

### Sweep

![The Sweep tab after a preview.](figures/gui_sweep.png)

The sweep runs every SNR × JNR [[cell]] of its two lists, for every array and every direction
pair, and draws [one map per method](figure_sweep.html). The settings are on the left, the maps
on the right.

- **SNR and JNR lists** (dB, per port or at an isotropic antenna, as Setup > Power says; the labels
  follow it): the rows and columns of the maps, typed as values separated by commas. **range...** beside each list fills it from a range: its min, its max, and
  either a step or a number of points (both ends included), with the list it makes shown before
  **Use it** writes it into the field. At most 50 values.
- **Max SINR loading per cell** (see [below](#max-sinr-s-loading-in-a-sweep)): **as in Setup**
  (`fixed` in the file) or **rule at each SNR** (`rule`). The line under it gives the L in use.
- **workers:** the size of the pool (0: no pool); the same as `sweep.workers`.
- **Direction pairs** (see [below](#direction-pairs)): the signal and jammer directions the sweep
  runs. None: the Setup directions.
- **Preview** takes seconds: the analytic [[preview]] (a continuous jammer, steady state). Use it
  to choose the cells worth simulating; its accuracy is on the [Validation](validation.html) page.
- **Simulate** runs the packets, with [progress and **Cancel**](#while-a-run-is-in-progress); the line above the buttons
  estimates its time. Cancelled cells keep the runs that finished.
- **Reading the maps.** Above them: the **array**, then the measure: the loss to the oracle or
  to no jammer, in MER or output SINR, or the rate (the mean per-packet rate, which is the
  throughput under a pulsed jammer, or the rate at the median MER). Each cell shows the median
  over its runs. Hover over a cell for all its numbers.
- **Colour scale:** automatic, or the min and max you type. Both maps share it. The dB views and
  the Mb/s view keep their own, for the session.
- **Click a cell** to run it as a single run: its SNR, JNR, what they refer to, and its direction pair go into Setup (you
  confirm first), and the Single run tab shows its packets.
- **Save results** and **Load results** keep a sweep as a `.mat`; **Export CSV** writes one row
  per cell; **Export HTML** writes a report with every array's maps on the colour scales in use,
  the settings (the loading L included) and the configuration.

#### Direction pairs

A pair is one geometry: the signal's direction (θs, φs) and the jammer's (θj, φj), in degrees,
in the CST convention (θ from the z axis, φ from the x axis), as in Setup > Directions. The
sweep runs every cell for every pair (and every seed, and every array), and each cell shows the
median over all of them: the pairs are pooled, not shown one by one. So:

- with no pairs, the sweep runs the Setup directions only;
- several pairs give a map of how the methods do over that set of geometries, for example the
  jammer at several angles from the signal; each pair multiplies the run time;
- to see one geometry on its own, sweep it alone; clicking a cell runs it as a single run with
  the pair you choose.

**Add pair** copies the last row (or the Setup pair), **Remove pair** removes the selected row.
The bench checks each pair's geometry when it runs, as the Check button does: a signal direction
the array cannot see is an error, a jammer inside the main beam a warning.

#### Max SINR's loading in a sweep

Max SINR's loading $L$ comes from Setup > Methods: **loading from** `value` (a number) or `rule`
($L = \varepsilon N\,\text{SNR}_{\text{top}}$, from the SNR top and the assumed errors; see
[Max SINR](max_sinr.html#the-loading-rule)). The sweep's choice then says which SNR the rule
uses:

| Sweep: max SINR loading per cell | Setup: loading from `rule` | Setup: loading from `value` |
|---|---|---|
| **as in Setup** (`fixed`) | the rule at the SNR top, the same $L$ in every cell | the value, in every cell |
| **rule at each SNR** (`rule`) | the rule at each cell's own SNR | the rule at each cell's own SNR (the value is not used) |

**As in Setup** is what a deployment does: one loading, set for the top of the SNR range, whatever
the actual SNR; the maps then show the cost of a link below that top. **Rule at each SNR** shows
what max SINR could do if it knew the SNR exactly. Either way the assumed errors come from
Setup > Methods, and the loading also sets gap MVDR's [[per-packet check]], which runs max SINR.
$L$ depends on the array and on the signal direction (through the [[element spread]]), so it can
differ between arrays and pairs. The line under the choice gives it once the array is loaded,
the cell's hover line gives each cell's, and the HTML report lists it.

### Jammer map

![The Jammer map tab.](figures/gui_map.png)

The [[jammer map]] keeps the signal where Setup > Directions puts it and moves the jammer over
the sky: one [[preview]] per direction, for every array, and [one map per method](figure_jammer_map.html).
It answers the antenna engineer's question when the jammer's direction is not known: over how
much of the sky does the array, with each method, keep the link?

- **Jammer θ and φ range** (deg, `[min, max]`) and **step**: the grid of jammer directions, every
  step in θ and in φ. The whole sphere is θ 0 to 180 and φ 0 to 360 (360 is 0 again, counted
  once). A 5° step over the sphere is 37 × 72 = 2664 directions; the line above the button
  estimates the time (about a minute per array with 3 builds, on one core).
- **SNR and JNR refer to**: Setup > Power's own setting, at hand here (changing it here changes it
  there). *Per port* to compare **algorithms**, *isotropic* to compare **arrays**
  ([Which choice answers which question](#which-choice-answers-which-question)).
- **SNR and JNR** (dB): one of each for the whole map, the map's own.
- **Map (preview)** (Ctrl+R) makes it, with progress and **Cancel**. Max SINR's loading is as
  Setup > Methods sets it, one $L$ per array (with *isotropic* the rule's SNR top moves with the
  array's gain toward the signal); each direction is the
  median over the run seeds' [[hardware build|builds]].
- **Which arrays.** Every array of Setup > Arrays; the note at the top left names them.
- **Reading the maps.** Above them: the **array**, then what to **show**: the level (an
  *isotropic* map opens on it), the loss to no jammer (a *per port* map opens on it; the oracle's map
  is then the array's own limit) or the loss to the oracle, in MER or output SINR; or the rate. The colour scale works as the sweep's. **Hover** for a direction's numbers, in
  the panels under the maps;
  **click** it to run it as a single run (you confirm first; it sets Setup's directions, and
  Setup's SNR, JNR and what they refer to as on the map; the single run uses Setup's jammer and loading).
- **The arrays before any jammer** (left, below the buttons): one row per array with its [[array gain]]
  and mean element gain toward the signal, its MER with no jammer, and its guard sector.
- **The summary** (under it) gives each array and column, for a level, the level with
  no jammer, the share of the sky at the top rate, the median and the worst 10 %; for a loss, the
  share of the sky within 1 dB and 3 dB, the median and the worst 10 %. All are weighted by solid angle so the poles count
  for what they cover. **leave out the guard sector** removes the directions inside each array's
  [[guard sector]], where no method can help. The line above the table says what it covers.
- **Export CSV** writes one row per array and direction (with its solid angle, its angle to the
  signal and its flags); **Export HTML** a report with the summaries and the maps.

To compare candidate arrays, choose *isotropic*, add each array in Setup > Arrays and make one map: the
tables list every array, in the same incoming signal and jammer. The map is a preview: a continuous jammer at steady
state. Click the directions that matter to simulate them.

---

## Which choice answers which question

Several settings change what a number means. Each choice is right for one question and misleading for
another.

| Your question | Choose |
|---|---|
| Which **algorithm** is better on my array? | SNR and JNR *per port*; the loss to the oracle |
| Which **array** gives the better link? | SNR and JNR *isotropic*; the level (MER) or the rate, with every array in one sweep or one jammer map |
| How much does the jammer still cost **this** array? | the loss to no jammer |
| What does the user of the link get? | the rate |

### What the SNR and JNR refer to

*Setup > Power*, **SNR and JNR refer to** (`power.reference` in the file).

- **Per port** (as shipped): what one element port of the array receives, averaged over the elements. Every
  array gets the same level at its ports, so its element gain is divided out. The methods then meet the
  same conditions on every array and in every direction. It is also what you measure at a port.
- **Isotropic** (the same incoming signal): what a lossless 0 dBi antenna would receive at the array's
  place. Every array stands in the same signal and the same jammer, and adds its own element gain toward
  each.

With $G$ the mean realized gain of the elements in a direction, the two are

$$
\text{SNR}_{\text{port}} = \text{SNR}_{\text{isotropic}} + G(\theta_s, \phi_s)
\qquad
\text{JNR}_{\text{port}} = \text{JNR}_{\text{isotropic}} + G(\theta_j, \phi_j)
$$

For **one** array they are two ways to state the same link, and the note in Setup > Power gives both. They
differ when you compare **several** arrays. The two CST examples, signal at θ 30°, φ 0°, no jammer, perfect
hardware:

| | irregular_array_4 | patchs_with_monopoles |
|---|---|---|
| elements | 8 | 6 |
| mean element gain toward the signal | 6.9 dBi | −0.3 dBi |
| [[array gain]] toward the signal (element gain + 10 log₁₀ N) | 15.9 dBi | 7.5 dBi |
| output SNR at 20 dB **per port** (port SNR + 10 log₁₀ N) | 29.0 dB | 27.8 dB |
| output SNR at 13.1 dB **isotropic** (isotropic SNR + array gain) | 29.0 dB | 20.6 dB |

(These are over the whole channel. The app's output SINR is per used subcarrier and reads 0.9 dB more: the
signal's power sits in 52 of the 64 subcarriers.)

Per port the arrays look 1.2 dB apart, which is only 8 elements against 6: the weaker elements were given a
7 dB stronger signal. In the same incoming signal they are 8.4 dB apart, the difference in array gain.

**What isotropic assumes.** Every port has the same receiver noise, and that noise is stronger than the
noise the antenna picks up from outside. When the outside noise dominates, more element gain raises the
signal and that noise together, and the advantage shrinks.

**It leans on the exported gain.** An `.ffs` file records its power. A V/m `.txt` export does not: the bench
assumes CST's default input, 0.5 W. Per port a wrong assumption cancels; isotropic it moves that array's
levels dB for dB, and a warning says so. patchs_with_monopoles is such an export.

**Older files.** A configuration without `power.reference` is refused, with the line to add:
`reference: port` keeps the results it gave. A sweep saved before the setting existed counts as per port.

### Level, loss to the oracle, loss to no jammer

- **Loss to the [[oracle]]**: how far a method is from the best fixed weights on this array, in this
  scene. For comparing **algorithms**; the array's own limits are in both and cancel.
- **Loss to no jammer**: what the jammer still costs after nulling, against this array's own link without
  it. It is relative to each array's own level, so **it hides gain**: a weak array that loses little looks
  as good as a strong one. Use it to see how evenly one array protects its link.
- **The level** (MER, output SINR) or the **rate**, *isotropic*: for comparing **arrays**, beside each
  array's gain and its MER with no jammer.

### MER, output SINR or rate

- **[[MER]]**: what an [[EVM]] meter reads. It averages the error power, so a tone that ruins a few
  subcarriers lowers it a lot.
- **[[Output SINR]]**: the flat SINR of the same capacity, what the link could carry with ideal coding. The
  same tone costs it little.
- **Rate** (Mb/s): what the user gets, from the [[rate table]]. It stops at the link's top rate, so two
  arrays on a strong link can tie there. Then compare the MER, their margin, or lower the SNR.

### Max SINR's loading: from the rule or a value

- **Rule**: from the top of the SNR range, the calibration accuracy and the array. It sets each array its
  own $L$, as the receiver you would build for it. With *isotropic* the rule adds the array's element gain
  toward the signal, because the loading works on what the ports receive: an array with more gain needs
  more loading.
- **Value**: the same $L$ for every array, whatever its gain. To repeat a test, or to see what a loading
  already fixed in a receiver does. **A value belongs to the levels it was worked out for.** One from
  per-port levels is too light for an array with gain once the levels are isotropic: its signal is stronger
  at the ports, max SINR cancels it, and that can mislead gap MVDR's [[per-packet check]] too. Example:
  irregular_array_4, SNR 20 and JNR 30 dB isotropic, a jammer at θ 120°, φ 60°: with $L = 50.8$ (right for
  20 dB per port) gap MVDR loses 12.6 dB; with the rule's $L = 250$ it loses nothing. After changing what
  the SNR refers to, use the rule, or compute the value again.

In a sweep, **as in Setup** answers "what will my receiver do?": one loading for the whole SNR range.
**Rule at each SNR** answers "what could max SINR do if it knew the SNR?"
([Max SINR's loading in a sweep](#max-sinr-s-loading-in-a-sweep)).

### Leaving out the guard sector

- **Counted** (as shipped): the whole sky a jammer could come from. Use it to compare **arrays**: a wide beam has
  a wide [[guard sector]], and that cost belongs to the array.
- **Left out**: only the directions where a null is possible. Use it to compare **algorithms**, or to see
  how an array does once the jammer is outside its beam.

---

## Your own CST exports

[Preparing your arrays](inputs.html) says what to export from CST and how to arrange it, step by
step. In short:

- **One folder per array, one file per element and frequency**, all `.ffs` or all `.txt`, with the
  element index in brackets in the name (`..._[3].ffs`). Elements are ordered by that index.
- `.txt` exports may be in V/m (the input power is then taken as CST's default 0.5 W, and a
  warning says so; it matters with *isotropic* levels) or in gain units; `.ffs` files carry their own power and phase reference.
- **The component.** Choose it explicitly: `Copol` or `Cross` for patch-like arrays, `Theta` or
  `Phi` for dipoles. `.ffs` files give Copol and Cross as Ludwig-3 components referenced to x.
- **The frequency sweep** (recommended): every element at every frequency, the frequency in MHz
  in the name: `farfield_source_(f=2390)_[3].ffs` or `farfield (f=2390) [3]__name.txt`. It may
  share the array's folder (`sweep_folder: null`; the carrier's files are then the pattern) or
  sit in a folder of its own (`sweep_folder`, with the carrier again). It must include the
  carrier and cover the whole channel, carrier ± 10 MHz: a jammer outside the swept band is an
  error, because the band model never extrapolates. Without a sweep the band is a
  [[linear-phase band]].
- Every file must use the same angle grid (the examples use 1° steps: θ 0–180°, φ 0–359°).

Two CST arrays in `examples/` show both formats: irregular_array_4 (`.ffs`, component Copol) and
patchs_with_monopoles (V/m `.txt`, component Cross), each with its sweep over 2390–2410 MHz.
Three ideal textbook arrays (a line and a ring of 8 dipoles, and 4 × 4 patches) are computed, not
simulated in CST, and hold the carrier only ([Preparing your arrays](inputs.html#checklist)). Each
array has its own configuration file.

---

## The configuration file

Every key is required, and an error names a missing or unknown key; there are no hidden
defaults. The shipped `source/bench_config.yaml` comments every key. Relative paths are relative
to the file's folder; **Save as** in another folder writes them as absolute paths.

| Section | Keys |
|---|---|
| `arrays` | `name`, `folder`, `sweep_folder` (`null` when the folder holds the sweep or there is none), `component` per array; `carrier_hz` |
| `geometry` | `signal` and `jammer` as `{theta_deg, phi_deg}`; `pairs` for the sweep (or `null`) |
| `link` | `name`, `sample_rate_mhz`, `fft_size`, `cp_samples`, `subcarriers`, `pilots`, `modulation_order`, `data_symbols`, `gap_us`, `min_idle_us`, `rate_table` (`mer_db`, `rate_mbps`) |
| `power` | `reference` (`port` or `isotropic`: what every SNR and JNR in the file refers to, the sweep's, the map's and the SNR top's included), `snr_port_db`, `jnr_port_db` (single run; the names are older than `reference`) |
| `jammer` | `spectrum`, `cw_offset_mhz`, `band_mhz`, `period_us`, `duty`, `phase_us`, `on_us`, `off_us` |
| `hardware` | `phase_rms_deg`, `gain_rms_db`, `pattern_noise_db`, `pattern_correlation_deg`, `build_seeds` |
| `methods` | `gap_mvdr`, `max_sinr`; `max_sinr_loading`: `source`, `value`, `snr_top_db`, `assumed` errors |
| `run` | `seeds`, `settle_packets`, `scored_packets_min`, `jammer_periods_min`, `packets_max` |
| `sweep` | `snr_port_db`, `jnr_port_db` lists, `loading` (`fixed` or `rule`), `workers` |
| `jammer_map` | `theta_deg` and `phi_deg` as `[min, max]`, `step_deg`, `snr_db`, `jnr_db` |
| `advanced` | `forgetting_lambda`, `block_us`, `quiet_threshold_db`, `gap_mvdr_loading`, `f1_threshold_db` |

Checks made before anything runs, besides each key's own range:

- every time is a whole number of samples at the link's sample rate (1 µs = 20 samples for
  Wi-Fi 20), and `gap_us` and `min_idle_us` are multiples of `block_us`;
- the link: the prefix shorter than the FFT, the used subcarriers inside half the FFT, the pilots
  among the used subcarriers with at least one left for data, a QAM order of 4 to 1024, the rate
  table's thresholds increasing with one positive, increasing rate each; a link other than the
  validated Wi-Fi 20 MHz is a warning;
- a spectrum's own keys are set and the others are `null`; tones and bands lie inside the
  channel (±10 MHz for Wi-Fi 20) and inside the swept band;
- `build_seeds` is `null` when every hardware error is 0, and otherwise one per run seed;
- warnings: `min_idle_us` larger than `gap_us` (gap MVDR would learn signal), `settle_packets`
  below three memory lengths, a switch-on inside the unscored settle, an advanced value other
  than the validated one;
- a run longer than `packets_max` packets is refused, naming the numbers that set its length.

---

## Run time and workers

A single run of 3 seeds × 90 packets takes about 3 s, plus some seconds to read the array the first
time. It uses the workers when they are already started; it starts them only when it would take more
than half a minute without them. A sweep's **Simulate** runs cells × pairs × seeds × arrays such runs
on the workers; the Sweep tab estimates its time. A jammer map costs a few milliseconds per direction and build:
about a minute for a 5° map of the sphere with 3 builds, on one core. `sweep.workers` sets the pool size (0: no pool). The same seeds
give the same numbers with or without a pool.

---

## From a script

```
cd source
run_bench('bench_config.yaml', 'single', 'results')     % every array: .mat, .csv, .html
run_bench('bench_config.yaml', 'preview', 'results')    % the sweep's preview: .mat, .csv, .html
run_bench('bench_config.yaml', 'simulate', 'results')   % the sweep simulated: .mat, .csv, .html
```

Each call writes a new time-stamped folder under `results/` with the outputs and a copy of the
configuration used. To call the methods from your own code:

```
model  = array_load(array_cfg, carrier_hz);               % your exports
state  = gap_mvdr_init(model, params);                   % params: see the function's help
[w, state, info] = gap_mvdr_step(state, buffer, model, params);   % once per packet
```

`buffer` is $N \times n$: the element samples from the end of the previous packet to the end of
this one. `help gap_mvdr_init` lists every parameter; none has a default.

> **Your code supplies the packet timing.** Gap MVDR does not find the packets, and the package
> holds no packet detection. With the shipped `min_idle_us: 16` on a 16 µs gap, `buffer` must start
> within 0.1 µs of the previous packet's end; with `min_idle_us: 8` it may start up to 8 µs after it.
> [Packet timing](gap_mvdr.html#packet-timing) has the measured cost of an error. Max SINR takes any
> stretch of samples; [Starting without packet timing](gap_mvdr.html#starting-without-packet-timing)
> describes a studied way to get the timing from it at the first start, which you would have to build.

---

## The tests

```
cd source/tests
run_all_tests('../../examples')
```

About 10 minutes on base MATLAB R2020a; one PASS / FAIL line per check, and an error at the end
if any failed. What they check is on the [Validation](validation.html) page.
