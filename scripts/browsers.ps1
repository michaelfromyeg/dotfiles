#!/usr/bin/env pwsh

# Firefox and Chrome settings and extensions, from ../browsers:
#   - firefox.json and chrome.json: policies (no telemetry, sponsored content
#     or encrypted DNS; that last one would get around the homelab's Pi-hole)
#   - extensions: one list for both browsers, installed via policy
#   - Betterfox's user.js (pinned below) in every Firefox profile
# Then lists installed extensions that aren't in the list.
#   browsers.ps1           apply (admin: policies are machine-wide)
#   browsers.ps1 -DryRun   only report; no admin needed
# macOS and Linux: scripts/browsers.sh. Chrome shows "Managed by your
# organization" once any policy is set; that's these.
# Stays Windows PowerShell 5.1-compatible: run.sh launches it with powershell.exe.

param(
  [switch]$DryRun
)

# Betterfox (github.com/yokoffing/Betterfox): a user.js of performance and
# privacy prefs. Tags follow Firefox releases. To upgrade, pick a tag and put
# the sha256 of its user.js here and in browsers.sh.
$betterfoxVersion = '154.0'
$betterfoxSha256 = '38a971c7b15225987baf26dd98b884bfb114531b4f6a8f2e0e281fb0352d5240'

$browsers = Join-Path $PSScriptRoot "..\browsers"

function Write-Step($msg, $color = "Green") { Write-Host "[browsers] $msg" -ForegroundColor $color }

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")
if (-not $isAdmin -and -not $DryRun)
{
  Write-Warning "Please run as administrator (or pass -DryRun)"
  exit 1
}

# Without a BOM: Windows PowerShell's UTF8 encoding adds one.
function Write-Utf8File($path, $text)
{
  [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding $false))
}

# --- The extension list ------------------------------------------------------

$extensions = @()
$ignored = @()
Get-Content (Join-Path $browsers "extensions") -Encoding UTF8 | ForEach-Object { ($_ -replace '(^|\s)#.*$', '').Trim() } | Where-Object { $_ } | ForEach-Object {
  $f = $_ -split '\s+'
  if ($f[0] -eq 'ignore') { $ignored += $f[1]; return }
  if ($f.Count -ne 4) { Write-Error "browsers/extensions: expected 4 columns: $_"; exit 1 }
  $extensions += [pscustomobject]@{ Name = $f[0]; Firefox = $f[1]; Slug = $f[2]; Chrome = $f[3] }
}

# --- Firefox -----------------------------------------------------------------

$firefoxDir = Join-Path $env:ProgramFiles "Mozilla Firefox"
if (Test-Path (Join-Path $firefoxDir "firefox.exe"))
{
  $policies = Get-Content (Join-Path $browsers "firefox.json") -Raw -Encoding UTF8 | ConvertFrom-Json
  $settings = [ordered]@{}
  foreach ($e in $extensions | Where-Object { $_.Firefox -ne '-' })
  {
    $settings[$e.Firefox] = [ordered]@{
      installation_mode = 'normal_installed'
      install_url = "https://addons.mozilla.org/firefox/downloads/latest/$($e.Slug)/latest.xpi"
    }
  }
  $policies.policies | Add-Member -NotePropertyName ExtensionSettings -NotePropertyValue $settings
  $json = $policies | ConvertTo-Json -Depth 10
  $target = Join-Path $firefoxDir "distribution\policies.json"
  $current = if (Test-Path $target) { [IO.File]::ReadAllText($target) } else { '' }
  if ($current -ne $json)
  {
    Write-Step "Writing $target"
    if (-not $DryRun)
    {
      New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
      Write-Utf8File $target $json
    }
  }

  # Betterfox, into every profile that has been used (has prefs.js).
  $profiles = @(Get-ChildItem (Join-Path $env:APPDATA "Mozilla\Firefox\Profiles") -Directory -ErrorAction SilentlyContinue |
      Where-Object { Test-Path (Join-Path $_.FullName "prefs.js") })
  $stale = @($profiles | Where-Object {
      $userJs = Join-Path $_.FullName "user.js"
      -not (Test-Path $userJs) -or (Get-FileHash -Algorithm SHA256 $userJs).Hash -ne $betterfoxSha256
    })
  if ($stale)
  {
    $cache = Join-Path $env:LOCALAPPDATA "dotfiles\betterfox"
    $source = Join-Path $cache "user-$betterfoxVersion.js"
    if (-not (Test-Path $source) -and -not $DryRun)
    {
      Write-Step "Downloading Betterfox $betterfoxVersion..."
      New-Item -ItemType Directory -Force $cache | Out-Null
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      $ProgressPreference = 'SilentlyContinue'
      Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/yokoffing/Betterfox/$betterfoxVersion/user.js" -OutFile $source
      $actual = (Get-FileHash -Algorithm SHA256 $source).Hash
      if ($actual -ne $betterfoxSha256)
      {
        Remove-Item $source
        Write-Error "Betterfox user.js checksum mismatch: expected $betterfoxSha256, got $actual"
        exit 1
      }
    }
    foreach ($p in $stale)
    {
      Write-Step "Betterfox $betterfoxVersion -> $($p.Name)\user.js (applies on Firefox's next start)"
      if (-not $DryRun) { Copy-Item $source (Join-Path $p.FullName "user.js") -Force }
    }
  }
} else
{
  Write-Step "Firefox isn't installed; skipping it" "Yellow"
}

# --- Chrome ------------------------------------------------------------------

# This script owns the Chrome policy key: values it doesn't set are removed,
# so deleting a policy from chrome.json takes effect.
$chromeKey = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
$desired = [ordered]@{}
(Get-Content (Join-Path $browsers "chrome.json") -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $desired[$_.Name] = $_.Value }
$chromeSettings = [ordered]@{}
foreach ($e in $extensions | Where-Object { $_.Chrome -ne '-' })
{
  $chromeSettings[$e.Chrome] = [ordered]@{
    installation_mode = 'normal_installed'
    update_url = 'https://clients2.google.com/service/update2/crx'
  }
}
$desired['ExtensionSettings'] = $chromeSettings

$existing = Get-ItemProperty $chromeKey -ErrorAction SilentlyContinue
foreach ($name in $desired.Keys)
{
  $value = $desired[$name]
  # Registry types: booleans and integers are DWORDs; dictionaries are JSON strings.
  if ($value -is [bool]) { $type = 'DWord'; $data = [int]$value }
  elseif ($value -is [int] -or $value -is [long]) { $type = 'DWord'; $data = [int]$value }
  elseif ($value -is [string]) { $type = 'String'; $data = $value }
  else { $type = 'String'; $data = $value | ConvertTo-Json -Depth 10 -Compress }
  if ($existing -and $existing.PSObject.Properties[$name] -and "$($existing.$name)" -eq "$data") { continue }
  Write-Step "Chrome policy $name = $data"
  if ($DryRun) { continue }
  if (-not (Test-Path $chromeKey)) { New-Item -Path $chromeKey -Force | Out-Null }
  New-ItemProperty -Path $chromeKey -Name $name -PropertyType $type -Value $data -Force | Out-Null
}
if ($existing)
{
  $existing.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' -and -not $desired.Contains($_.Name) } | ForEach-Object {
    Write-Step "Removing Chrome policy $($_.Name) (not in chrome.json)"
    if (-not $DryRun) { Remove-ItemProperty -Path $chromeKey -Name $_.Name }
  }
}

# --- Drift: installed but not listed -----------------------------------------

$known = @($extensions | ForEach-Object { $_.Firefox; $_.Chrome }) + $ignored
$extra = @()
Get-ChildItem (Join-Path $env:APPDATA "Mozilla\Firefox\Profiles") -Directory -ErrorAction SilentlyContinue | ForEach-Object {
  $file = Join-Path $_.FullName "extensions.json"
  if (-not (Test-Path $file)) { return }
  (Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json).addons | Where-Object { $_.location -eq 'app-profile' -and $known -notcontains $_.id } |
    ForEach-Object { $extra += "Firefox: $($_.defaultLocale.name) ($($_.id))" }
}
Get-ChildItem (Join-Path $env:LOCALAPPDATA "Google\Chrome\User Data") -Directory -ErrorAction SilentlyContinue | ForEach-Object {
  $file = Join-Path $_.FullName "Secure Preferences"
  if (-not (Test-Path $file)) { return }
  $all = (Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json).extensions.settings
  if (-not $all) { return }
  # Location 1 is the Web Store, 4 an unpacked extension; the rest are Chrome's own.
  $all.PSObject.Properties | Where-Object { $_.Value.location -in 1, 4 -and $known -notcontains $_.Name } |
    ForEach-Object { $extra += "Chrome: $($_.Value.manifest.name) ($($_.Name))" }
}
if ($extra)
{
  Write-Step "Installed but not in browsers/extensions:" "Yellow"
  $extra | Sort-Object -Unique | ForEach-Object { Write-Host "  $_" }
  Write-Step "Add them to browsers/extensions (both browsers), ignore them there, or remove them." "Yellow"
}
