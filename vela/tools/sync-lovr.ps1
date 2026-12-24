<#
.SYNOPSIS
  Pulls the latest upstream LOVR (bjornbytes/lovr, branch dev) into Vela.

.DESCRIPTION
  1. Fetches the 'upstream' remote.
  2. Fast-forwards the pure mirror branch 'lovr-upstream' to upstream/dev (never conflicts,
     because nobody commits to lovr-upstream).
  3. Merges 'lovr-upstream' into the target branch (default: nightly) with a commit titled
     "upstream: merge LOVR <sha>" so release notes can pick it up.
  4. Syncs submodules and runs the upstream diff audit.

.EXAMPLE
  .\vela\tools\sync-lovr.ps1 -CheckOnly   # just show what is new upstream
  .\vela\tools\sync-lovr.ps1              # sync into nightly
#>
param(
  [switch]$CheckOnly,
  [string]$Target = 'nightly',
  [string]$Mirror = 'lovr-upstream',
  [string]$UpstreamRef = 'upstream/dev'
)

$ErrorActionPreference = 'Stop'

function Invoke-Git {
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & git @args 2>&1
    $code = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $prev
  }
  if ($code -ne 0) { throw "git $($args -join ' ') failed:`n$($output -join "`n")" }
  return $output
}

$root = (Invoke-Git rev-parse --show-toplevel | Select-Object -First 1)
Push-Location $root
try {
  $remotes = Invoke-Git remote
  if ($remotes -notcontains 'upstream') {
    Write-Host '[vela] Adding upstream remote https://github.com/bjornbytes/lovr.git'
    Invoke-Git remote add upstream https://github.com/bjornbytes/lovr.git | Out-Null
  }

  Write-Host "[vela] Fetching upstream..."
  Invoke-Git fetch upstream --tags --no-recurse-submodules | Out-Null

  $incoming = @(Invoke-Git log --oneline "$Mirror..$UpstreamRef")
  $unmerged = @(Invoke-Git log --oneline "$Target..$UpstreamRef" --first-parent)
  Write-Host ("[vela] {0} new upstream commit(s) not yet in {1}:" -f $incoming.Count, $Mirror)
  $incoming | Select-Object -First 30 | ForEach-Object { Write-Host "  $_" }
  Write-Host ("[vela] {0} upstream commit(s) not yet merged into {1}" -f $unmerged.Count, $Target)

  if ($CheckOnly) { return }

  if (Invoke-Git status --porcelain) { throw 'Working tree is not clean. Commit or stash your changes first.' }
  if ($incoming.Count -eq 0 -and $unmerged.Count -eq 0) {
    Write-Host '[vela] Already up to date.'
    return
  }

  $original = (Invoke-Git branch --show-current | Select-Object -First 1)

  Invoke-Git checkout $Mirror | Out-Null
  Invoke-Git merge --ff-only $UpstreamRef | Out-Null
  $sha = (Invoke-Git rev-parse --short=8 HEAD | Select-Object -First 1)
  Write-Host "[vela] $Mirror fast-forwarded to $sha"

  Invoke-Git checkout $Target | Out-Null
  & git merge --no-ff $Mirror -m "Merge upstream LOVR $sha"
  if ($LASTEXITCODE -ne 0) {
    Write-Host ''
    Write-Host '[vela] Merge conflicts! Resolve them, then run: git commit' -ForegroundColor Yellow
    Write-Host '       Conflicts outside vela/ usually mean a Tier 3 seam needs re-applying (see vela/docs/UPSTREAM_SEAMS.md).'
    exit 1
  }

  Write-Host '[vela] Syncing submodules...'
  Invoke-Git submodule sync --recursive | Out-Null
  & git submodule update --init --recursive
  if ($LASTEXITCODE -ne 0) { throw 'git submodule update failed' }

  & (Join-Path $PSScriptRoot 'check-upstream-diff.ps1')

  Write-Host ''
  Write-Host "[vela] Done. $Target now includes LOVR $sha. Rebuild and run --selftest before pushing."
  if ($original -and $original -ne $Target) { Write-Host "[vela] (You were on '$original'; now on '$Target'.)" }
} finally {
  Pop-Location
}
