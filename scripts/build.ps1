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

$cmake = Find-Tool 'cmake' (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages\Kitware.CMake_Microsoft.Winget.Source_8wekyb3d8bbwe\cmake-4.4.4-windows-x86_64\bin\cmake.exe')
$ctest = Join-Path (Split-Path -Parent $cmake) 'ctest.exe'

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path $vswhere)) {
  throw 'No se encontró vswhere.exe. Instala Visual Studio 2026 con el workload de C++.'
}

$vcPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vcPath) {
  throw "Visual Studio no tiene el workload 'Desarrollo para el escritorio con C++'. Ábrelo en Visual Studio Installer y añádelo."
}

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
  Write-Host '== Configurando ==' -ForegroundColor Cyan
  & $cmake --preset windows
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
