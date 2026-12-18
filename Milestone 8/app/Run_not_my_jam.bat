@echo off
REM Launcher for not_my_jam.exe. It needs the MATLAB Runtime R2026a (version 26.1) with its
REM Parallel Computing Toolbox add-on (RUNTIME.md).
REM
REM It opens the shipped configuration, ..\source\bench_config.yaml; Load config in the app
REM opens another. The Runtime installer adds its runtime\win64 folder to PATH, so on a machine
REM with the Runtime installed this launcher only starts the exe. If the exe reports
REM "Could not find version 26.1 of the MATLAB Runtime", set MATLAB_RUNTIME_DIR below to that
REM installation's runtime\win64 folder.

set "MATLAB_RUNTIME_DIR="

if not "%MATLAB_RUNTIME_DIR%"=="" (
    set "PATH=%MATLAB_RUNTIME_DIR%;%PATH%"
) else if exist "C:\Program Files\MATLAB\MATLAB Runtime\R2026a\runtime\win64" (
    set "PATH=C:\Program Files\MATLAB\MATLAB Runtime\R2026a\runtime\win64;%PATH%"
) else if exist "D:\MATLAB\runtime\win64" (
    REM Build machine: full MATLAB R2026a, whose runtime DLLs live here.
    set "PATH=D:\MATLAB\runtime\win64;%PATH%"
)

REM The package folder: the app finds its documentation and examples there.
set "NOT_MY_JAM_HOME=%~dp0.."

start "" "%~dp0not_my_jam.exe" "%~dp0..\source\bench_config.yaml"
