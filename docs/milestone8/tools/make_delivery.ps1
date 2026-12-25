# Builds the Milestone 8 delivery (not_my_jam): the package folder "Milestone 8" with the example
# arrays copied beside their configurations, as dist\not_my_jam_<yyyy-MM-dd>\ and a .zip of it.
#
#   powershell -ExecutionPolicy Bypass -File docs\milestone8\tools\make_delivery.ps1
#   powershell -ExecutionPolicy Bypass -File docs\milestone8\tools\make_delivery.ps1 -Draft C:\temp\draft
#
# -Draft builds a trial package in the folder given, with no zip and without the commit check,
# to test the package before committing.
#
# Before it: rebuild the pages (python -I docs\milestone8\tools\build_docs.py) and the exe
# (docs\milestone8\tools\build_app.m). The script refuses to package when a source file is newer
# than the exe, or when a shipped file has uncommitted changes, so the exe, the source and the
# repository always match.

param([string]$Draft = '')
$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$package = Join-Path $repo 'Milestone 8'
$name = 'not_my_jam_' + (Get-Date -Format 'yyyy-MM-dd')
if ($Draft) {
    $out = Join-Path $Draft $name
} else {
    $out = Join-Path $repo "dist\$name"
}
$zip  = "$out.zip"

# The example arrays: repository folder -> folder name in examples\
$examples = [ordered]@{
    'data\irregular_array_4'             = 'irregular_array_4'
    'data\Sparse_sweep'                  = 'irregular_array_4_sweep'
    'data\patchs_with_monopoles'         = 'patchs_with_monopoles'
    'data\patchs_with_monopoles_sweep'   = 'patchs_with_monopoles_sweep'
    'data\synthetic_dipole_line_8'       = 'synthetic_dipole_line_8'      # made by make_ideal_arrays.m
    'data\synthetic_dipole_ring_8'       = 'synthetic_dipole_ring_8'
    'data\synthetic_patch_4x4'           = 'synthetic_patch_4x4'
}
# Every page that has a source, so a new page ships without a change here
$pages = @(Get-ChildItem (Join-Path $PSScriptRoot '..\pages') -File -Filter '*.md' | ForEach-Object { $_.BaseName })
# Every page's search box reads the .js; the app's Help > Search reads the .json
$search = @('search_index.js', 'search_index.json')

if ((Test-Path $out) -or (Test-Path $zip)) {
    throw "$out or its .zip already exists. Delete it first."
}

# ── Everything that ships must exist ───────────────────────────────────
$exe = Join-Path $package 'app\not_my_jam.exe'
$required = @($exe, (Join-Path $package 'app\Run_not_my_jam.bat'), (Join-Path $package 'app\RUNTIME.md'),
              (Join-Path $package 'README.md'), (Join-Path $package 'source\bench_config.yaml'),
              (Join-Path $package 'docs\figures\make_figures.m')) +
            @($pages | ForEach-Object { Join-Path $package "docs\$_.html"; Join-Path $package "docs\$_.pdf" }) +
            @($search | ForEach-Object { Join-Path $package "docs\$_" }) +
            @($examples.Keys | ForEach-Object { Join-Path $repo $_ })
$missing = @($required | Where-Object { -not (Test-Path $_) })
if ($missing.Count -gt 0) {
    throw ("Missing:`n  " + ($missing -join "`n  "))
}

# ── The exe must be newer than every source file ───────────────────────
$built = (Get-Item $exe).LastWriteTime
$newer = @(Get-ChildItem (Join-Path $package 'source') -Recurse -File -Filter '*.m' |
           Where-Object { $_.LastWriteTime -gt $built })
if ($newer.Count -gt 0) {
    throw ("These files changed after the exe was built; rebuild it first:`n  " +
           (($newer | ForEach-Object { $_.FullName }) -join "`n  "))
}

# ── No uncommitted changes in what ships ───────────────────────────────
if (-not $Draft) {
Push-Location $repo
try {
    $dirty = @(git status --porcelain --untracked-files=all -- 'Milestone 8' ($examples.Keys))
} finally { Pop-Location }
$dirty = @($dirty | Where-Object { $_ -notmatch 'Milestone 8/source/build/' -and $_ -notmatch '\.asv$' })
if ($dirty.Count -gt 0) {
    throw ("Commit these first, so the delivery matches the repository:`n  " + ($dirty -join "`n  "))
}
}

# ── Copy ───────────────────────────────────────────────────────────────
New-Item -ItemType Directory -Path $out | Out-Null
Copy-Item (Join-Path $package 'README.md') $out
New-Item -ItemType Directory -Path (Join-Path $out 'app') | Out-Null
foreach ($f in @('not_my_jam.exe', 'Run_not_my_jam.bat', 'RUNTIME.md')) {
    Copy-Item (Join-Path $package "app\$f") (Join-Path $out "app\$f")
}
New-Item -ItemType Directory -Path (Join-Path $out 'docs\figures') | Out-Null
foreach ($p in $pages) {
    Copy-Item (Join-Path $package "docs\$p.html") (Join-Path $out 'docs')
    Copy-Item (Join-Path $package "docs\$p.pdf") (Join-Path $out 'docs')
}
foreach ($f in $search) {
    Copy-Item (Join-Path $package "docs\$f") (Join-Path $out 'docs')
}
Copy-Item (Join-Path $package 'docs\figures\*') (Join-Path $out 'docs\figures')
# The source, without build output, results or editor backups
$source = Join-Path $package 'source'
Get-ChildItem $source -Recurse -File |
    Where-Object { $_.FullName -notmatch '\\source\\(build|results)\\' -and $_.Extension -ne '.asv' } |
    ForEach-Object {
        $target = Join-Path (Join-Path $out 'source') $_.FullName.Substring($source.Length + 1)
        New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
        Copy-Item $_.FullName $target
    }
New-Item -ItemType Directory -Path (Join-Path $out 'examples') | Out-Null
Copy-Item (Join-Path $package 'examples\*.yaml') (Join-Path $out 'examples')
foreach ($k in $examples.Keys) {
    Copy-Item (Join-Path $repo $k) (Join-Path $out "examples\$($examples[$k])") -Recurse
}

# ── Zip ────────────────────────────────────────────────────────────────
if ($Draft) {
    Write-Output "Draft package (not zipped, not checked against the repository): $out"
    return
}
Compress-Archive -Path $out -DestinationPath $zip
$size = (Get-Item $zip).Length / 1MB
Write-Output ("Delivery: {0}`nZip:      {1} ({2:N0} MB)" -f $out, $zip, $size)
