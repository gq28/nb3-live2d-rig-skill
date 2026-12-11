param([string]$ProjectDir = (Get-Location).Path)
# Auto-alignment & Rig Config Generator for Live2D Layers
# Compares every transparent layer in assets/ against original.png (mapped to 864x1152)
# to detect offset (dx, dy) and scale drift, then outputs rig_config.json.

Add-Type -AssemblyName System.Drawing

$rootDir   = $ProjectDir
$assetsDir = Join-Path $rootDir "assets"
$origPath  = Join-Path $rootDir "original.png"
$outJson   = Join-Path $rootDir "rig_config.json"

$canvasW = 864
$canvasH = 1152

# Downsample factor for fast template matching against original.png
$ds = 8
$dsW = [int]($canvasW / $ds)
$dsH = [int]($canvasH / $ds)

function Load-ResizedBitmap([string]$path, [int]$w, [int]$h) {
    $src = [System.Drawing.Image]::FromFile($path)
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.DrawImage($src, 0, 0, $w, $h)
    $g.Dispose()
    $src.Dispose()
    return $bmp
}

function Get-AlphaBBox([string]$path) {
    $bmp = [System.Drawing.Bitmap]::FromFile($path)
    $minX = $bmp.Width; $minY = $bmp.Height; $maxX = -1; $maxY = -1
    for ($y = 0; $y -lt $bmp.Height; $y += 2) {
        for ($x = 0; $x -lt $bmp.Width; $x += 2) {
            if ($bmp.GetPixel($x, $y).A -gt 20) {
                if ($x -lt $minX) { $minX = $x }
                if ($y -lt $minY) { $minY = $y }
                if ($x -gt $maxX) { $maxX = $x }
                if ($y -gt $maxY) { $maxY = $y }
            }
        }
    }
    $bmp.Dispose()
    if ($maxX -lt 0) { return @{ x = 0; y = 0; w = $canvasW; h = $canvasH } }
    return @{ x = $minX; y = $minY; w = ($maxX - $minX + 1); h = ($maxY - $minY + 1) }
}

# Preload downsampled original.png pixel RGB table (flat 1D arrays)
$origSmall = Load-ResizedBitmap $origPath $dsW $dsH
$origR = New-Object 'byte[]' ($dsW * $dsH)
$origG = New-Object 'byte[]' ($dsW * $dsH)
$origB = New-Object 'byte[]' ($dsW * $dsH)
for ($y = 0; $y -lt $dsH; $y++) {
    for ($x = 0; $x -lt $dsW; $x++) {
        $c = $origSmall.GetPixel($x, $y)
        $idx = $y * $dsW + $x
        $origR[$idx] = $c.R; $origG[$idx] = $c.G; $origB[$idx] = $c.B
    }
}
$origSmall.Dispose()

function Detect-Drift([string]$layerPath) {
    $small = Load-ResizedBitmap $layerPath $dsW $dsH
    $pts = New-Object System.Collections.ArrayList
    for ($y = 0; $y -lt $dsH; $y++) {
        for ($x = 0; $x -lt $dsW; $x++) {
            $c = $small.GetPixel($x, $y)
            if ($c.A -gt 128) {
                [void]$pts.Add(@($x, $y, [int]$c.R, [int]$c.G, [int]$c.B))
            }
        }
    }
    $small.Dispose()

    if ($pts.Count -lt 8) {
        return @{ dx = 0; dy = 0; scale = 1.0; sad = 0.0 }
    }

    # Subsample up to 400 opaque pixels for fast search
    $step = [math]::Max(1, [int]($pts.Count / 400))
    $cx = $dsW / 2.0
    $cy = $dsH / 2.0

    $bestSad = [double]::MaxValue
    $bestDx = 0; $bestDy = 0; $bestScale = 1.0

    foreach ($sc in @(0.96, 0.98, 1.00, 1.02, 1.04)) {
        for ($dy = -4; $dy -le 4; $dy++) {
            for ($dx = -4; $dx -le 4; $dx++) {
                $sum = 0.0; $cnt = 0
                for ($i = 0; $i -lt $pts.Count; $i += $step) {
                    $p = $pts[$i]
                    $tx = [int][math]::Round(($p[0] - $cx) * $sc + $cx + $dx)
                    $ty = [int][math]::Round(($p[1] - $cy) * $sc + $cy + $dy)
                    if ($tx -ge 0 -and $tx -lt $dsW -and $ty -ge 0 -and $ty -lt $dsH) {
                        $tidx = $ty * $dsW + $tx
                        $sum += [math]::Abs($p[2] - $origR[$tidx]) +
                                [math]::Abs($p[3] - $origG[$tidx]) +
                                [math]::Abs($p[4] - $origB[$tidx])
                        $cnt++
                    }
                }
                if ($cnt -gt 0) {
                    $sad = $sum / $cnt
                    if ($sad -lt $bestSad) {
                        $bestSad = $sad
                        $bestDx = $dx * $ds
                        $bestDy = $dy * $ds
                        $bestScale = $sc
                    }
                }
            }
        }
    }

    return @{
        dx    = $bestDx
        dy    = $bestDy
        scale = [math]::Round($bestScale, 3)
        sad   = [math]::Round($bestSad, 2)
    }
}

# Anatomical layer definitions (zIndex 1..10 from bottom to top)
$headPivotX = 412
$headPivotY = 335

$defs = @(
    @{ id='01_bg_sky';         file='assets/01_bg_sky.png';         zIndex=1;  group='background'; role='background'; pivotX=432; pivotY=576; physics=$null },
    @{ id='02_hair_ponytail';  file='assets/02_hair_ponytail.png';  zIndex=2;  group='head_back';  role='ponytail';   pivotX=305; pivotY=115; physics=@{ type='mesh_sway'; stiffness=120; damping=10; amplitude=1.15; rows=12; cols=6 } },
    @{ id='03_body_base';      file='assets/03_body_base.png';      zIndex=3;  group='body';       role='body';       pivotX=432; pivotY=760; physics=$null },
    @{ id='04_strap_right';    file='assets/04_strap_right.png';    zIndex=4;  group='body';       role='strap';      pivotX=746; pivotY=365; physics=@{ type='mesh_sway'; stiffness=150; damping=8.5; amplitude=1.35; rows=10; cols=4 } },
    @{ id='05_face_base';      file='assets/05_face_base.png';      zIndex=5;  group='head';       role='face';       pivotX=$headPivotX; pivotY=$headPivotY; physics=$null },
    @{ id='06_earrings';       file='assets/06_earrings.png';       zIndex=6;  group='head';       role='earrings';   pivotX=342; pivotY=224; subPivots=@(@{x=342;y=224;splitMaxX=420}, @{x=494;y=286;splitMinX=420}); physics=@{ type='pendulum'; stiffness=210; damping=7.0; amplitude=1.25 } },
    @{ id='07_eyes_open';      file='assets/07_eyes_open.png';      zIndex=7;  group='head';       role='eyes_open';  pivotX=$headPivotX; pivotY=$headPivotY; physics=$null },
    @{ id='07_eyes_closed';    file='assets/07_eyes_closed.png';    zIndex=7;  group='head';       role='eyes_closed';pivotX=$headPivotX; pivotY=$headPivotY; physics=$null },
    @{ id='08_mouth_closed';   file='assets/08_mouth_closed.png';   zIndex=8;  group='head';       role='mouth_closed';pivotX=$headPivotX; pivotY=$headPivotY; physics=$null },
    @{ id='08_mouth_open';     file='assets/08_mouth_open.png';     zIndex=8;  group='head';       role='mouth_open'; pivotX=$headPivotX; pivotY=$headPivotY; physics=$null },
    @{ id='09_hair_front';     file='assets/09_hair_front.png';     zIndex=9;  group='head';       role='hair_front'; pivotX=$headPivotX; pivotY=$headPivotY; meshAnchorY=60; physics=@{ type='mesh_sway'; stiffness=165; damping=12; amplitude=0.65; rows=10; cols=6 } },
    @{ id='10_arm_foreground'; file='assets/10_arm_foreground.png'; zIndex=10; group='foreground'; role='foreground'; pivotX=338; pivotY=475; physics=$null }
)

$outLayers = @()
Write-Output "=== Auto-Alignment Detection vs original.png (864x1152) ==="
foreach ($d in $defs) {
    $fullPath = Join-Path $rootDir ($d.file -replace '/', '\')
    $bbox = Get-AlphaBBox $fullPath
    $drift = if ($d.id -eq '01_bg_sky') { @{ dx=0; dy=0; scale=1.0; sad=0.0 } } else { Detect-Drift $fullPath }

    Write-Output ("{0,-20} | z={1,2} | pivot=({2,3},{3,3}) | detectedDrift=({4,3},{5,3}) scale={6:F2} SAD={7}" -f $d.id, $d.zIndex, $d.pivotX, $d.pivotY, $drift.dx, $drift.dy, $drift.scale, $drift.sad)

    $entry = [ordered]@{
        id                 = $d.id
        file               = $d.file
        zIndex             = $d.zIndex
        group              = $d.group
        role               = $d.role
        x                  = 0
        y                  = 0
        scale              = 1.0
        pivotX             = $d.pivotX
        pivotY             = $d.pivotY
        bbox               = $bbox
        detectedVsOriginal = $drift
    }
    if ($d.ContainsKey('subPivots')) { $entry['subPivots'] = $d.subPivots }
    if ($d.ContainsKey('meshAnchorY')) { $entry['meshAnchorY'] = $d.meshAnchorY }
    if ($null -ne $d.physics) { $entry['physics'] = $d.physics }

    $outLayers += $entry
}

$config = [ordered]@{
    version   = "1.0"
    reference = "original.png"
    canvas    = [ordered]@{ width = $canvasW; height = $canvasH }
    headGroup = [ordered]@{
        pivotX  = $headPivotX
        pivotY  = $headPivotY
        members = @("05_face_base", "06_earrings", "07_eyes_open", "07_eyes_closed", "08_mouth_closed", "08_mouth_open", "09_hair_front")
    }
    layers    = $outLayers
}

$jsonText = $config | ConvertTo-Json -Depth 8
[System.IO.File]::WriteAllText($outJson, $jsonText, [System.Text.UTF8Encoding]::new($false))
Write-Output "`nSaved $outJson"
