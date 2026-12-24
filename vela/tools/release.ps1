<#
.SYNOPSIS
  Semi-automatic Vela Engine release tool for drafting changelogs, cutting stable releases,
  and generating nightly release notes.

.DESCRIPTION
  Stable release (2 steps):
    1. -Draft     Creates vela/releases/vX.Y.Z.md pre-filled from vela/releases/nightly.md
                  (or a plain commit list if nightly.md is empty). Edit it freely before finalizing.
    2. -Finalize  Runs --selftest, stamps vela/VERSION + vela/CHANGELOG.md on nightly, fast-forwards
                  stable to that release commit, tags vela-vX.Y.Z, then bumps nightly to the next patch
                  version so nightlies always sort above the latest stable.
                  stable only ever fast-forwards, so it never conflicts with nightly.

  Nightly notes:
    -NightlyNotes Formats vela/releases/nightly.md with the nightly header and compatibility table.
                  Used by CI for the rolling nightly pre-release.

  Nothing is pushed unless -Push is given.

  Tags use the 'vela-v' prefix (vela-v0.1.0) because the repository also contains upstream
  LOVR's own vX.Y.Z tags.

.EXAMPLE
  .\vela\tools\release.ps1 -Version 0.1.0 -Draft
  .\vela\tools\release.ps1 -Version 0.1.0 -Finalize -DryRun
  .\vela\tools\release.ps1 -Version 0.1.0 -Finalize
  .\vela\tools\release.ps1 -NightlyNotes -OutFile nightly-notes.md
#>
param(
  [string]$Version,
  [switch]$Draft,
  [switch]$Finalize,
  [switch]$NightlyNotes,
  [string]$Label,
  [string]$OutFile,
  [string]$NextVersion,
  [string]$SelftestExe = 'build\windows-release\vela-engine.exe',
  [string]$DevBranch = 'nightly',
  [string]$StableBranch = 'stable',
  [switch]$SkipSelftest,
  [switch]$Force,
  [switch]$DryRun,
  [switch]$Push
)

$ErrorActionPreference = 'Stop'
$LOVR = "L$([char]0x00D6)VR"
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
$ChangelogMarker = '<!-- release.ps1 inserts new releases below this line -->'
$TagPrefix = 'vela-v'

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

function Test-GitRef([string]$ref) {
  & git rev-parse --verify --quiet "$ref^{commit}" *> $null
  return $LASTEXITCODE -eq 0
}

function Write-Utf8([string]$path, [string]$text) {
  [System.IO.File]::WriteAllText((Join-Path (Get-Location) $path), $text, $Utf8NoBom)
}

function Read-Utf8([string]$path) {
  return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $path), $Utf8NoBom)
}

function Step([string]$description, [scriptblock]$action) {
  if ($DryRun) {
    Write-Host "  [dry-run] $description"
  } else {
    Write-Host "  - $description"
    & $action
  }
}

function Assert-SemVer([string]$value, [string]$what) {
  if ($value -notmatch '^\d+\.\d+\.\d+$') { throw "$what must be a plain X.Y.Z version (got '$value')" }
}

function Resolve-MirrorRef {
  foreach ($ref in @('lovr-upstream', 'origin/lovr-upstream', 'upstream/dev')) {
    if (Test-GitRef $ref) { return $ref }
  }
  return $null
}

function Get-LastStableTag([string]$ref) {
  $pattern = '^' + [regex]::Escape($TagPrefix) + '\d+\.\d+\.\d+$'
  $tags = @(& git tag --list "$TagPrefix*" --sort=-v:refname 2>$null) | Where-Object { $_ -match $pattern }
  foreach ($tag in $tags) {
    & git merge-base --is-ancestor $tag $ref 2>$null
    if ($LASTEXITCODE -eq 0) { return $tag }
  }
  return $null
}

function Get-RepoUrl {
  $url = (& git remote get-url origin 2>$null | Select-Object -First 1)
  if (-not $url) { return $null }
  $url = $url -replace '\.git$', ''
  if ($url -match '^git@github\.com:(.+)$') { $url = "https://github.com/$($Matches[1])" }
  if ($url -match '^https://github\.com/') { return $url }
  return $null
}

function Get-ContractVersions {
  $cmake = Read-Utf8 'vela\cmake\VelaExtension.cmake'
  $api = if ($cmake -match 'set\(VELA_API_VERSION (\d+)\)') { $Matches[1] } else { '?' }
  $protocol = if ($cmake -match 'set\(VELA_PROTOCOL_VERSION (\d+)\)') { $Matches[1] } else { '?' }
  return @{ Api = $api; Protocol = $protocol }
}

function Get-CustomNotes([string]$file) {
  if (-not (Test-Path $file)) { return '' }
  $raw = Read-Utf8 $file
  return ($raw -replace '(?s)<!--.*?-->', '').Trim()
}

function Get-CommitBullets([string]$rangeArgs) {
  $items = New-Object System.Collections.ArrayList
  $repoUrl = Get-RepoUrl
  $log = @(Invoke-Git log --first-parent "--format=%h%x1f%H%x1f%s" @($rangeArgs -split ' '))
  foreach ($entry in $log) {
    $parts = $entry -split [char]0x1f
    if ($parts.Count -lt 3) { continue }
    $short, $full, $subject = $parts[0], $parts[1], $parts[2]
    if ($subject -match '^(Release v|Begin .* development)') { continue }
    $link = if ($repoUrl) { "[$short]($repoUrl/commit/$full)" } else { $short }
    [void]$items.Add("- $subject ($link)")
  }
  return $items
}

function New-ReleaseNotes([string]$title, [string]$channel, [string]$headRef, [string[]]$NoteFiles = @()) {
  $mirror = Resolve-MirrorRef
  $prevTag = Get-LastStableTag $headRef

  if ($prevTag) {
    $rangeArgs = "$prevTag..$headRef"
    $since = "since $prevTag"
  } elseif ($mirror) {
    $rangeArgs = "$headRef --not $mirror"
    $since = 'since the start of Vela development'
  } else {
    $rangeArgs = "-n 100 $headRef"
    $since = '(last 100 commits)'
  }

  $contract = Get-ContractVersions
  $date = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd')

  $lovrLine = "Based on $LOVR (upstream commit unknown)"
  if ($mirror) {
    $base = (& git merge-base $headRef $mirror 2>$null)
    if ($base) {
      $baseShort = $base.Substring(0, 8)
      $lovrLine = "Based on $LOVR [``$baseShort``](https://github.com/bjornbytes/lovr/commit/$base)"
      if ($prevTag) {
        $prevBase = (& git merge-base $prevTag $mirror 2>$null)
        if ($prevBase -and $prevBase -ne $base) {
          $count = (& git rev-list --count "$prevBase..$base")
          $lovrLine += " - $count upstream commit(s) since $prevTag ([compare](https://github.com/bjornbytes/lovr/compare/$($prevBase.Substring(0, 8))...$baseShort))"
        }
      }
    }
  }

  $lines = New-Object System.Collections.ArrayList
  [void]$lines.Add("# $title")
  [void]$lines.Add('')
  [void]$lines.Add("> Channel: **$channel** | Date: $date | $lovrLine")
  [void]$lines.Add('')

  $customBody = ''
  foreach ($file in $NoteFiles) {
    $customBody = Get-CustomNotes $file
    if ($customBody) { break }
  }
  if ($customBody) {
    [void]$lines.Add($customBody)
    [void]$lines.Add('')
  } else {
    $bullets = Get-CommitBullets $rangeArgs
    if ($bullets.Count -gt 0) {
      [void]$lines.Add('## Changes')
      [void]$lines.Add('')
      foreach ($item in $bullets) { [void]$lines.Add($item) }
      [void]$lines.Add('')
    } else {
      [void]$lines.Add("_No changes $since._")
      [void]$lines.Add('')
    }
  }

  [void]$lines.Add('## Compatibility')
  [void]$lines.Add('')
  [void]$lines.Add('| apiVersion | protocolVersion |')
  [void]$lines.Add('|---|---|')
  [void]$lines.Add("| $($contract.Api) | $($contract.Protocol) |")
  [void]$lines.Add('')
  return ($lines -join "`n") + "`n"
}

function Invoke-Selftest {
  if ($SkipSelftest) {
    Write-Host '  - Skipping self-test (-SkipSelftest)'
    return
  }
  if (-not (Test-Path $SelftestExe)) {
    throw "$SelftestExe not found. Build first (vela\tools\build.ps1) or pass -SkipSelftest / -SelftestExe."
  }
  $out = [System.IO.Path]::GetTempFileName()
  $process = Start-Process -FilePath $SelftestExe -ArgumentList '--selftest' -Wait -PassThru -NoNewWindow -RedirectStandardOutput $out
  Get-Content $out | ForEach-Object { Write-Host "    $_" }
  Remove-Item $out -ErrorAction SilentlyContinue
  if ($process.ExitCode -ne 0) { throw "Self-test failed (exit code $($process.ExitCode)). Fix it before releasing." }
}

$root = (Invoke-Git rev-parse --show-toplevel | Select-Object -First 1)
Push-Location $root
try {
  $modes = @($Draft, $Finalize, $NightlyNotes) | Where-Object { $_ }
  if ($modes.Count -ne 1) { throw 'Choose exactly one of -Draft, -Finalize or -NightlyNotes.' }

  # ------------------------------------------------------------------ nightly notes
  if ($NightlyNotes) {
    $headRef = if (Test-GitRef $DevBranch) { $DevBranch } else { 'HEAD' }
    if (-not $Label) {
      $base = (Read-Utf8 'vela\VERSION').Trim()
      $date = (Get-Date).ToUniversalTime().ToString('yyyyMMdd')
      $Label = "$base-nightly.$date.1"
    }
    $notes = New-ReleaseNotes -title "Vela Engine Nightly $Label" -channel 'nightly' -headRef $headRef -NoteFiles @('vela\releases\nightly.md')
    if ($OutFile) { Write-Utf8 $OutFile $notes; Write-Host "[vela] Wrote $OutFile" } else { Write-Output $notes }
    return
  }

  if (-not $Version) { throw '-Version X.Y.Z is required for -Draft and -Finalize.' }
  Assert-SemVer $Version '-Version'
  $tag = "$TagPrefix$Version"
  $notesPath = "vela\releases\v$Version.md"

  if (Test-GitRef "refs/tags/$tag") { throw "Tag $tag already exists." }
  $lastTag = Get-LastStableTag $DevBranch
  if ($lastTag -and ([version]$Version -le [version]$lastTag.Substring($TagPrefix.Length))) {
    throw "$Version must be greater than the latest stable release $lastTag."
  }

  # ------------------------------------------------------------------ draft
  if ($Draft) {
    if ((Test-Path $notesPath) -and -not $Force) { throw "$notesPath already exists. Edit it, or pass -Force to regenerate." }
    $notes = New-ReleaseNotes -title "Vela Engine v$Version" -channel 'stable' -headRef $DevBranch -NoteFiles @('vela\releases\stable.md', 'vela\releases\nightly.md')
    if ($DryRun) {
      Write-Host "[vela] Draft for $tag (dry run, nothing written):"
      Write-Output $notes
    } else {
      New-Item -ItemType Directory -Force (Split-Path $notesPath) | Out-Null
      Write-Utf8 $notesPath $notes
      Write-Host "[vela] Wrote $notesPath"
      Write-Host "[vela] Review/edit it, then run: .\vela\tools\release.ps1 -Version $Version -Finalize"
    }
    return
  }

  # ------------------------------------------------------------------ finalize
  if (-not (Test-Path $notesPath)) { throw "$notesPath not found. Run -Draft first." }
  if (-not $NextVersion) {
    $v = [version]$Version
    $NextVersion = "$($v.Major).$($v.Minor).$($v.Build + 1)"
  }
  Assert-SemVer $NextVersion '-NextVersion'

  $notesGitPath = $notesPath -replace '\\', '/'
  $dirty = @(Invoke-Git status --porcelain) | Where-Object { $_ -and ($_.Substring(3) -ne $notesGitPath) }
  if ($dirty.Count -gt 0) { throw "Working tree has changes other than $notesPath. Commit or stash them first:`n$($dirty -join "`n")" }
  if (-not (Test-GitRef $StableBranch)) { throw "Branch '$StableBranch' does not exist." }

  Write-Host "[vela] Releasing $tag (nightly continues as $NextVersion)$(if ($DryRun) { ' [dry run]' })"
  Invoke-Selftest

  $releaseNotes = Read-Utf8 $notesPath
  $date = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd')

  Step "Checkout $DevBranch" { Invoke-Git checkout $DevBranch | Out-Null }
  Step "Write $Version to vela/VERSION" { Write-Utf8 'vela\VERSION' "$Version`n" }
  Step 'Insert release notes into vela/CHANGELOG.md' {
    $body = ($releaseNotes -split "`n" | Where-Object { $_ -notmatch '^# ' -and $_ -notmatch '^\s*<!--.*-->\s*$' }) -join "`n"
    $body = ($body -replace '(?m)^## ', '### ').Trim()
    $entry = "## [$Version] - $date`n`n$body`n"
    $changelog = Read-Utf8 'vela\CHANGELOG.md'
    if ($changelog -notmatch [regex]::Escape($ChangelogMarker)) { throw "Marker not found in vela/CHANGELOG.md: $ChangelogMarker" }
    $changelog = $changelog.Replace($ChangelogMarker, "$ChangelogMarker`n`n$entry")
    Write-Utf8 'vela\CHANGELOG.md' $changelog
  }
  Step "Commit 'Release v$Version' on $DevBranch" {
    Invoke-Git add vela/VERSION vela/CHANGELOG.md $notesGitPath | Out-Null
    Invoke-Git commit -m "Release v$Version" | Out-Null
  }
  Step "Fast-forward $StableBranch to the release commit" {
    Invoke-Git checkout $StableBranch | Out-Null
    Invoke-Git merge --ff-only $DevBranch | Out-Null
  }
  Step "Create annotated tag $tag" { Invoke-Git tag -a $tag -m "Vela Engine v$Version" | Out-Null }
  Step "Bump $DevBranch to $NextVersion" {
    Invoke-Git checkout $DevBranch | Out-Null
    Write-Utf8 'vela\VERSION' "$NextVersion`n"
    Invoke-Git add vela/VERSION | Out-Null
    Invoke-Git commit -m "Begin $NextVersion development" | Out-Null
  }
  if ($Push) {
    Step "Push $DevBranch, $StableBranch and $tag to origin" {
      Invoke-Git push origin $DevBranch $StableBranch $tag | Out-Null
    }
  }

  Write-Host ''
  if ($DryRun) {
    Write-Host '[vela] Dry run complete. Nothing was changed.'
  } else {
    Write-Host "[vela] Released $tag locally. $StableBranch -> $tag, $DevBranch -> $NextVersion."
    if (-not $Push) { Write-Host "[vela] Publish when ready: git push origin $DevBranch $StableBranch $tag" }
  }
} finally {
  Pop-Location
}
