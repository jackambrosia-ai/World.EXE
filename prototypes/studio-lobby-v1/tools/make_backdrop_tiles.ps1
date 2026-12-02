# Studio Lobby v1: grade the city-only render to the through-the-window look of v5e and split it into two 1024x1024
# tiles (Roblox images are capped at 1024 px). Curve: out = 255 * (c/255)^Gamma per channel - darkens the sky and
# building faces strongly while the lit windows and signs (near 255) stay bright.
param([string]$Src = "C:\WORLD.EXE-Art\Studio\BedroomLobby\textures\source\city_backdrop_2048.png",
      [string]$Out = "C:\WORLD.EXE-Art\Studio\BedroomLobby\textures\upload", [double]$Gamma = 1.8)
Add-Type -AssemblyName System.Drawing
$b = [System.Drawing.Bitmap]::FromFile($Src)
$lut = New-Object int[] 256
for ($i = 0; $i -lt 256; $i++) { $lut[$i] = [int][math]::Round(255 * [math]::Pow($i / 255.0, $Gamma)) }
$rect = New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height
$data = $b.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadWrite, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$bytes = New-Object byte[] ($data.Stride * $b.Height)
[System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
for ($k = 0; $k -lt $bytes.Length; $k++) { $bytes[$k] = [byte]$lut[$bytes[$k]] }
[System.Runtime.InteropServices.Marshal]::Copy($bytes, 0, $data.Scan0, $bytes.Length)
$b.UnlockBits($data)
$b.Save(($Src -replace '\.png$', '_graded.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$h = $b.Height; $half = [int]($b.Width / 2)
foreach ($t in @(@("L", 0), @("R", $half))) {
    $tile = $b.Clone((New-Object System.Drawing.Rectangle $t[1], 0, $half, $h), [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $tile.Save("$Out\lobby_city_backdrop_$($t[0]).png", [System.Drawing.Imaging.ImageFormat]::Png); $tile.Dispose()
}
$b.Dispose()
Get-ChildItem "$Out\lobby_city_backdrop_*.png" | ForEach-Object { "{0} {1}" -f $_.Name, $_.Length }
"TILES_OK"
