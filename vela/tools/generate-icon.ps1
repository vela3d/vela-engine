<#
.SYNOPSIS
  Generates the Vela icon files (PNG sizes + multi-size .ico) from the vector logo.

.DESCRIPTION
  Source of truth: vela/runtime/vela/assets/vela-logo.svg (absolute M/L/H/V/C/Q/Z paths).
  Uses each <path>'s fill attribute by default; pass -Color '#RRGGBB' to override all paths.
  Output:          vela/assets/icon/vela.ico and vela/assets/icon/vela-<size>.png
  Re-run this after editing the SVG and commit the results.

.EXAMPLE
  .\vela\tools\generate-icon.ps1
  .\vela\tools\generate-icon.ps1 -Color '#FFFFFF' -OutDir $env:TEMP\icons
#>
param(
  [string]$Svg = 'vela\runtime\vela\assets\vela-logo.svg',
  [string]$OutDir = 'vela\assets\icon',
  [string]$Color = '',
  [int[]]$Sizes = @(16, 20, 24, 32, 40, 48, 64, 128, 256),
  [double]$Padding = 0.04
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
Push-Location $root
try {
  [xml]$doc = Get-Content $Svg -Raw
  $viewBox = $doc.svg.viewBox -split '\s+' | ForEach-Object { [double]$_ }

  # Parse absolute M/L/H/V/C/Q/Z SVG paths into segment lists with per-path fill colors
  $shapes = foreach ($path in $doc.svg.path) {
    $tokens = [regex]::Matches($path.d, '[MLHVCQZ]|-?\d*\.?\d+') | ForEach-Object { $_.Value }
    $segments = New-Object System.Collections.ArrayList
    $i = 0
    $cmd = ''
    while ($i -lt $tokens.Count) {
      if ($tokens[$i] -match '^[MLHVCQZ]$') {
        $cmd = $tokens[$i]
        $i++
        if ($cmd -eq 'Z') { [void]$segments.Add(@('Z')); continue }
      }
      switch ($cmd) {
        'M' {
          [void]$segments.Add(@('M', [double]$tokens[$i], [double]$tokens[$i + 1]))
          $i += 2
          $cmd = 'L'
        }
        'L' { [void]$segments.Add(@('L', [double]$tokens[$i], [double]$tokens[$i + 1])); $i += 2 }
        'H' { [void]$segments.Add(@('H', [double]$tokens[$i])); $i += 1 }
        'V' { [void]$segments.Add(@('V', [double]$tokens[$i])); $i += 1 }
        'Q' {
          [void]$segments.Add(@('Q', [double]$tokens[$i], [double]$tokens[$i + 1], [double]$tokens[$i + 2], [double]$tokens[$i + 3]))
          $i += 4
        }
        'C' {
          [void]$segments.Add(@('C', [double]$tokens[$i], [double]$tokens[$i + 1], [double]$tokens[$i + 2], [double]$tokens[$i + 3], [double]$tokens[$i + 4], [double]$tokens[$i + 5]))
          $i += 6
        }
        default { throw "Unsupported path command '$cmd' in $Svg (only absolute M/L/H/V/C/Q/Z)" }
      }
    }
    $fillHex = if ($Color) { $Color } elseif ($path.fill -and $path.fill -ne 'none') { $path.fill } else { '#FFFFFF' }
    [pscustomobject]@{
      Fill = [System.Drawing.ColorTranslator]::FromHtml($fillHex)
      Segments = $segments
    }
  }

  $OutDir = [System.IO.Path]::Combine((Get-Location).Path, $OutDir)
  New-Item -ItemType Directory -Force $OutDir | Out-Null
  $pngs = @{}

  foreach ($size in $Sizes) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $pad = $size * $Padding
    $scale = ($size - 2 * $pad) / [Math]::Max($viewBox[2], $viewBox[3])
    $g.TranslateTransform([single]$pad, [single]$pad)
    $g.ScaleTransform([single]$scale, [single]$scale)
    $g.TranslateTransform([single](-$viewBox[0]), [single](-$viewBox[1]))

    foreach ($shape in $shapes) {
      $brush = New-Object System.Drawing.SolidBrush $shape.Fill
      $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
      $cx = 0.0; $cy = 0.0
      foreach ($s in $shape.Segments) {
        switch ($s[0]) {
          'M' { $gp.StartFigure(); $cx = $s[1]; $cy = $s[2] }
          'L' { $gp.AddLine([single]$cx, [single]$cy, [single]$s[1], [single]$s[2]); $cx = $s[1]; $cy = $s[2] }
          'H' { $gp.AddLine([single]$cx, [single]$cy, [single]$s[1], [single]$cy); $cx = $s[1] }
          'V' { $gp.AddLine([single]$cx, [single]$cy, [single]$cx, [single]$s[1]); $cy = $s[1] }
          'Q' {
            $c1x = $cx + 2.0 / 3.0 * ($s[1] - $cx); $c1y = $cy + 2.0 / 3.0 * ($s[2] - $cy)
            $c2x = $s[3] + 2.0 / 3.0 * ($s[1] - $s[3]); $c2y = $s[4] + 2.0 / 3.0 * ($s[2] - $s[4])
            $gp.AddBezier([single]$cx, [single]$cy, [single]$c1x, [single]$c1y, [single]$c2x, [single]$c2y, [single]$s[3], [single]$s[4])
            $cx = $s[3]; $cy = $s[4]
          }
          'C' {
            $gp.AddBezier([single]$cx, [single]$cy, [single]$s[1], [single]$s[2], [single]$s[3], [single]$s[4], [single]$s[5], [single]$s[6])
            $cx = $s[5]; $cy = $s[6]
          }
          'Z' { $gp.CloseFigure() }
        }
      }
      $gp.CloseFigure()
      $g.FillPath($brush, $gp)
      $gp.Dispose()
      $brush.Dispose()
    }
    $g.Dispose()

    $file = Join-Path $OutDir "vela-$size.png"
    $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    $pngs[$size] = [System.IO.File]::ReadAllBytes($file)
  }

  # Multi-size .ico: 256 px as PNG, smaller sizes as classic 32-bit DIBs (most compatible)
  function ConvertTo-IcoDib([string]$pngFile) {
    $bmp = [System.Drawing.Bitmap]::FromFile($pngFile)
    $size = $bmp.Width
    $rect = New-Object System.Drawing.Rectangle 0, 0, $size, $size
    $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $stride = $data.Stride
    $pixels = New-Object byte[] ($stride * $size)
    [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $pixels, 0, $pixels.Length)
    $bmp.UnlockBits($data)
    $bmp.Dispose()

    $out = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter $out
    $bw.Write([uint32]40); $bw.Write([int32]$size); $bw.Write([int32]($size * 2))
    $bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]0)
    $bw.Write([uint32]($size * $size * 4)); $bw.Write([int32]0); $bw.Write([int32]0)
    $bw.Write([uint32]0); $bw.Write([uint32]0)
    for ($y = $size - 1; $y -ge 0; $y--) { $bw.Write($pixels, $y * $stride, $size * 4) }
    $maskRow = [int]([Math]::Ceiling($size / 32.0) * 4)
    $bw.Write((New-Object byte[] ($maskRow * $size)))
    $bw.Flush()
    return $out.ToArray()
  }

  $icoSizes = $Sizes | Sort-Object
  $entries = @{}
  foreach ($size in $icoSizes) {
    if ($size -ge 256) {
      $entries[$size] = [byte[]]$pngs[$size]
    } else {
      $entries[$size] = [byte[]](ConvertTo-IcoDib (Join-Path $OutDir "vela-$size.png"))
    }
  }
  $ms = New-Object System.IO.MemoryStream
  $w = New-Object System.IO.BinaryWriter $ms
  $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$icoSizes.Count)
  $offset = 6 + 16 * $icoSizes.Count
  foreach ($size in $icoSizes) {
    $dim = if ($size -ge 256) { 0 } else { $size }
    $w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$entries[$size].Length); $w.Write([uint32]$offset)
    $offset += $entries[$size].Length
  }
  foreach ($size in $icoSizes) { $w.Write($entries[$size]) }
  $w.Flush()
  $ico = Join-Path $OutDir 'vela.ico'
  [System.IO.File]::WriteAllBytes($ico, $ms.ToArray())

  foreach ($size in $Sizes) {
    if ($size -notin @(32, 64, 128, 256)) { Remove-Item (Join-Path $OutDir "vela-$size.png") }
  }

  Write-Host "[vela] Wrote $ico ($($icoSizes -join ', ') px) and PNGs in $OutDir"
} finally {
  Pop-Location
}
