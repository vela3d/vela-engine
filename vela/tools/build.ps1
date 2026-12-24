<#
.SYNOPSIS
  Configures and builds Vela Engine with a CMake preset, entering the Visual Studio
  developer environment automatically when cl/cmake/ninja are not already on PATH.

.EXAMPLE
  .\vela\tools\build.ps1                       # windows-release (nightly)
  .\vela\tools\build.ps1 -Preset windows-debug
  .\vela\tools\build.ps1 -Preset windows-stable -Clean
#>
param(
  [ValidateSet('windows-debug', 'windows-release', 'windows-stable')]
  [string]$Preset = 'windows-release',
  [switch]$Clean,
  [switch]$ConfigureOnly
)

$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')

function Enter-VelaDevShell {
  if ((Get-Command cl -ErrorAction SilentlyContinue) -and (Get-Command cmake -ErrorAction SilentlyContinue) -and (Get-Command ninja -ErrorAction SilentlyContinue)) {
    return
  }
  $vs = $null
  $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
  if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath | Select-Object -First 1
  }
  if (-not $vs) {
    # Fallback: scan the standard install locations (vswhere can miss instances in restricted environments)
    $vs = Get-ChildItem "$env:ProgramFiles\Microsoft Visual Studio", "${env:ProgramFiles(x86)}\Microsoft Visual Studio" -Directory -ErrorAction SilentlyContinue |
      Get-ChildItem -Directory -ErrorAction SilentlyContinue |
      Where-Object { (Test-Path (Join-Path $_.FullName 'VC\Tools\MSVC')) -and (Test-Path (Join-Path $_.FullName 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll')) } |
      Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
  }
  if (-not $vs) { throw 'No Visual Studio installation with the C++ x64 toolset was found. Install the "Desktop development with C++" workload.' }
  # Import the environment produced by VsDevCmd.bat (works without COM / Enter-VsDevShell)
  $devCmd = Join-Path $vs 'Common7\Tools\VsDevCmd.bat'
  if (-not (Test-Path $devCmd)) { throw "VsDevCmd.bat not found in $vs" }
  $envDump = & cmd.exe /s /c "`"$devCmd`" -arch=x64 -host_arch=x64 -no_logo && set"
  if ($LASTEXITCODE -ne 0) { throw "VsDevCmd.bat failed ($LASTEXITCODE)" }
  foreach ($line in $envDump) {
    if ($line -match '^([^=]+)=(.*)$') { Set-Item -Path "env:$($Matches[1])" -Value $Matches[2] }
  }
  if (-not (Get-Command cl -ErrorAction SilentlyContinue)) { throw 'cl.exe is still not available after loading VsDevCmd.bat' }
  Write-Host "[vela] Loaded Visual Studio developer environment ($vs)"
}

Enter-VelaDevShell

Push-Location $root
try {
  if ($Clean -and (Test-Path "build\$Preset")) {
    Write-Host "[vela] Removing build\$Preset"
    Remove-Item -Recurse -Force "build\$Preset"
  }

  cmake --preset $Preset
  if ($LASTEXITCODE -ne 0) { throw "CMake configure failed ($LASTEXITCODE)" }

  if (-not $ConfigureOnly) {
    cmake --build --preset $Preset
    if ($LASTEXITCODE -ne 0) { throw "Build failed ($LASTEXITCODE)" }
    Write-Host "[vela] Built build\$Preset\vela-engine.exe"
  }
} finally {
  Pop-Location
}
