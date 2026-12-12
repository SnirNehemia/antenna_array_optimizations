# Manual Pattern Tuner: application and source code

An interactive tool to shape the radiation pattern of an antenna array. You set the complex
weight (amplitude and phase) of each element and see the array pattern update at once. You can
add peak and null directives and let the optimizer find the weights. When the data folder also
holds the array's Touchstone file, the tool shows the S-parameters, the scan (active) reflection
of every port and the effective gain.

## Contents

```
README.md                         this file
USER_GUIDE.md                     what every panel, tab and button does
scan_parameters_equations.pdf     equations behind the S-parameter and scan quantities
scan_parameters_equations.md      the same, as text
app/
    OptimizerApp.exe              the application (no MATLAB licence needed)
    Run_OptimizerApp.bat          launcher: start the application with this
    README.md                     notes on running and rebuilding the exe
source/
    MATLAB/scripts/optimizer_app.m        entry point
    MATLAB/scripts/matlab_config.yaml     default configuration, commented
    MATLAB/assets/                        app icon (.svg master, .png, .ico) and make_icon.ps1
    MATLAB/matlab_utils/                  all functions and the ManualWeightsTuner class
    data/irregular_4_on_beast/            11-element array, .ffs patterns + .s11p (default)
    data/WiFi_array_2_on_beast/           23-element array, .ffs patterns + .s23p
    data/Dipole/                          single dipole, .txt pattern, no S-parameters
```

## Running the application

1. Install the **MATLAB Runtime R2026a** (free, version 26.1 exactly):
   https://www.mathworks.com/products/compiler/matlab-runtime.html
2. Double-click `app/Run_OptimizerApp.bat`.

The 11-element array loads at start-up. **Load Data Folder…** opens beside the three bundled
arrays; point it at any folder of CST `.ffs` or `.txt` far-field exports, one file per element,
optionally with one `.sNp` file of the same model.

## Running from source

Requires **MATLAB R2020a or newer** with the **Optimization Toolbox** (used by the optimizer).
In MATLAB, from the `source` folder:

```matlab
addpath('MATLAB/scripts');
optimizer_app                                    % default config
optimizer_app('MATLAB/scripts/matlab_config.yaml')   % or a config of your own
```

Keep the folder layout as it is: `optimizer_app.m` finds `matlab_utils/` and the config relative
to itself, and the config names its data folder relative to `source/`.

## Rebuilding the application

Requires MATLAB R2026a with MATLAB Compiler. From the `source` folder:

```matlab
addpath(genpath('MATLAB/matlab_utils'));
mkdir('build');
mcc('-m', 'MATLAB/scripts/optimizer_app.m', '-o', 'OptimizerApp', '-d', 'build', ...
    '-r', 'MATLAB/assets/optimizer_app_icon.ico', ...
    '-a', 'MATLAB/scripts/matlab_config.yaml', '-a', 'MATLAB/assets/optimizer_app_icon.png', ...
    '-a', 'data/irregular_4_on_beast', '-a', 'data/WiFi_array_2_on_beast', '-a', 'data/Dipole');
```

An exe built with another MATLAB release needs the Runtime of that release.

## Where to start in the code

- `ManualWeightsTuner.m`: the GUI class; builds the window and handles every control.
- `compute_array_factor.m`: the array pattern from the element patterns and the weights.
- `build_cost_function.m`, `run_optimizer.m`: the peak and null directives and the optimizer.
- `parse_cst_file.m`, `parse_ffs_file.m`, `load_element_patterns.m`: reading CST exports.
- `read_touchstone.m`, `load_array_sparams.m`, `scan_metrics.m`, `scan_sweep.m`: S-parameters and
  the scan quantities; `scan_parameters_equations.pdf` gives the equations.

Each function starts with a header that describes its inputs, outputs and conventions.
Angles are in radians inside the code and in degrees on screen; the optimizer works on linear
field values, and dB is for display only.
