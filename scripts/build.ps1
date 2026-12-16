<#
.SYNOPSIS
  Compila LIBERTY sin depender del PATH del sistema.

.DESCRIPTION
  Localiza CMake, verifica que Visual Studio tenga el workload de C++ y
  configura VCPKG_ROOT si es necesario. Después configura, compila y,
  opcionalmente, ejecuta los tests.

.EXAMPLE
  .\scripts\build.ps1

.EXAMPLE
  .\scripts\build.ps1 -Configuration Release -Test
#>
[CmdletBinding()]
param(
  [ValidateSet('Debug', 'Release')]
  [string]$Configuration = 'Debug',
  [switch]$Test,
  [switch]$Clean
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$buildDir = Join-Path $projectRoot 'out\build\windows'

function Find-Tool {
  param([string]$Name, [string]$Fallback)
  $command = Get-Command $Name -ErrorAction SilentlyContinue
  if ($command) { return $command.Source }
  if ($Fallback -and (Test-Path $Fallback)) { return $Fallback }
  throw "No se encontró '$Name'. Instálalo o añade su ruta al PATH."
}

function Find-CMake {
  $command = Get-Command 'cmake' -ErrorAction SilentlyContinue
  if ($command) { return $command.Source }
  $wingetRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages\Kitware.CMake_Microsoft.Winget.Source_8wekyb3d8bbwe'
  $found = Get-ChildItem -Path $wingetRoot -Filter 'cmake.exe' -Recurse -ErrorAction SilentlyContinue |
    Select-Object -First 1
  if ($found) { return $found.FullName }
  throw "No se encontró 'cmake'. Instálalo o añade su ruta al PATH."
}

$cmake = Find-CMake
$ctest = Join-Path (Split-Path -Parent $cmake) 'ctest.exe'

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path $vswhere)) {
  throw 'No se encontró vswhere.exe. Instala Visual Studio con el workload de C++.'
}

$vcPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vcPath) {
  throw "Visual Studio no tiene el workload 'Desarrollo para el escritorio con C++'. Ábrelo en Visual Studio Installer y añádelo."
}

# El nombre del generador de CMake cambia con la versión mayor de Visual
# Studio (17 -> 2022, 18 -> 2026, ...); se detecta en vez de fijarlo, para no
# romper al instalar una versión nueva.
$vsVersion = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property catalog_productLineVersion
$vsMajor = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationVersion
$vsMajor = ($vsMajor -split '\.')[0]
$generator = "Visual Studio $vsMajor $vsVersion"

if (-not $env:VCPKG_ROOT) {
  $candidate = Join-Path $env:USERPROFILE 'vcpkg'
  if (Test-Path (Join-Path $candidate 'vcpkg.exe')) {
    $env:VCPKG_ROOT = $candidate
  } else {
    throw "Define VCPKG_ROOT o clona vcpkg en $candidate."
  }
}

if ($Clean -and (Test-Path $buildDir)) {
  Remove-Item -Recurse -Force $buildDir
}

Push-Location $projectRoot
try {
  Write-Host "== Configurando ($generator) ==" -ForegroundColor Cyan
  & $cmake --preset windows -G $generator
  if ($LASTEXITCODE -ne 0) { throw 'La configuración falló.' }

  Write-Host '== Compilando ==' -ForegroundColor Cyan
  & $cmake --build --preset $Configuration.ToLower()
  if ($LASTEXITCODE -ne 0) { throw 'La compilación falló.' }

  if ($Test) {
    Write-Host '== Tests ==' -ForegroundColor Cyan
    & $ctest --preset $Configuration.ToLower()
    if ($LASTEXITCODE -ne 0) { throw 'Los tests fallaron.' }
  }
}
finally {
  Pop-Location
}

Write-Host 'OK' -ForegroundColor Green
