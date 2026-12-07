# Builds the desktop (Windows) version of a #bravofoxtrot game and runs it.
#   -Game game (default)  Don't Quote Me On That -> build/desktop
#   -Game survivors       Bloom Survivors       -> build/desktop-survivors
param([switch]$Release, [switch]$NoRun, [string[]]$Define = @(), [ValidateSet('game', 'survivors')][string]$Game = 'game')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$odin = Join-Path $root 'tools\odin\odin.exe'
$out = if ($Game -eq 'game') { Join-Path $root 'build\desktop' } else { Join-Path $root "build\desktop-$Game" }
$exe = if ($Game -eq 'game') { 'bravofoxtrot.exe' } else { 'bloomsurvivors.exe' }
New-Item -ItemType Directory -Force $out | Out-Null

$flags = @('-collection:slate=' + (Join-Path $root 'slate\src'))
foreach ($d in $Define) { $flags += "-define:$d" }
if ($Release) { $flags += '-o:speed'; $flags += '-subsystem:windows' } else { $flags += '-debug' }

& $odin build (Join-Path $root $Game) "-out:$out\$exe" @flags
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Copy-Item (Join-Path $root 'tools\odin\vendor\lua\5.5\windows\lua55.dll') $out -Force
if (Test-Path "$out\content") { Remove-Item "$out\content" -Recurse -Force }
Copy-Item (Join-Path $root "$Game\content") "$out\content" -Recurse
Write-Host "Built $out\$exe"

if (-not $NoRun) { Push-Location $out; try { & ".\$exe" } finally { Pop-Location } }
