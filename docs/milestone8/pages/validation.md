# Validation

Two kinds of evidence back the package. The **tests** check the physics and the contract of
every part, in about 10 minutes. The **reproduction** re-runs the cases behind the measured
numbers on the other pages, on the same seeds, and shows that the bench gives the same numbers
as the studies that produced them. Both run on base MATLAB R2020a; the [[preview]]'s accuracy
is measured on the same cases.

---

## The tests

`run_all_tests('../../examples')` from `source/tests` (the [User guide](user_guide.html)).
On MATLAB R2020a: **89 passed, 0 failed** (26 December, suite by suite), and one skipped: G6, the
theme switch, which needs MATLAB R2025a or newer and passes on R2026a. The five newest checks (C11,
P12–P14, G26) cover what the SNR and JNR refer to.

| Suite | Check | What it shows | Measured |
|---|---|---|---|
| Configuration | C1 | the shipped and example configurations validate | 0 warnings |
| | C2 | every key is required, and the error names it | 84 keys removed one at a time |
| | C3 | an unknown key is an error | |
| | C4 | save to another folder and reload gives the same configuration | |
| | C5 | both CST example arrays load with their sweeps | sweep −10 to +10 MHz from the carrier |
| | C6 | the link presets: each validates, with its standard's data and pilot subcarriers and an 88 µs packet; only Wi-Fi 20 MHz is the validated link, and its generic numbers are exactly the Wi-Fi ones | 48 + 4, 108 + 6, 234 + 8 |
| | C7 | a wrong link is an error naming its key (prefix, subcarriers, pilots, QAM order, rate table, a time that is not a whole number of samples, a tone outside the channel) | 8 cases |
| | C8 | one folder holding every frequency loads exactly as the two-folder layout; a second sweep folder beside it, and a folder without the carrier, are refused | both arrays identical |
| | C9 | the folder against the sweep folder: another array's sweep, one frequency as a sweep, a wrong carrier and a narrow sweep are reported from the names; two elements' files swapped are refused from the patterns | 5 faults |
| | C10 | the chirp jammer's two settings; a missing one, a sweep too fast for the sample rate, another spectrum's setting left in, and a chirp setting on another spectrum are errors naming the key | 5 mistakes |
| | C11 | `power.reference`: a file without it is refused with the line to add, another value and the older map setting are refused by name; both values survive a save and a reload; the app writes the shipped file's text exactly | 3 mistakes |
| Loading | L1 | the calculator's $\varepsilon^2$ formula reproduces the calibration-accuracy study | to 0.01 dB over 100 directions |
| | L2 | a loading value is used as given | |
| | L3 | the formula's median against the studies' Monte-Carlo $\varepsilon^2$ | −0.44 dB (irregular_array_4), −0.92 dB (patchs_with_monopoles) |
| Gap MVDR, on built cases | S1 | a steady jammer: the [[per-packet check]] never switches | 0 switches |
| | S2 | a pulse in the gap's last half is learned through the head | 0.02 dB |
| | S3 | a jammer only in the packets: the check switches and recovers | 19 of 19 packets switched; 23.6 dB lost without the check, 0.83 dB with it |
| | S4 | the check never changes $\mathbf{R}_{\text{in}}$; a switch gives max SINR's weights exactly | difference 0 |
| | S5 | no silent defaults: every missing parameter is an error | 11 cases |
| Ideal arrays | I1 | the three textbook examples load, without a sweep | 0 warnings |
| | I2 | the phase centres fitted from their patterns are the arrays' geometry | within 0.0003 wavelengths |
| | I3 | their elements' gains are the closed forms' | within 0.003 dB |
| | I4 | a single run of each configuration: gap MVDR within 1 dB of the oracle | 0.01–0.02 dB; the plain beam 14–22 dB below |
| | I5 | a [[jammer map]] of the whole sphere has a value in every direction | 84 directions each |
| Physics | P1 | the [[oracle]] bounds every method | CW and barrage |
| | P2 | no jammer: the plain beam is the optimum, and both methods stay within 0.3 dB of it | within 0.001 dB |
| | P3 | gap MVDR holds a 40 dB CW jammer below the noise | residual −32.6 dB (worst packet) |
| | P4 | gap MVDR learns no signal: the same loss at SNR 5 and 20 | 0.03 / 0.03 dB |
| | P5 | the analytic [[MER]] is what a receiver demodulating the packets measures | CW, partial band and chirp: within 0.02 dB on irregular_array_4; on patchs_with_monopoles the analytic MER is 0.13–0.18 dB better than the receiver's (limits 0.2 and 0.3 dB). See [The score](simulator.html#the-score) |
| | P6 | the methods run unchanged on the wider presets: the oracle bounds them, gap MVDR stays within 1 dB of it, and the rate follows the link's table | 802.11ac 80 MHz barrage: 0.01 dB; 802.11n 40 MHz pulsed CW at 12 MHz: 0.00 dB |
| | P7 | the leakage's closed form equals the sum it replaces | within 4.9·10⁻¹⁶ N² over 100 random gates |
| | P8 | the [[jammer map]]: its weights cover the sphere; at three directions it equals the sweep's preview, whose hardware is built at those directions only; the guard flag holds the signal and not its opposite; θ's own weighted median over the sphere is 90° and its 90 % point the grid row the cap's area gives | 4π sr to 10⁻⁹; within 10⁻⁹ dB at 3 of 3 directions; 90° and 150° |
| | P9 | the [[chirp jammer]]: its waveform turns at its stated frequency and joins across packets; scored from its samples, a CW tone gets the score the spectral lines give; gap MVDR stays within 0.5 dB of the oracle | 10⁻¹⁴ dB between the scores; 0.02 dB from the oracle at JNR 40 |
| | P10 | the [spectrograms](figure_spectrogram.html): the jammer's part of what an element receives has the JNR stated, and the rest is the same run without the jammer; white noise averages 0 dB and a tone stands at its frequency; Setup's preview of the typical chirp climbs at its rate | JNR within 0.04 dB; 10⁻¹⁴ left over; 2.19 of 2.22 MHz per µs |
| | P11 | the [[jammer map]] and the element gain: the same array with 3 dB more gain in front and 10 dB less behind. Per port, the two maps are equal; at an isotropic antenna the levels per port move by just that, the no-jammer MER and the rule's loading by 3 dB, and a direction equals the sweep at the levels worked out by hand | equal to 10⁻⁶ dB; within 10⁻⁹ dB |
| | P12 | the [[power reference]]: a single run and a sweep cell at isotropic levels equal those at per-port levels higher by the mean element gains, the rule's loading included | equal at every packet |
| | P13 | every element made 6 dB weaker: per port nothing changes; at an isotropic antenna the no-jammer SINR falls by 6 dB | within 10⁻¹² dB; 6.000 dB |
| | P14 | both CST arrays' element gain, [[array gain]] and no-jammer output SNR on perfect hardware, per port and isotropic, against a separate hand calculation | within 0.05 dB, the rounding of the hand calculation |
| Reproduction | | 28 steady runs: MER over the scored packets | largest difference 2.2·10⁻⁷ dB; check switches identical |
| | | SNR 25 and 30: the check never switches | 4 cases |
| | | 8 cells of new jammer settings (below) | every packet within 10⁻⁶ dB |
| GUI | G1–G5 | the window built and driven through its own actions: an invalid edit, the geometry check (and from the Run menu, which opens its result), the calculator and its Monte-Carlo check (verdict and table), a single run with its tiles, its table, its seed menu naming each build and the three beam views, its exports, a preview sweep with its loading stated in words and numbers | |
| | G6 | the theme switch draws the plots again in its colours | R2025a+ (skipped on R2020a) |
| | G7 | save as and reload: the same configuration, old results cleared; Ctrl+S saves | |
| | G8 | the sections and their summaries; an error opens its section, marks its field and says where | 63 fields, each with a tooltip |
| | G9 | every jammer preset gives a valid configuration | 7 presets |
| | G10 | a missing array folder: located, marked, fixed with Change folder | |
| | G11 | every help link opens an existing page and section; every page of the Help menu exists; every plot's **?** opens its own page, and the pairs' **?** its section | 14 links, 9 pages, 11 plot and pair pages |
| | G12 | the section titles carry their group's colour in both themes, with the key above them | 4 groups |
| | G13 | a link preset fills the Link section: 802.11n is valid and marked not validated in the warnings, the title and the note; Wi-Fi 20 MHz is the validated link again | 3 presets |
| | G14 | the plots' interactions: the beam map spans θ 0–180° only; hovering reads the packet's and the pattern's values; a click on the map opens the cut through that point; the sweep's colour scale takes a chosen min and max (a min above the max is refused), kept apart for dB and Mb/s, and returns to automatic; the sweep report holds every map; a click on a cell runs it as a single run | |
| | G15 | the layout, on a visible maximized window with every section open and every tab filled: no text cut off, wider than its control or clipped in a button, no table hiding rows | 0 problems at 1280 × 627, the Jammer map tab included |
| | G16 | a sweep list from a range: a step or a number of points gives the expected list; a max below the min, more than 50 values, one point between two ends and a zero step are refused; the range dialog lays out with nothing cut off | 4 refusals |
| | G17 | **Help > Search**: a question typed in words, about the Run menu's geometry item, finds the user guide's Run menu section among the first three; opening a result opens its page at its section; the search window lays out with nothing cut off | |
| | G18 | the jammer map: a coarse map fills four maps and the summary (the whole sphere); every view redraws and retitles the table; leaving out the guard sector says so; hovering names the direction, its angle to the signal and the guard sector; the CSV has a row per direction and the report every map; a wrong step names Jammer map; a direction runs as a single run with the jammer there, at the map's levels; each [[power reference]] opens on its own view and says what it is for | 84 directions in 4 s |
| | G19 | two arrays: both listed before any map, a map with its summary and its arrays' table of both, and the per-port note that it compares jammer rejection, not link strength; a sweep folder of another array is an error in Setup and in the status bar; **Check files** confirms both; a map made before Setup's arrays changed says so | |
| | G20 | the player: it opens at the packet the jammer switches on in; steps, Play and Pause; the element list shows the settings of that packet, and those settings rebuild the weights; the beam follows; the CSV holds every element | |
| | G21 | a run leaves the window usable: its bar shows, the last results can be read and played, Setup can be edited without touching the run, a second run is refused; Cancel keeps what is finished; closing the window stops the run | |
| | G22 | the packet plot and the jammer strip under it share one time axis: the same left and right edges, and zooming one zooms the other | 0 px apart |
| | G23 | the spectrograms: over the run they keep the strip's time axis; over a packet they follow the player; their samples are the run's own, to the bit; hovering reads them | a CW tone in the gap: 35 dB over the noise at element 1, below the noise after gap MVDR |
| | G24 | the dials and the tiles: the settings of the packet shown, before and after a step; the best setting is the oracle's; a weak element's phase is fainter | |
| | G25 | the line over the results names the jammer they ran with and the Setup section changed since, on the three tabs, and clears when the change is undone; Setup's preview follows the jammer's fields | |
| | G26 | what SNR and JNR refer to: the labels, notes and each array's levels both ways follow the choice; the calculator converts its SNR top; a sweep's cell brings its own choice; the CSV and the report name it; a sweep saved without it counts as per port; a file without it, or with another value, is refused and the open configuration stays | 9 labels |

---

## The measured numbers, reproduced

`validation_report('../../examples', 4)` from `source/tests` re-runs every case of the studies'
steady replay through the bench: both CST example arrays, port SNR 5 and 20, a CW jammer at
+3.28 MHz, JNR −5 to 40, 12 direction pairs, and per pair 3 noise seeds on clean hardware and
3 hardware builds with the calibration errors (1°, 0.5 dB, −30 dB): **1728 runs in 48 cells**.
Max SINR uses the loading the studies used (the Monte-Carlo $\varepsilon$, $L$ = 53.5 and 19.9
at SNR 20). It compares each cell's median loss to the oracle with the stored one.

In all 48 cells the bench's median equals the stored one: the largest difference is
4·10⁻⁸ dB for gap MVDR, 3·10⁻⁸ dB for max SINR and 2·10⁻⁷ dB for the plain beam. Gap MVDR is
within 0.30 dB of the oracle in **48 of 48 cells** (the largest, 0.30 dB, on
patchs_with_monopoles at JNR 0). The run took 320 s on 4 workers.

Max SINR's loading assumes the calibration errors on both hardware classes, as a deployment
configured for them would; on clean hardware it is therefore heavier than needed, which is why
max SINR also loses up to 4.1 dB on clean irregular_array_4 at SNR 20 (the report's CSV).

The headline cells (median loss to the oracle over 36 runs, dB):

**irregular_array_4**, port SNR 20, calibration errors:

| JNR (dB) | gap MVDR: studies | bench | preview | max SINR: studies | bench | preview | plain beam |
|---|---|---|---|---|---|---|---|
| -5 | 0.09 | 0.09 | 0.09 | 2.95 | 2.95 | 2.92 | 0.82 |
| 0 | 0.08 | 0.08 | 0.08 | 3.79 | 3.79 | 3.76 | 2.50 |
| 5 | 0.05 | 0.05 | 0.05 | 5.66 | 5.66 | 5.60 | 5.58 |
| 10 | 0.03 | 0.03 | 0.03 | 6.39 | 6.39 | 6.38 | 9.75 |
| 20 | 0.02 | 0.02 | 0.02 | 3.45 | 3.45 | 3.47 | 19.35 |
| 40 | 0.02 | 0.02 | 0.02 | 2.27 | 2.27 | 2.22 | 39.31 |

**patchs_with_monopoles**, port SNR 20, calibration errors:

| JNR (dB) | gap MVDR: studies | bench | preview | max SINR: studies | bench | preview | plain beam |
|---|---|---|---|---|---|---|---|
| -5 | 0.24 | 0.24 | 0.24 | 2.76 | 2.76 | 2.77 | 1.37 |
| 0 | 0.30 | 0.30 | 0.31 | 3.44 | 3.44 | 3.45 | 3.96 |
| 5 | 0.19 | 0.19 | 0.20 | 5.35 | 5.35 | 5.35 | 7.90 |
| 10 | 0.08 | 0.08 | 0.09 | 5.83 | 5.83 | 5.83 | 12.51 |
| 20 | 0.02 | 0.02 | 0.02 | 3.27 | 3.27 | 3.30 | 22.34 |
| 40 | 0.01 | 0.01 | 0.01 | 1.65 | 1.65 | 1.65 | 42.32 |

The report also writes every cell to a CSV file.

### The new jammer settings

Eight cells of the validation grid for the jammer settings the package adds (both arrays, SNR
20, JNR 20, calibration errors, one run each) are reproduced packet by packet by the tests: a
partial-band jammer, a pulse every 8 µs, a pulse locked to the packet step, and a 10 ms pulse
with duty 0.1 (321 packets). Every packet's MER and output SINR, the no-jammer reference, the
pulse phase drawn and every switch of the per-packet check are the same as the study's, to
10⁻⁶ dB. Together with the steady cells, this ties the bench to every number quoted on the
[Gap MVDR](gap_mvdr.html) and [Max SINR](max_sinr.html) pages: they were measured by the code
the bench reproduces.

---

## The preview's accuracy

The same 1728 runs were also previewed (the steady state of each method's covariance, a perfect
detector, scored by the same formulas). Against the simulation, per cell:

| | Gap MVDR | Max SINR | Plain beam |
|---|---|---|---|
| Median \|preview − simulation\| over the 48 cells | 0.00 dB | 0.01 dB | 0.00 dB |
| Largest | 0.02 dB | 0.22 dB | 0.00 dB |

The largest differences are on patchs_with_monopoles, clean, SNR 5, JNR 0 for gap MVDR (0.31
against 0.29 dB), and on irregular_array_4, clean, SNR 20, JNR 20 for max SINR (1.45 against
1.67 dB). Where they differ, the preview is mostly the optimistic one: it uses each covariance's
expected value, without the sample estimate's own noise.

The preview is meant for this case: a continuous jammer at steady state. It does not model
pulses, a jammer switching on, the detector's mistakes or the estimate's own noise, so on a
pulsed jammer its numbers are those of a continuous one. A chirp is
previewed as its average over a sweep: for the typical one (20 MHz in 9 µs) that is within 0.02 dB
of the simulation for gap MVDR and 0.10 dB for max SINR, but for one wider than the channel (60 MHz
in 27 µs), which arrives as pulses, max SINR's preview is up to 1.8 dB off (gap MVDR's 0.04 dB;
12 cells each, both arrays). Use it to choose the cells worth
simulating, and quote the simulation.

---

## MATLAB versions

The source runs on base MATLAB R2020a with no toolbox: the tests, the reproduction and a
headless build of the whole window pass there, and the validation report run there without a
pool gives the same numbers as on R2026a with 4 workers, to 2·10⁻¹² dB (994 s on one core). The app is compiled with MATLAB R2026a and runs
on the MATLAB Runtime R2026a. With the Parallel Computing Toolbox, runs use a pool of workers;
every run has its own seed, so the numbers are the same with or without a pool.
