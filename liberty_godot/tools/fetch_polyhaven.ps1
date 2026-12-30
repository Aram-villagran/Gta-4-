# Descarga las texturas PBR y los cielos .hdr CC0 de Poly Haven que usa el corredor.
# Uso: powershell -ExecutionPolicy Bypass -File liberty_godot/tools/fetch_polyhaven.ps1
# Después: godot --path liberty_godot --resolution 64x64 --script res://tools/bake_world_textures.gd (con ventana: en headless el recurso sale vacío)
# Los .jpg quedan en assets/pbr/src (ignorados por git y por Godot): el juego solo usa
# los arreglos horneados. Si falta alguno, el horneador pone un sustituto procedural.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'
$agent = 'open-world-game-asset-fetch/1.0'
$root = Split-Path -Parent $PSScriptRoot
$pbr = Join-Path $root 'assets\pbr\src'
$hdri = Join-Path $root 'assets\hdri'
New-Item -ItemType Directory -Force $pbr, $hdri | Out-Null
$failed = 0

function Get-Checked($file, $path) {
    if ((Test-Path $path) -and (Get-FileHash $path -Algorithm MD5).Hash -eq $file.md5) { return }
    Invoke-WebRequest -Uri $file.url -OutFile $path -UserAgent $agent -UseBasicParsing
    if ((Get-FileHash $path -Algorithm MD5).Hash -ne $file.md5) { throw "MD5 distinto: $path" }
}

$textures = 'asphalt_02', 'concrete_pavement', 'concrete_floor_worn_001', 'gravelly_sand',
    'brown_mud_dry', 'rock_face_03', 'sandstone_blocks_08', 'painted_plaster_wall',
    'red_bricks_04', 'brick_wall_003', 'painted_metal_shutter', 'corrugated_iron',
    'clay_roof_tiles_02', 'cliff_side', 'beige_wall_001'
foreach ($id in $textures) {
    try {
        $files = Invoke-RestMethod -Uri "https://api.polyhaven.com/files/$id" -UserAgent $agent
        foreach ($map in 'Diffuse', 'nor_gl', 'arm') {
            Get-Checked $files.$map.'1k'.jpg (Join-Path $pbr "${id}_$map.jpg")
        }
        "OK $id"
    } catch { $failed++; "AVISO $id`: $_" }
}

$skies = @{ 'kloofendal_48d_partly_cloudy_puresky' = '4k'; 'qwantani_dusk_2_puresky' = '2k'
    'qwantani_night_puresky' = '2k' }
foreach ($id in $skies.Keys) {
    try {
        $files = Invoke-RestMethod -Uri "https://api.polyhaven.com/files/$id" -UserAgent $agent
        Get-Checked $files.hdri.($skies[$id]).hdr (Join-Path $hdri "$id.hdr")
        "OK $id"
    } catch { $failed++; "AVISO $id`: $_" }
}
"Descargas con aviso: $failed"
