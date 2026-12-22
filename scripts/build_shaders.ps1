# Compila los shaders de qml/ (*.frag, *.vert) a .qsb junto a cada fuente.
# Los .qsb se versionan: la app y qmltestrunner los cargan como cualquier archivo de qml/
# (crates/app/ui/build.rs los empaqueta en qrc). Correr tras editar un shader.
[CmdletBinding()]
param([string]$QtBin = 'C:\Qt\6.10.3\msvc2022_64\bin')

$ErrorActionPreference = 'Stop'
$qsb = Join-Path $QtBin 'qsb.exe'
if (-not (Test-Path $qsb)) { throw "No se encontró qsb en $qsb" }
# fxc (SDK de Windows) deja los shaders ya compilados para Direct3D. Sin él, el equipo del usuario
# los compila al abrir la vista por primera vez: 1,5 s de pantalla quieta en «Reproduciendo ahora».
$fxc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\fxc.exe" -ErrorAction SilentlyContinue |
    Sort-Object FullName | Select-Object -Last 1
if (-not $fxc) { throw 'No se encontró fxc.exe: instala el SDK de Windows 10/11' }
$env:PATH = "$($fxc.DirectoryName);$env:PATH"
$root = Join-Path $PSScriptRoot '..\qml'
$sources = Get-ChildItem $root -Recurse -File -Include *.frag, *.vert
foreach ($src in $sources) {
    $out = "$($src.FullName).qsb"
    # --qt6: GLSL 100es/120/150, HLSL 50 y MSL 12, lo que pide Qt Quick en cada backend.
    # -c: el HLSL va como bytecode (DXBC).
    & $qsb --qt6 -c -o $out $src.FullName
    if ($LASTEXITCODE -ne 0) { throw "qsb falló con $($src.Name)" }
    Write-Host "ok $($src.Name) -> $([IO.Path]::GetFileName($out))"
}
