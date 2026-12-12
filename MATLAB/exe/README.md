# OptimizerApp (standalone executable)

Standalone build of `MATLAB/scripts/optimizer_app.m` (the interactive manual
weight tuner), produced with MATLAB Compiler (`mcc`). Bundles all of
`MATLAB/matlab_utils/`, the default `matlab_config.yaml`, and three element-pattern folders:
`data/irregular_4_on_beast/` (the customer's 11-element array with its `.s11p`, the default),
`data/WiFi_array_2_on_beast/` (the customer's 23-element array with its `.s23p`) and
`data/Dipole/` (a single dipole without S-parameters). It runs without a MATLAB license —
only the MATLAB Runtime is needed.

## Running it

The exe needs the **MATLAB Runtime R2026a** (version 26.1 exactly), free from
https://www.mathworks.com/products/compiler/matlab-runtime.html. Start it with
**`Run_OptimizerApp.bat`**. The launcher puts the Runtime's `runtime\win64` folder on `PATH`,
looking in this order:

1. `MATLAB_RUNTIME_DIR`, if you set it at the top of the `.bat` file;
2. the Runtime's default install folder,
   `C:\Program Files\MATLAB\MATLAB Runtime\R2026a\runtime\win64`;
3. `D:\MATLAB\runtime\win64`, the full MATLAB R2026a on the build machine.

If none of these exists, the `PATH` stays as it is. The Runtime installer adds its own folder
to `PATH`, so the exe usually starts anyway. If it reports
`Could not find version 26.1 of the MATLAB Runtime`, set `MATLAB_RUNTIME_DIR` in the `.bat`
file.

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
    '-r', 'MATLAB/assets/optimizer_app_icon.ico', ...
    '-a', 'MATLAB/scripts/matlab_config.yaml', ...
    '-a', 'MATLAB/assets/optimizer_app_icon.png', ...
    '-a', 'data/irregular_4_on_beast', ...
    '-a', 'data/WiFi_array_2_on_beast', ...
    '-a', 'data/Dipole');
```

`mcc` auto-detects all `.m` dependencies (including the `ManualWeightsTuner`
class) via the call graph as long as `matlab_utils/` is on the path during the
build — no need to list each function individually. Requires the Optimization
Toolbox (for the "Run Optimization" button's `fmincon` call).

`-r` embeds the icon in the exe file; the `.png` is the window icon, set by
`apply_app_icon.m` (R2020b and newer). Both are drawn by `MATLAB/assets/make_icon.ps1`.
