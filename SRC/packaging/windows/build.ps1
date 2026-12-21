<#
The Windows download (x86-64), offline and reproducible, from the repository root:
  powershell -NoProfile -ExecutionPolicy Bypass -File SRC\packaging\windows\build.ps1 -Deps <dir> -Out <dir>
-Deps holds the files veriapps-build.toml lists for this platform (VeriLib checks their hashes
first): Lean for Windows, and an embedded Python that packs the zip. Nothing is installed:
everything is unpacked in -Work, which is emptied first. Needs SOURCE_DATE_EPOCH.
#>
param(
    [Parameter(Mandatory = $true)] [string] $Deps,
    [Parameter(Mandatory = $true)] [string] $Out,
    [string] $Work = 'C:\idf'   # short and fixed: Windows paths stop at 260 characters
)
$ErrorActionPreference = 'Stop'
if (-not $env:SOURCE_DATE_EPOCH) { throw 'SOURCE_DATE_EPOCH must be set' }
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$Deps = (Resolve-Path $Deps).Path
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
$App = 'baif-verify-lean'
$Output = "$App-windows-x86_64.zip"
$Tar = "$env:SystemRoot\System32\tar.exe"
$Utf8 = New-Object System.Text.UTF8Encoding $false

# Run a program; only its exit status counts (Windows PowerShell makes any stderr line an error).
function Run([string] $Exe) {
    $ErrorActionPreference = 'Continue'
    & $Exe @args 2>&1 | ForEach-Object { "$_" } | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$Exe $($args): exit $LASTEXITCODE" }
}
function Dep([string] $Pattern) {
    $hit = @(Get-ChildItem -LiteralPath $Deps | Where-Object { $_.Name -like $Pattern })
    if ($hit.Count -ne 1) { throw "expected one $Pattern in $Deps, found $($hit.Count)" }
    $hit[0].FullName
}
function New-Dir([string] $Path) { New-Item -ItemType Directory -Force $Path | Out-Null; $Path }
function Clear-Work { if (Test-Path $Work) { & $env:ComSpec /c rd /s /q "\\?\$Work" } }

Clear-Work
if (Test-Path $Work) { throw "cannot empty $Work" }
$null = New-Dir $Work

# The tools: Lean (its own clang links the program) and Python for packing.
$Lean = New-Dir "$Work\lean"
Run $Tar -xf (Dep 'lean-*-windows.zip') -C $Lean --strip-components=1
$Python = New-Dir "$Work\python"
Run $Tar -xf (Dep 'python-*-embed-amd64.zip') -C $Python
$want = (Get-Content -Raw "$Root\SRC\LEAN\lean-toolchain").Trim() -replace '.*:v', ''
$have = & "$Lean\bin\lean.exe" --version
if ($have -notmatch "version $([regex]::Escape($want)),") { throw "Lean is not $want`: $have" }

# Nothing else from the machine: the toolchain and Windows itself (curl.exe is Windows' own).
$env:PATH = "$Lean\bin;$Python;$env:SystemRoot\System32;$env:SystemRoot"
$env:TZ = 'UTC'; $env:LC_ALL = 'C'; $env:LAKE_ARTIFACT_CACHE = 'false'
foreach ($v in 'CC', 'CFLAGS', 'CPATH', 'C_INCLUDE_PATH', 'LEAN_PATH', 'LEAN_SYSROOT', 'LEAN_CC') {
    Remove-Item "env:$v" -ErrorAction SilentlyContinue
}

# As on Linux: a fresh directory with the executable target and its implementation library
# only, without the proof-only Mathlib requirement, checked by the guard before Lake runs.
$Src = New-Dir "$Work\src"
Copy-Item -Recurse "$Root\SRC\LEAN\CODE" "$Src\CODE"
Copy-Item "$Root\SRC\LEAN\lean-toolchain" $Src
$blocks = ((Get-Content -Raw "$Root\SRC\LEAN\lakefile.toml") -replace "`r`n", "`n").Trim() -split "`n`n+"
$keep = @($blocks[0] -replace '\ndefaultTargets = .*', '')
$keep += $blocks | Where-Object { $_ -match '^\[\[lean_lib\]\]\nname = "CODE"' -or $_ -match '^\[\[lean_exe\]\]' }
$staged = ($keep -join "`n`n") + "`n`n"
if ($staged -notmatch 'name = "CODE"' -or $staged -match 'mathlib') { throw 'unexpected staged lakefile' }
[IO.File]::WriteAllText("$Src\lakefile.toml", $staged, $Utf8)
$env:CHECKER_STAGE = $Src
Run lean "$Root\SRC\packaging\linux\Guard.lean"
Remove-Item env:CHECKER_STAGE
Set-Location $Src
Run lake --no-cache build $App

# Lake links Lean's runtime, libuv and GNU MP statically; the rest is Windows' own.
$Dist = New-Dir "$Work\dist\$App"
$null = New-Dir "$Dist\notices"
Copy-Item ".lake\build\bin\$App.exe" $Dist
Run "$Dist\$App.exe" --help
Run "$Dist\$App.exe" --version
Copy-Item "$Root\LICENSE", "$Root\SRC\THIRD_PARTY_NOTICES.md" $Dist
$readme = [IO.File]::ReadAllText("$Root\README.md") -replace "`r`n", "`n"
$readme = $readme -replace '\(SRC/THIRD_PARTY_NOTICES\.md\)', '(THIRD_PARTY_NOTICES.md)'
$readme = $readme -replace '\[([^\]]+)\]\((SRC/[^)]+)\)', '$1 (`$2`)'
[IO.File]::WriteAllText("$Dist\README.md", $readme, $Utf8)
Copy-Item "$Root\SRC\notices\*" "$Dist\notices"
Copy-Item "$Root\SRC\LEAN\PROOF\CheckerProofs\Fips202\LICENSE.txt" "$Dist\notices\SymCrypt-MIT.txt"
# A checkout may have turned LF into CRLF: ship the text files with LF, as on Linux and macOS.
Get-ChildItem -Recurse -File $Dist | Where-Object { $_.Extension -ne '.exe' } | ForEach-Object {
    $t = [IO.File]::ReadAllText($_.FullName) -replace "`r`n", "`n"
    [IO.File]::WriteAllText($_.FullName, $t, $Utf8)
}
Run python -X utf8 "$Root\SRC\packaging\pack_zip.py" $Dist "$Out\$Output"

Set-Location $env:SystemRoot
(Get-FileHash -Algorithm SHA256 "$Out\$Output").Hash.ToLower() + "  $Output"
Clear-Work
