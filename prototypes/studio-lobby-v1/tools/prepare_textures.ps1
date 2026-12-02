# Studio Lobby v1: build the minimum private-upload texture set from the v5e procedural textures (original, project-owned).
#  - tiling surface maps (MaterialVariant ColorMaps): nearest-neighbour upscale to 512 px (keeps the PSX pixel look under
#    Roblox's bilinear filtering)
#  - one decal atlas (posters, lightbox, screens, city signs, ring emblem) + rect table JSON
#  - city: lit night facade (base*k + emission), skyline card (lit, with alpha), rain glass streaks (alpha)
param([string]$Src = "C:\WORLD.EXE-Art\Blender\ApartmentLobby\textures\out",
      [string]$Out = "C:\WORLD.EXE-Art\Studio\BedroomLobby\textures\upload")
Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force $Out | Out-Null
function Load-Img($n) { [System.Drawing.Bitmap]::FromFile("$Src\$n.png") }
function Scale-Nearest($bmp, [int]$w, [int]$h) {
    $o = New-Object System.Drawing.Bitmap $w, $h
    $g = [System.Drawing.Graphics]::FromImage($o)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $g.DrawImage($bmp, 0, 0, $w, $h); $g.Dispose(); $o
}
# 1. tiling maps
$tiles = "concrete_soft", "fabric_cushion", "quilt_tufted", "bedding", "plastic_dark", "metal_black", "metal_olive", "metal_scuffed", "metal_teal"
foreach ($n in $tiles) { $b = Load-Img $n; $o = Scale-Nearest $b 512 512; $o.Save("$Out\lobby_tile_$n.png", [System.Drawing.Imaging.ImageFormat]::Png); $o.Dispose(); $b.Dispose() }
# 2. decal atlas 1024 x 1024: every source upscaled x2 nearest, fixed slots (x, y) with 4 px gutters
$items = @(
    @("signs", 0, 0), @("poster_halo", 512, 0), @("poster_amber", 768, 0), @("poster_pulp", 512, 388),
    @("poster_card", 740, 388), @("sign_ring", 872, 388), @("screen_comms", 0, 516), @("screen_chart", 260, 700)
)
$atlas = New-Object System.Drawing.Bitmap 1024, 1024
$ga = [System.Drawing.Graphics]::FromImage($atlas); $ga.Clear([System.Drawing.Color]::Black)
$ga.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$ga.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
$rects = [ordered]@{}
foreach ($it in $items) {
    $b = Load-Img $it[0]; $w = $b.Width * 2; $h = $b.Height * 2
    if ($it[1] + $w -gt 1024 -or $it[2] + $h -gt 1024) { throw "atlas overflow at $($it[0])" }
    $ga.DrawImage($b, $it[1], $it[2], $w, $h)
    $rects[$it[0]] = @($it[1], $it[2], $w, $h)
    $b.Dispose()
}
$ga.Dispose(); $atlas.Save("$Out\lobby_atlas_decals.png", [System.Drawing.Imaging.ImageFormat]::Png); $atlas.Dispose()
$rects | ConvertTo-Json -Compress | Out-File -Encoding ascii "$Out\lobby_atlas_decals.json"
# 3a. lit night facade = base * 0.30 + emission (clamped), 512 px nearest
$b = Load-Img "city_windows_sparse"; $e = Load-Img "city_windows_sparse_em"
$f = New-Object System.Drawing.Bitmap $b.Width, $b.Height
for ($j = 0; $j -lt $b.Height; $j++) { for ($i = 0; $i -lt $b.Width; $i++) {
    $p = $b.GetPixel($i, $j); $q = $e.GetPixel($i, $j)
    $r = [math]::Min(255, [int]($p.R * 0.30 + $q.R)); $gg = [math]::Min(255, [int]($p.G * 0.30 + $q.G)); $bb = [math]::Min(255, [int]($p.B * 0.30 + $q.B))
    $f.SetPixel($i, $j, [System.Drawing.Color]::FromArgb(255, $r, $gg, $bb)) } }
$o = Scale-Nearest $f 512 512; $o.Save("$Out\lobby_city_facade_lit.png", [System.Drawing.Imaging.ImageFormat]::Png); $o.Dispose(); $f.Dispose(); $b.Dispose(); $e.Dispose()
# 3b. skyline card: colour * 0.35 + emission, alpha from the colour map
$b = Load-Img "skyline_cold"; $e = Load-Img "skyline_cold_em"
$f = New-Object System.Drawing.Bitmap $b.Width, $b.Height
for ($j = 0; $j -lt $b.Height; $j++) { for ($i = 0; $i -lt $b.Width; $i++) {
    $p = $b.GetPixel($i, $j); $q = $e.GetPixel($i, $j)
    $r = [math]::Min(255, [int]($p.R * 0.35 + $q.R)); $gg = [math]::Min(255, [int]($p.G * 0.35 + $q.G)); $bb = [math]::Min(255, [int]($p.B * 0.35 + $q.B))
    $f.SetPixel($i, $j, [System.Drawing.Color]::FromArgb($p.A, $r, $gg, $bb)) } }
$f.Save("$Out\lobby_city_skyline_lit.png", [System.Drawing.Imaging.ImageFormat]::Png); $f.Dispose(); $b.Dispose(); $e.Dispose()
# 3c. rain glass (alpha streaks) as is
Copy-Item "$Src\glass_rain.png" "$Out\lobby_glass_rain.png" -Force
Get-ChildItem $Out | ForEach-Object { "{0,-36} {1,8}" -f $_.Name, $_.Length }
"TEXTURES_OK"
