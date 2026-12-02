# Studio Lobby v1: distance-safe lit city facade (original, seeded). The v5e facade (sparse 2 px windows) averages to black
# under Roblox's bilinear/mip filtering at 200-600 studs, so the Studio city uses chunkier, denser windows: 128 px grid,
# 4x3 px windows with 1 px gaps (~35 % lit, cold blue/white with ~25 % amber, as in v5e), upscaled x4 nearest -> 512 px.
param([string]$Out = "C:\WORLD.EXE-Art\Studio\BedroomLobby\textures\upload\lobby_city_facade_dense.png", [int]$Seed = 5113)
Add-Type -AssemblyName System.Drawing
$rng = New-Object System.Random $Seed
$b = New-Object System.Drawing.Bitmap 128, 128
for ($y = 0; $y -lt 128; $y++) { for ($x = 0; $x -lt 128; $x++) { $b.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(255, 6, 8, 11)) } }
$cold = @(@(150, 200, 255), @(110, 170, 240), @(200, 225, 255), @(80, 140, 220))
$warm = @(@(255, 190, 120), @(240, 160, 90))
for ($row = 0; $row -lt 32; $row++) {
    $floorLit = 0.2 + 0.35 * $rng.NextDouble()            # some floors brighter than others
    for ($col = 0; $col -lt 25; $col++) {
        $x0 = $col * 5 + 1; $y0 = $row * 4
        if ($rng.NextDouble() -lt $floorLit) {
            if ($rng.NextDouble() -lt 0.25) { $c = $warm[$rng.Next(0, 2)] } else { $c = $cold[$rng.Next(0, 4)] }
            $k = 0.65 + 0.35 * $rng.NextDouble()
            $col3 = [System.Drawing.Color]::FromArgb(255, [int]($c[0] * $k), [int]($c[1] * $k), [int]($c[2] * $k))
        } else {
            $col3 = [System.Drawing.Color]::FromArgb(255, 18, 26, 34)
        }
        for ($dy = 0; $dy -lt 3; $dy++) { for ($dx = 0; $dx -lt 4; $dx++) { $b.SetPixel($x0 + $dx, $y0 + $dy, $col3) } }
    }
}
$o = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($o)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
$g.DrawImage($b, 0, 0, 512, 512); $g.Dispose()
$o.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png); $o.Dispose(); $b.Dispose()
"FACADE_OK $Out"
