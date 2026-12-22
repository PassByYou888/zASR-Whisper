<#
.SYNOPSIS
  Run one in-process transcription self-test with zASR-Whisper (no LingoFuse mesh needed).
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\run_selftest.ps1 -LabRoot '<data-root>' -Audio 'samples\en.mp3' -Language en
#>
param(
    [string]$Python = $(if ($env:ASR_SERVICE_PYTHON) { $env:ASR_SERVICE_PYTHON } else { 'python' }),
    [string]$LabRoot = $env:ASR_LAB_ROOT,
    [Parameter(Mandatory = $true)][string]$Audio,
    [string]$Language = 'auto',
    [ValidateSet('auto', 'cpu', 'cuda')][string]$Device = 'auto',
    [switch]$NoItn
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $LabRoot) { throw 'Pass -LabRoot or set ASR_LAB_ROOT' }
$env:ASR_LAB_ROOT = (Resolve-Path -LiteralPath $LabRoot).Path
if ($Device -ne 'auto') { $env:ASR_DEVICE = $Device } else { Remove-Item Env:ASR_DEVICE -ErrorAction SilentlyContinue }
$argsList = @('-X', 'utf8', (Join-Path $root 'asr_lf_service.py'), '--selftest', '--audio', $Audio, '--language', $Language)
if ($NoItn) { $argsList += '--no-itn' }
& $Python @argsList
exit $LASTEXITCODE