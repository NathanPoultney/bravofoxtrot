# Builds the desktop (Windows) version of #bravofoxtrot and runs it.
param([switch]$Release, [switch]$NoRun, [string[]]$Define = @())
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$odin = Join-Path $root 'tools\odin\odin.exe'
$out = Join-Path $root 'build\desktop'
New-Item -ItemType Directory -Force $out | Out-Null

$flags = @('-collection:slate=' + (Join-Path $root 'slate\src'))
foreach ($d in $Define) { $flags += "-define:$d" }
if ($Release) { $flags += '-o:speed'; $flags += '-subsystem:windows' } else { $flags += '-debug' }

& $odin build (Join-Path $root 'game') "-out:$out\bravofoxtrot.exe" @flags
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Copy-Item (Join-Path $root 'tools\odin\vendor\lua\5.5\windows\lua55.dll') $out -Force
if (Test-Path "$out\content") { Remove-Item "$out\content" -Recurse -Force }
Copy-Item (Join-Path $root 'game\content') "$out\content" -Recurse
Write-Host "Built $out\bravofoxtrot.exe"

if (-not $NoRun) { Push-Location $out; try { & .\bravofoxtrot.exe } finally { Pop-Location } }
