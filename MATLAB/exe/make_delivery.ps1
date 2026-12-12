# Builds the customer delivery of the Manual Pattern Tuner: the exe, its source and data,
# and the user documentation, as dist\OptimizerApp_<yyyy-MM-dd>\ and a .zip of it.
#
#   powershell -ExecutionPolicy Bypass -File MATLAB\exe\make_delivery.ps1
#
# Rebuild the exe first (MATLAB\exe\README.md). The script refuses to package when a shipped
# source file is newer than the exe or has uncommitted changes, so the exe and the source
# always match each other and the repository.

$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$name = 'OptimizerApp_' + (Get-Date -Format 'yyyy-MM-dd')
$out  = Join-Path $repo "dist\$name"
$zip  = "$out.zip"

$sourceDirs  = @('MATLAB\matlab_utils', 'MATLAB\assets', 'data\irregular_4_on_beast', 'data\WiFi_array_2_on_beast', 'data\Dipole')
$sourceFiles = @('MATLAB\scripts\optimizer_app.m', 'MATLAB\scripts\matlab_config.yaml')
$appFiles    = @('OptimizerApp.exe', 'Run_OptimizerApp.bat', 'README.md')
$docFiles    = @('docs\Optimizer\scan_parameters_equations.pdf', 'docs\Optimizer\scan_parameters_equations.md')

if ((Test-Path $out) -or (Test-Path $zip)) {
    throw "$out or its .zip already exists. Delete it first."
}

# ── The exe must be newer than every shipped source file ───────────────
$exe = Get-Item (Join-Path $repo 'MATLAB\exe\OptimizerApp.exe')
$code = @(Get-ChildItem (Join-Path $repo 'MATLAB\matlab_utils') -Recurse -File) +
        @($sourceFiles | ForEach-Object { Get-Item (Join-Path $repo $_) })
$newer = @($code | Where-Object { $_.LastWriteTime -gt $exe.LastWriteTime })
if ($newer.Count -gt 0) {
    throw ("These files changed after the exe was built; rebuild it first:`n  " +
           (($newer | ForEach-Object { $_.FullName }) -join "`n  "))
}

# ── No uncommitted changes in shipped tracked files ────────────────────
Push-Location $repo
try {
    $dirty = @(git status --porcelain --untracked-files=no -- ($sourceDirs + $sourceFiles + $docFiles +
               ($appFiles | ForEach-Object { "MATLAB\exe\$_" })))
} finally { Pop-Location }
if ($dirty.Count -gt 0) {
    throw ("Commit these first, so the delivery matches the repository:`n  " + ($dirty -join "`n  "))
}

# ── Copy ───────────────────────────────────────────────────────────────
New-Item -ItemType Directory -Path (Join-Path $out 'app') | Out-Null
foreach ($f in $appFiles) {
    Copy-Item (Join-Path $repo "MATLAB\exe\$f") (Join-Path $out "app\$f")
}
foreach ($d in $sourceDirs) {
    $target = Join-Path $out "source\$d"
    New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
    Copy-Item (Join-Path $repo $d) $target -Recurse
}
foreach ($f in $sourceFiles) {
    $target = Join-Path $out "source\$f"
    New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
    Copy-Item (Join-Path $repo $f) $target
}
foreach ($f in $docFiles) {
    Copy-Item (Join-Path $repo $f) $out
}
Copy-Item (Join-Path $repo 'MATLAB\exe\DELIVERY_README.md') (Join-Path $out 'README.md')

# ── USER_GUIDE.md: the tuner sections of docs\HOW_TO_USE.md ────────────
$lines = Get-Content (Join-Path $repo 'docs\HOW_TO_USE.md') -Encoding UTF8
function Find-Line([string]$pattern) {
    $i = 0
    foreach ($l in $lines) { if ($l -match $pattern) { return $i }; $i++ }
    throw "docs\HOW_TO_USE.md: no line matches '$pattern'; update make_delivery.ps1."
}
$panelsStart  = Find-Line '^### GUI panels'
$panelsEnd    = Find-Line '^### Worked example: inspect optimized weights'
$featureStart = Find-Line '^## 2a\. MATLAB tuner'
$featureEnd   = Find-Line '^## 3\. '
$features = $lines[($featureStart + 1)..($featureEnd - 1)]
while ($features[-1] -match '^\s*(---)?\s*$') { $features = $features[0..($features.Count - 2)] }
$guide = @('# Manual Pattern Tuner: user guide', '',
           'Start the application with `app/Run_OptimizerApp.bat`, or from source with `optimizer_app`',
           '(see README.md).', '',
           '## The main window', '') +
         $lines[($panelsStart + 1)..($panelsEnd - 1)] +
         @('## Further features') + $features
$guide = $guide -replace '`docs/Optimizer/scan_parameters_equations\.md`\s*$', '`scan_parameters_equations.pdf`' `
                -replace '^\(also as `\.html` / `\.pdf`\)\.', '(also as `.md`).' `
                -replace 'produced by `run_optimization\.py`', 'from an earlier run (the Optimization tab saves one in its results folder)'
# [UTF-8 without BOM, so the file reads cleanly everywhere]
[System.IO.File]::WriteAllLines((Join-Path $out 'USER_GUIDE.md'), [string[]]$guide, (New-Object System.Text.UTF8Encoding $false))

# ── Zip ────────────────────────────────────────────────────────────────
Compress-Archive -Path $out -DestinationPath $zip
$size = (Get-Item $zip).Length / 1MB
Write-Output ("Delivery: {0}`nZip:      {1} ({2:N0} MB)" -f $out, $zip, $size)
