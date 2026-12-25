# not_my_jam: anti-jam beamforming for packet links

Two adaptive beamforming methods that protect a link from a jammer, their description, and a
test bench that runs them on your own antenna array exports.

- **Gap MVDR** learns the jammer in the idle time between packets, when the wanted transmitter
  is silent and the jammer is not. It has no loading to tune and cannot cancel the signal.
  It needs your receiver to tell it when each packet ended: within 0.1 us as shipped, or up to 8 us
  late with `min_idle_us: 8` ("Packet timing" in `docs/gap_mvdr.html`).
- **Max SINR** learns from everything received; it works on links that never go quiet, and is
  set from the link's SNR range and the units' calibration accuracy.

Start with `docs/index.html` (or `docs/index.pdf`): it explains both methods, what was measured
and where each one fails, and links to every other page.

## Contents

```
README.md          this file
app/
  not_my_jam.exe          the bench's window (no MATLAB licence needed)
  Run_not_my_jam.bat      start the app with this
  RUNTIME.md              the MATLAB Runtime it needs, and how the exe was built
docs/
  index                   overview: the methods, what was measured, the limits
  gap_mvdr, max_sinr      the two methods: the math, the settings, the measured performance
  simulator               the link, the jammer, the array and hardware models, the score
  user_guide              the app's five tabs, the configuration file, running from a script
  inputs                  preparing your arrays: what to export from CST, file names, folders
  figures, figure_*       reading each plot of the app, the jammer map among them
  validation              the tests and the reproduction of the measured numbers
  glossary                every term, symbol and unit
  (each as .html and .pdf; figures/ holds the figures and make_figures.m, which draws them)
source/
  not_my_jam.m            the app, from MATLAB
  run_bench.m             the bench from a script: a configuration in, results out
  bench_config.yaml       the shipped configuration, every key commented
  io/ array/ sim/ methods/ score/ bench/ gui/ tests/
examples/
  irregular_array_4/            8-element array, CST .ffs exports at 2.4 GHz
  irregular_array_4_sweep/      its CST frequency sweep, 2390-2410 MHz
  irregular_array_4.yaml        its configuration
  patchs_with_monopoles/        6-element array, CST .txt exports (V/m)
  patchs_with_monopoles_sweep/  its CST frequency sweep, 2390-2410 MHz
  patchs_with_monopoles.yaml    its configuration
  synthetic_dipole_line_8/      ideal textbook array: 8 half-wave dipoles on a line (computed, not CST)
  synthetic_dipole_ring_8/      ideal textbook array: 8 half-wave dipoles on a circle
  synthetic_patch_4x4/          ideal textbook array: 4 x 4 patches
  synthetic_*.yaml              their configurations (2.4 GHz only, no frequency sweep)
```

## Running the app

1. Install the free **MATLAB Runtime R2026a** with its **Parallel Computing Toolbox** add-on
   (`app/RUNTIME.md`).
2. Double-click `app/Run_not_my_jam.bat`. It opens `source/bench_config.yaml`; **File > Open
   example** opens the others, and **Help** opens this documentation. The window starts dark
   (**View > Dark theme** switches) and remembers its theme, size and open sections.

## Running from source

Requires **MATLAB R2020a or newer**; no toolbox is needed (with the Parallel Computing Toolbox,
runs use a pool of workers). In MATLAB, from the `source` folder:

```matlab
not_my_jam                                              % the app, shipped configuration
not_my_jam('../examples/patchs_with_monopoles.yaml')    % another configuration
run_bench('bench_config.yaml', 'single', 'results')     % without the window
```

Keep the folder layout as it is: the configurations name their arrays relative to themselves.

## Testing

From `source/tests`, `run_all_tests('../../examples')` runs every check (about 5 minutes) and
`validation_report('../../examples', 4)` re-runs the measured cases behind the Validation page
(about 5 minutes on 4 workers).
