param([string]$ProjectDir = (Get-Location).Path)
# Trim Transparent PNGs + Feather Neck Base + Update rig_config.json
# Backs up full 864x1152 originals to assets_full/ (if not already backed up),
# cleans & feathers 05_face_base.png neck base (6px feather + removes stray right-collarbone wing),
# crops all transparent PNGs in assets/ to tight opaque bounds (+2px safety margin),
# and updates rig_config.json with exact crop offsets and calibrated pivots.

Add-Type -AssemblyName System.Drawing

$rootDir   = $ProjectDir
$assetsDir = Join-Path $rootDir "assets"
$backupDir = Join-Path $rootDir "assets_full"
$cfgPath   = Join-Path $rootDir "rig_config.json"

# 1. Back up full 864x1152 assets once so trimming is always idempotent
if (-not (Test-Path $backupDir)) {
    New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
    Copy-Item "$assetsDir\*.png" $backupDir -Force
    Write-Output "Backed up full-canvas assets to assets_full/"
}

# 2. Clean 05_face_base.png from full backup:
#    - Remove stray bare right-collarbone wing sticking past the black collar (x > 448, y > 346)
#    - Apply smooth 6px feathering along bottom edge of neck buried inside the collar
$faceFull = [System.Drawing.Bitmap]::FromFile("$backupDir\05_face_base.png")
$faceClean = [System.Drawing.Bitmap]::new($faceFull.Width, $faceFull.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$gf = [System.Drawing.Graphics]::FromImage($faceClean)
$gf.DrawImage($faceFull, 0, 0, $faceFull.Width, $faceFull.Height)
$gf.Dispose()
$faceFull.Dispose()

# Trim stray right-collarbone wing outside the right edge of the black high collar
for ($y = 338; $y -lt 420; $y++) {
    # Neck right edge sits around x=444 at y=340 and tapers gently into collar down to x=448
    $limitX = 445.0 + ($y - 338) * 0.04
    $vBlend = if ($y -lt 348) { ($y - 338) / 10.0 } else { 1.0 }
    for ($x = [int]$limitX; $x -lt 580; $x++) {
        $c = $faceClean.GetPixel($x, $y)
        if ($c.A -gt 0) {
            $dist = $x - $limitX
            $hRemove = [math]::Min(1.0, [math]::Max(0.0, $dist / 8.0))
            $keep = 1.0 - ($vBlend * $hRemove)
            $na = [math]::Min(255, [math]::Max(0, [int][math]::Round($c.A * $keep)))
            $faceClean.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($na, $c.R, $c.G, $c.B))
        }
    }
}

# Find bottom-most opaque pixel per column on neck (x=310..465) and apply 6px soft bottom feathering
for ($x = 310; $x -le 465; $x++) {
    $botY = -1
    for ($y = 419; $y -ge 330; $y--) {
        if ($faceClean.GetPixel($x, $y).A -gt 20) {
            $botY = $y
            break
        }
    }
    if ($botY -ge 345) {
        for ($dy = 0; $dy -lt 6; $dy++) {
            $yy = $botY - $dy
            $c = $faceClean.GetPixel($x, $yy)
            if ($c.A -gt 0) {
                $factor = $dy / 6.0
                $na = [math]::Min(255, [math]::Max(0, [int][math]::Round($c.A * $factor)))
                $faceClean.SetPixel($x, $yy, [System.Drawing.Color]::FromArgb($na, $c.R, $c.G, $c.B))
            }
        }
    }
}
$faceClean.Save("$backupDir\05_face_base_feathered.png", [System.Drawing.Imaging.ImageFormat]::Png)
$faceClean.Dispose()

# 3. Auto-crop all transparent PNGs (+2px transparent margin for clean GPU bilinear filtering)
$cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json

# Update calibrated anatomical pivots:
# - Head Group buried deep inside black high collar: (405, 376)
# - Foreground Right Arm pinned directly to right shoulder/sleeve cuff: (292, 475)
$cfg.headGroup.pivotX = 405
$cfg.headGroup.pivotY = 376

$totalOrigPx = 0L
$totalTrimPx = 0L
$pad = 2

Write-Output "=== Auto-Trim Transparent PNGs (Tight BBox + ${pad}px Margin) ==="
foreach ($layer in $cfg.layers) {
    $fileName = Split-Path $layer.file -Leaf
    $srcPath = if ($layer.id -eq '05_face_base') { "$backupDir\05_face_base_feathered.png" } else { "$backupDir\$fileName" }
    $dstPath = "$assetsDir\$fileName"

    # Update pivots in config
    if ($layer.group -eq 'head' -and $layer.id -ne '06_earrings') {
        $layer.pivotX = 405
        $layer.pivotY = 376
    }
    if ($layer.id -eq '10_arm_foreground') {
        $layer.pivotX = 292
        $layer.pivotY = 475
    }

    $bmp = [System.Drawing.Bitmap]::FromFile($srcPath)
    $origPx = [long]$bmp.Width * [long]$bmp.Height
    $totalOrigPx += $origPx

    if ($layer.id -eq '01_bg_sky') {
        # Keep opaque sky background at full 864x1152
        $bmp.Save($dstPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $cropObj = [ordered]@{ x = 0; y = 0; w = $bmp.Width; h = $bmp.Height }
        $totalTrimPx += $origPx
        Write-Output ("{0,-20} | FULL  864x1152 (opaque bg)" -f $layer.id)
    } else {
        # Scan exact tight opaque bounding box (every pixel)
        $minX = $bmp.Width; $minY = $bmp.Height; $maxX = -1; $maxY = -1
        for ($y = 0; $y -lt $bmp.Height; $y++) {
            for ($x = 0; $x -lt $bmp.Width; $x++) {
                if ($bmp.GetPixel($x, $y).A -gt 4) {
                    if ($x -lt $minX) { $minX = $x }
                    if ($y -lt $minY) { $minY = $y }
                    if ($x -gt $maxX) { $maxX = $x }
                    if ($y -gt $maxY) { $maxY = $y }
                }
            }
        }
        $cx = [math]::Max(0, $minX - $pad)
        $cy = [math]::Max(0, $minY - $pad)
        $cx2 = [math]::Min($bmp.Width - 1, $maxX + $pad)
        $cy2 = [math]::Min($bmp.Height - 1, $maxY + $pad)
        $cw = $cx2 - $cx + 1
        $ch = $cy2 - $cy + 1

        $trimmed = $bmp.Clone([System.Drawing.Rectangle]::new($cx, $cy, $cw, $ch), [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $trimmed.Save($dstPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $trimmed.Dispose()

        $cropObj = [ordered]@{ x = $cx; y = $cy; w = $cw; h = $ch }
        $layer.bbox.x = $cx; $layer.bbox.y = $cy; $layer.bbox.w = $cw; $layer.bbox.h = $ch
        $trimPx = [long]$cw * [long]$ch
        $totalTrimPx += $trimPx
        $savedPct = [math]::Round(100.0 * (1.0 - $trimPx / [double]$origPx), 1)
        Write-Output ("{0,-20} | {1,3}x{2,-4} @ ({3,3},{4,3}) | VRAM saved: {5,5}%" -f $layer.id, $cw, $ch, $cx, $cy, $savedPct)
    }
    $bmp.Dispose()

    # Attach/update crop property on layer JSON object
    if ($layer.PSObject.Properties['crop']) {
        $layer.crop = $cropObj
    } else {
        $layer | Add-Member -NotePropertyName 'crop' -NotePropertyValue $cropObj
    }
}

$overallSaved = [math]::Round(100.0 * (1.0 - $totalTrimPx / [double]$totalOrigPx), 1)
$origMB = [math]::Round(($totalOrigPx * 4.0) / 1048576.0, 2)
$trimMB = [math]::Round(($totalTrimPx * 4.0) / 1048576.0, 2)
Write-Output ("`nTotal Texture VRAM: {0} MB -> {1} MB (saved {2}%)" -f $origMB, $trimMB, $overallSaved)

$jsonText = $cfg | ConvertTo-Json -Depth 10
[System.IO.File]::WriteAllText($cfgPath, $jsonText, [System.Text.UTF8Encoding]::new($false))
Write-Output "Updated $cfgPath"
