@echo off
REM Launcher for OptimizerApp.exe. It needs the MATLAB Runtime R2026a (version 26.1).
REM
REM The MATLAB Runtime installer adds its runtime\win64 folder to PATH, so on a
REM machine with the Runtime installed this launcher only starts the exe. If the
REM exe reports "Could not find version 26.1 of the MATLAB Runtime", set
REM MATLAB_RUNTIME_DIR below to that installation's runtime\win64 folder.

set "MATLAB_RUNTIME_DIR="

if not "%MATLAB_RUNTIME_DIR%"=="" (
    set "PATH=%MATLAB_RUNTIME_DIR%;%PATH%"
) else if exist "C:\Program Files\MATLAB\MATLAB Runtime\R2026a\runtime\win64" (
    set "PATH=C:\Program Files\MATLAB\MATLAB Runtime\R2026a\runtime\win64;%PATH%"
) else if exist "D:\MATLAB\runtime\win64" (
    REM Build machine: full MATLAB R2026a, whose runtime DLLs live here.
    set "PATH=D:\MATLAB\runtime\win64;%PATH%"
)

start "" "%~dp0OptimizerApp.exe"
