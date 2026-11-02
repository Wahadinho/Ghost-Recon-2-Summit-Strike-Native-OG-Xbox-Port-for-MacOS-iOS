# Summit Strike port - make the release folder.
#   powershell -File tools\package.ps1 [-Version 0.1] [-WithGame | -Zip]
# Builds dist\SummitStrike-v<Version>\ from build\Release: the exe, LEEME /
# README, licences, and an empty game\ folder. -WithGame also copies
# build\Release\game (your own game files) in, for a ready-to-play copy --
# never publish that one. -Zip makes dist\SummitStrike-v<Version>.zip
# instead (no game files: what a GitHub release carries).
param([string]$Version = "0.1", [switch]$WithGame, [switch]$Zip)
$ErrorActionPreference = "Stop"
if ($WithGame -and $Zip) { throw "-WithGame and -Zip do not go together: a zip is for publishing" }
$root = Split-Path -Parent $PSScriptRoot
$rel  = Join-Path $root "build\Release"
$deps = Join-Path $root "build\_deps"
$out  = Join-Path $root "dist\SummitStrike-v$Version"
if ($Zip) {
    $zipPath = Join-Path $root "dist\SummitStrike-v$Version.zip"
    if (Test-Path $zipPath) { throw "$zipPath already exists: remove it first" }
    $out = Join-Path $root "dist\_stage\SummitStrike-v$Version"
}

if (-not (Test-Path (Join-Path $rel "summitstrike.exe"))) { throw "build\Release\summitstrike.exe not found: build first" }
if (Test-Path $out) { throw "$out already exists: remove it first" }
New-Item -ItemType Directory -Force -Path (Join-Path $out "game"), (Join-Path $out "licenses") | Out-Null

Copy-Item (Join-Path $rel "summitstrike.exe") $out
Copy-Item (Join-Path $root "THIRD_PARTY_NOTICES.md") $out
$lic = @{ "SDL2" = "sdl2-src\LICENSE.txt"; "Vulkan-Headers" = "vulkan_headers-src\LICENSE.md";
          "volk" = "volk-src\LICENSE.md"; "glslang" = "glslang-src\LICENSE.txt";
          "imgui" = "imgui-src\LICENSE.txt"; "SMAA" = "smaa-src\LICENSE.txt";
          "FidelityFX-FSR" = "fsr1-src\license.txt" }
foreach ($k in $lic.Keys) { Copy-Item (Join-Path $deps $lic[$k]) (Join-Path $out "licenses\$k.txt") }
$tk = Join-Path $root "..\xboxrecomp"
Copy-Item (Join-Path $tk "LICENSE") (Join-Path $out "licenses\xboxrecomp.txt")
Copy-Item (Join-Path $tk "LICENSES\LGPL-2.1.txt") (Join-Path $out "licenses\LGPL-2.1.txt")

@"
Ghost Recon 2: Summit Strike - port nativo para PC v$Version / native PC port v$Version
==========================================================================================

ES
1. Copia el contenido completo de tu disco de Summit Strike (Xbox) --
   default.xbe y todas sus carpetas -- dentro de la carpeta game\.
2. Ejecuta summitstrike.exe. Esta carpeta se puede mover a donde quieras.
Requisitos: Windows 10/11 x64 y GPU con Vulkan 1.3.
Supr o Inicio: menu de opciones (ventana, resolucion interna, pantalla ancha
nativa, SMAA, FSR 1, nitidez, sonido, idioma, controles de teclado y raton...).
F11 o Alt+Enter: pantalla completa. F9: soltar / recapturar el raton.
Partidas guardadas, opciones (ss.ini), cache de shaders y logs:
%LOCALAPPDATA%\GhostRecon2SummitStrike

EN
1. Copy the whole contents of your Summit Strike Xbox disc -- default.xbe
   and all its folders -- into the game\ folder.
2. Run summitstrike.exe. This folder can be moved anywhere.
Requirements: Windows 10/11 x64 and a Vulkan 1.3 GPU.
Delete or Home: options menu (native widescreen, keyboard and mouse
controls...). F11 or Alt+Enter: fullscreen. F9: release / recapture the mouse.
Saves, options (ss.ini), shader cache and logs: %LOCALAPPDATA%\GhostRecon2SummitStrike

No game data is included. Ghost Recon 2 and Summit Strike are (c) Ubisoft /
Red Storm Entertainment; this project is not affiliated with them. Licences of
the components: THIRD_PARTY_NOTICES.md and licenses\.
"@ | Set-Content -Encoding utf8 (Join-Path $out "LEEME - README.txt")
"Copia aqui el contenido de tu disco de Summit Strike (default.xbe y sus carpetas).`r`nCopy the contents of your Summit Strike disc here (default.xbe and its folders)." |
    Set-Content -Encoding utf8 (Join-Path $out "game\PON_AQUI_EL_JUEGO - PUT_GAME_HERE.txt")

if ($WithGame) {
    Write-Host "copying game files (several GB)..."
    # Only the disc's files: not what the title writes into its D:\ (memory.log, CACHE\).
    robocopy (Join-Path $rel "game") (Join-Path $out "game") /E /NFL /NDL /NJH /NJS /XF *.log /XD CACHE | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE)" }
    Remove-Item (Join-Path $out "game\PON_AQUI_EL_JUEGO - PUT_GAME_HERE.txt")
}
if ($Zip) {
    Compress-Archive -Path $out -DestinationPath $zipPath
    Remove-Item -Recurse -Force (Join-Path $root "dist\_stage")
    $out = $zipPath
}
Write-Host "done: $out"
