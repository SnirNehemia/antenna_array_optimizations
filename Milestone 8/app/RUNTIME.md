# not_my_jam.exe: the MATLAB Runtime it needs

`not_my_jam.exe` is the bench's window compiled with MATLAB Compiler. It runs without a MATLAB
licence, on the free **MATLAB Runtime R2026a** (version 26.1 exactly), Windows 64-bit:
https://www.mathworks.com/products/compiler/matlab-runtime.html

## The Runtime's parts

The exe runs its simulations on a pool of workers, so the Runtime must include the
**Parallel Computing Toolbox add-on**. The products the exe declares
(`requiredMCRProducts.txt` of the build) are:

| Product | Number |
|---|---|
| MATLAB Runtime: Base | 35010 |
| MATLAB Runtime: Graphics, Extended and Standard add-ons | 35000, 35002, 35003 |
| Parallel Computing Toolbox add-on | 35180 |

The full Runtime installer includes them all. If your Runtime was installed with selected
products only, add the Parallel Computing Toolbox add-on.

## Starting

Double-click `Run_not_my_jam.bat`. It opens `..\source\bench_config.yaml`, which names the
example array in `..\examples`; keep the package's folders together. If the exe reports
`Could not find version 26.1 of the MATLAB Runtime`, set `MATLAB_RUNTIME_DIR` at the top of the
`.bat` file to the Runtime's `runtime\win64` folder.

The first run that uses workers starts the pool, once per session; that takes 20 seconds or
more.
Set `sweep.workers: 0` in the configuration (or in the Sweep tab) to run without a pool.

## Checking the installation

From a command prompt in this folder (with the Runtime on `PATH`, as the `.bat` file sets it):

```
not_my_jam.exe ..\source\bench_config.yaml check C:\temp\not_my_jam_check
```

The app opens its window, runs the geometry check, the loading calculator, a single run (then
again on a pool of workers) played back by its packet player, the spectrograms and the views of the weights, a preview sweep
and a coarse jammer map (a 30° grid), saves a log, `check.log`, in the folder given, and closes. The log ends with `CHECK PASSED`, or `CHECK FAILED` and the reason.
It takes a few minutes, most of it starting the Runtime and the pool.

With `pictures` added at the end of the command, it also saves a picture of each tab in that folder.
The check does not need them. They take up to 8 GB of free memory: with less, the log says how many
were saved, and the check still passes when every step did.

## How it was built

With MATLAB R2026a, MATLAB Compiler and the Parallel Computing Toolbox, from the package's
`source` folder:

```matlab
addpath(genpath(pwd));
mkdir('build');
mcc('-m', 'not_my_jam.m', '-o', 'not_my_jam', '-d', 'build');
copyfile('build/not_my_jam.exe', '../app');
```

`mcc` finds every function the app calls through its call graph. Nothing else is compiled in:
the configurations and the arrays are read from the package's folders at run time.
