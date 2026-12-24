<#
.SYNOPSIS
  Audits how much upstream LOVR code Vela has modified.

.DESCRIPTION
  Diffs the current branch against its merge-base with the pure mirror branch (lovr-upstream),
  excluding Vela-owned paths. Everything listed is an upstream "seam" that has to survive future
  LOVR merges, so this list should stay tiny and documented in vela/docs/UPSTREAM_SEAMS.md.

.EXAMPLE
  .\vela\tools\check-upstream-diff.ps1
  .\vela\tools\check-upstream-diff.ps1 -Strict   # exit 1 when over the limits (for CI)
#>
param(
  [string]$Base = 'lovr-upstream',
  [string]$Head = 'HEAD',
  [int]$MaxFiles = 3,
  [int]$MaxLines = 20,
  [switch]$Strict,
  [switch]$IncludeWorkingTree
)

$ErrorActionPreference = 'Stop'

# Vela-owned paths that never collide with upstream LOVR
$velaOwned = @(
  ':(exclude)vela',
  ':(exclude)CMakePresets.json',
  ':(exclude).github/README.md',
  ':(exclude,glob).github/workflows/vela-*.yml'
)

$root = (& git rev-parse --show-toplevel)
Push-Location $root
try {
  $mergeBase = (& git merge-base $Base $Head)
  if ($LASTEXITCODE -ne 0 -or -not $mergeBase) { throw "Could not find a merge-base between $Base and $Head" }

  $range = @($mergeBase)
  if (-not $IncludeWorkingTree) { $range += $Head }
  $numstat = @(& git diff --numstat @range -- . @velaOwned)

  $files = @()
  foreach ($line in $numstat) {
    if ($line -match '^(\S+)\s+(\S+)\s+(.+)$') {
      $added = if ($Matches[1] -eq '-') { 0 } else { [int]$Matches[1] }
      $removed = if ($Matches[2] -eq '-') { 0 } else { [int]$Matches[2] }
      $files += [pscustomobject]@{ Path = $Matches[3]; Added = $added; Removed = $removed }
    }
  }

  $baseShort = (& git rev-parse --short=8 $mergeBase)
  Write-Host "[vela] Upstream seam audit: $Head vs LOVR $baseShort ($Base)"
  if ($files.Count -eq 0) {
    Write-Host '[vela] No upstream files modified.'
    return
  }

  $files | Format-Table -AutoSize | Out-String | Write-Host
  $totalLines = ($files | Measure-Object -Property Added -Sum).Sum + ($files | Measure-Object -Property Removed -Sum).Sum
  Write-Host ("[vela] {0} upstream file(s), {1} changed line(s) (limits: {2} files, {3} lines)" -f $files.Count, $totalLines, $MaxFiles, $MaxLines)

  $submodules = @(& git diff @range --submodule=short -- deps plugins | Select-String '^diff --git')
  if ($submodules.Count -gt 0) {
    Write-Host '[vela] WARNING: submodule pointers under deps/ or plugins/ differ from upstream. Never edit upstream submodules directly.' -ForegroundColor Yellow
  }

  if ($files.Count -gt $MaxFiles -or $totalLines -gt $MaxLines) {
    Write-Host '[vela] Upstream footprint is over the limit. Move code into vela/ or document the seam in vela/docs/UPSTREAM_SEAMS.md.' -ForegroundColor Yellow
    if ($Strict) { exit 1 }
  }
} finally {
  Pop-Location
}
