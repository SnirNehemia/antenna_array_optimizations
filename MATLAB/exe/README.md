# OptimizerApp (standalone executable)

Standalone build of `MATLAB/scripts/optimizer_app.m` (the interactive manual
weight tuner), produced with MATLAB Compiler (`mcc`). Bundles all of
`MATLAB/matlab_utils/`, the default `matlab_config.yaml`, and three element-pattern folders:
`data/irregular_4_on_beast/` (the customer's 11-element array with its `.s11p`, the default),
`data/WiFi_array_2_on_beast/` (the customer's 23-element array with its `.s23p`) and
`data/Dipole/` (a single dipole without S-parameters). It runs without a MATLAB license —
only the MATLAB Runtime is needed.

## Running it

Double-click **`Run_OptimizerApp.bat`**, not `OptimizerApp.exe` directly — the
batch file puts the MATLAB Runtime DLLs on `PATH` first. `OptimizerApp.exe`
will fail with `Could not find version 26.1 of the MATLAB Runtime` if launched
on its own without that DLL directory on `PATH`.

- On a machine with full **MATLAB R2026a** installed (this build machine), the
  required DLLs live under `<matlabroot>\runtime\win64` — already set in the
  `.bat` file.
- On a machine with only the **MATLAB Runtime R2026a** installed (no full
  MATLAB), edit `MATLAB_RUNTIME_DIR` in `Run_OptimizerApp.bat` to point at that
  installation's `runtime\win64` folder instead. Get the installer from
  https://www.mathworks.com/products/compiler/matlab-runtime.html (must match
  R2026a exactly).

Once running, use the **Load Config** / **Load Data Folder** buttons in the
GUI to point at a different `config.yaml` or element-pattern folder — the
bundled default (`data/irregular_4_on_beast/`) is only a starting point. **Load Data
Folder** opens in the folder that holds the bundled arrays, so the other two are one click
away.

Element-pattern folders may hold CST `.txt` exports or `.ffs` files. If a folder also
holds one Touchstone `.sNp` file of the same model, the S-Parameters and Scan Parameters
tabs and the "Show: Effective gain" toggle become active. The config must then have the
`sparams:` section; the bundled `matlab_config.yaml` has it. The customer data folder
`data/irregular_4_on_beast` is bundled and loads at start-up, so these features are active
straight away.
See `docs/HOW_TO_USE.md` §2a and `docs/Optimizer/scan_parameters_equations.md`.

## Rebuilding after MATLAB source changes

From the repo root, in MATLAB (with MATLAB Compiler licensed):

```matlab
addpath(genpath('MATLAB/matlab_utils'));
mcc('-m', 'MATLAB/scripts/optimizer_app.m', ...
    '-o', 'OptimizerApp', ...
    '-d', 'MATLAB/exe', ...
    '-a', 'MATLAB/scripts/matlab_config.yaml', ...
    '-a', 'data/irregular_4_on_beast', ...
    '-a', 'data/WiFi_array_2_on_beast', ...
    '-a', 'data/Dipole');
```

`mcc` auto-detects all `.m` dependencies (including the `ManualWeightsTuner`
class) via the call graph as long as `matlab_utils/` is on the path during the
build — no need to list each function individually. Requires the Optimization
Toolbox (for the "Run Optimization" button's `fmincon` call).
