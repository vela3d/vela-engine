<#
.SYNOPSIS
  Packages a built Vela Engine into a distributable zip with SHA256 checksums.

.EXAMPLE
  .\vela\tools\package.ps1 -BuildDir build\windows-release
#>
param(
  [string]$BuildDir = 'build\windows-release',
  [string]$OutDir = 'vela\dist'
)

$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
Push-Location $root
try {
  $manifestPath = Join-Path $BuildDir 'vela.build.json'
  $exe = Join-Path $BuildDir 'vela-engine.exe'
  if (-not (Test-Path $exe)) { throw "$exe not found. Build first (vela\tools\build.ps1)." }
  if (-not (Test-Path $manifestPath)) { throw "$manifestPath not found." }

  $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
  $name = "vela-engine-$($manifest.engineVersion)-$($manifest.platform)"

  New-Item -ItemType Directory -Force $OutDir | Out-Null
  $stage = Join-Path $OutDir $name
  if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
  New-Item -ItemType Directory -Force $stage | Out-Null

  Copy-Item $exe, $manifestPath $stage
  Get-ChildItem $BuildDir -Filter *.dll -File | Copy-Item -Destination $stage
  Copy-Item LICENSE (Join-Path $stage 'LICENSE-LOVR.txt')

  $zip = Join-Path $OutDir "$name.zip"
  if (Test-Path $zip) { Remove-Item -Force $zip }
  Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
  Copy-Item $manifestPath (Join-Path $OutDir 'vela.build.json') -Force

  $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
  "$hash  $name.zip" | Set-Content -Encoding ascii (Join-Path $OutDir "$name.zip.sha256")

  Write-Host "[vela] Packaged $zip"
  Write-Host "[vela] SHA256 $hash"
  return [pscustomobject]@{ Zip = (Resolve-Path $zip).Path; Version = $manifest.engineVersion; Name = $name }
} finally {
  Pop-Location
}
