#!/usr/bin/env pwsh

# Debloat Windows 11 with Win11Debloat (github.com/Raphire/Win11Debloat):
# turn off telemetry, ads, Copilot/Recall and widgets, and remove preinstalled
# Store apps. Runs again only when something could have changed: this list,
# the pinned version, or Windows itself (updates tend to undo some of it).
#   debloat.ps1           apply (admin)
#   debloat.ps1 -Force    apply even if nothing changed since the last run
#   debloat.ps1 -DryRun   preview with Win11Debloat's -WhatIf (still admin)
# Undo a tweak from Win11Debloat's GUI, or its registry backup under
# %LOCALAPPDATA%\Win11Debloat. Removed apps come back from the Microsoft Store.
# Stays Windows PowerShell 5.1-compatible: run.sh launches it with powershell.exe.

param(
  [switch]$DryRun,
  [switch]$Force
)

# Pinned release, checked against its SHA256SUMS. To upgrade: pick a tag from
# github.com/Raphire/Win11Debloat/releases and copy its Win11Debloat.zip line.
$version = '2026.12.09'
$sha256 = '6bf14f2dbb1a243ced370064f99a7f5505a5b31f05c7e9903611e475d0e2ed45'

# Tweaks: Win11Debloat's defaults (its Config/DefaultSettings.json, i.e.
# -RunDefaults), spelled out so a version bump can't change them silently.
# Every switch is listed on its wiki's "Command-line Interface" page.
$tweaks = @(
  'CreateRestorePoint'                 # skipped if one was made in the last 24h
  'DisableTelemetry'
  'DisableSuggestions'                 # tips and suggested content
  'DisableEdgeAds'
  'DisableLockscreenTips'
  'DisableBing'                        # web results in Start search
  'DisableStoreSearchSuggestions'
  'DisableCopilot'
  'DisableRecall'                      # also Click to Do
  'DisableAISvcAutoStart'
  'DisableWidgets'
  'HideChat'
  'ShowKnownFileExt'
  'Hide3dObjects'
  'DisableModernStandbyNetworking'
  # Removes Win11Debloat's default selection of Store apps (SelectedByDefault
  # in its Config/Apps.json: Bing apps, Clipchamp, Teams, Solitaire, Sticky
  # Notes, To Do, OneNote, Quick Assist, Store games and streaming apps).
  # Spotify's Store app is on it; the Wingetfile's Spotify.Spotify is a
  # separate install. To keep one, pass -Apps with an explicit list instead.
  'RemoveApps'
)

function Write-Step($msg, $color = "Green") { Write-Host "[debloat] $msg" -ForegroundColor $color }

$cache = Join-Path $env:LOCALAPPDATA "dotfiles\win11debloat"

# What the last successful run applied: version, tweaks, and Windows' build
# and patch level (UBR), which every Windows update bumps.
$stampFile = Join-Path $cache "applied"
$os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$stamp = "$version $($tweaks -join ',') $($os.CurrentBuild).$($os.UBR)"
if (-not $Force -and -not $DryRun -and (Test-Path $stampFile) -and (Get-Content $stampFile -Raw).Trim() -eq $stamp)
{
  Write-Step "Already applied to this Windows build; nothing to do (-Force reruns it)"
  exit 0
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")
if (-not $isAdmin)
{
  Write-Warning "Please run as administrator"
  exit 1
}

if ([Environment]::OSVersion.Version.Build -lt 22000)
{
  Write-Step "Not Windows 11; skipping." "Yellow"
  exit 0
}

$dir = Join-Path $cache "Win11Debloat-$version"
$entry = Join-Path $dir "Win11Debloat.ps1"

if (-not (Test-Path $entry))
{
  Write-Step "Downloading Win11Debloat $version..."
  New-Item -ItemType Directory -Force $cache | Out-Null
  $zip = Join-Path $cache "Win11Debloat-$version.zip"
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $ProgressPreference = 'SilentlyContinue'   # 5.1's progress bar slows downloads to a crawl
  Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/Raphire/Win11Debloat/releases/download/$version/Win11Debloat.zip" -OutFile $zip
  $actual = (Get-FileHash -Algorithm SHA256 $zip).Hash
  if ($actual -ne $sha256)
  {
    Remove-Item $zip
    Write-Error "Win11Debloat.zip checksum mismatch: expected $sha256, got $actual"
    exit 1
  }
  # The zip holds a Win11Debloat-<version> folder.
  Expand-Archive -Path $zip -DestinationPath $cache -Force
  Remove-Item $zip
  Get-ChildItem $dir -Recurse -File | Unblock-File
  # Drop older versions.
  Get-ChildItem $cache -Directory | Where-Object { $_.Name -ne "Win11Debloat-$version" } | Remove-Item -Recurse -Force
}

$debloatArgs = @{ Silent = $true }
foreach ($tweak in $tweaks) { $debloatArgs[$tweak] = $true }
if ($DryRun) { $debloatArgs['WhatIf'] = $true }

Write-Step "Running Win11Debloat $version$(if ($DryRun) { ' (dry run)' })..."
& $entry @debloatArgs
if ($? -and -not $DryRun) { Set-Content $stampFile $stamp }
