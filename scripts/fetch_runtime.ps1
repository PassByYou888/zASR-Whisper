<#
.SYNOPSIS
  Copy the four LingoFuse native DLLs into deploy\ for zASR-Whisper.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\fetch_runtime.ps1 -Source '<lingofuse-root>\Binary'
#>
param(
    [Parameter(Mandatory = $true)][string]$Source
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$deploy = Join-Path $root 'deploy'
New-Item -ItemType Directory -Force -Path $deploy | Out-Null
$files = @('LingoFuse64.dll', 'z_ipc_64.dll', 'mimalloc64.dll', 'mimalloc-redirect.dll')
foreach ($name in $files) {
    $src = Join-Path $Source $name
    if (-not (Test-Path -LiteralPath $src)) { throw "Missing runtime file: $src" }
    Copy-Item -LiteralPath $src -Destination (Join-Path $deploy $name) -Force
    Write-Host "copied $name"
}
Write-Host "LingoFuse runtime ready in $deploy"