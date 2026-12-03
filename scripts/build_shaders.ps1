# Compila los shaders de qml/ (*.frag, *.vert) a .qsb junto a cada fuente.
# Los .qsb se versionan: la app y qmltestrunner los cargan como cualquier archivo de qml/
# (crates/app/ui/build.rs los empaqueta en qrc). Correr tras editar un shader.
[CmdletBinding()]
param([string]$QtBin = 'C:\Qt\6.10.3\msvc2022_64\bin')

$ErrorActionPreference = 'Stop'
$qsb = Join-Path $QtBin 'qsb.exe'
if (-not (Test-Path $qsb)) { throw "No se encontró qsb en $qsb" }
$root = Join-Path $PSScriptRoot '..\qml'
$sources = Get-ChildItem $root -Recurse -File -Include *.frag, *.vert
foreach ($src in $sources) {
    $out = "$($src.FullName).qsb"
    # --qt6: GLSL 100es/120/150, HLSL 50 y MSL 12, lo que pide Qt Quick en cada backend.
    & $qsb --qt6 -o $out $src.FullName
    if ($LASTEXITCODE -ne 0) { throw "qsb falló con $($src.Name)" }
    Write-Host "ok $($src.Name) -> $([IO.Path]::GetFileName($out))"
}
