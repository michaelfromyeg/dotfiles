#!/usr/bin/env pwsh

# Install the apps in ../Wingetfile with winget: the Windows `brew bundle`.
#   ui.ps1            install missing apps, then list installed winget
#                     packages that aren't in the Wingetfile
#   ui.ps1 -Cleanup   ...and uninstall those
#   ui.ps1 -DryRun    only report; no admin needed
# Stays Windows PowerShell 5.1-compatible: run.sh launches it with powershell.exe.

param(
  [switch]$Cleanup,
  [switch]$DryRun
)

$wingetfile = Join-Path $PSScriptRoot "..\Wingetfile"

# Installed winget packages that are deliberately not in the Wingetfile:
# runtimes, Windows built-ins, and dependencies other apps pull in. Regexes,
# matched against the package ID.
$ignore = @(
  '^Microsoft\.(AppInstaller|CLRTypesSQLServer|DotNet|Edge|GameInput|OneDrive|Outlook|UI\.Xaml|VCLibs|VCRedist|WindowsAppRuntime)'
  '^Nvidia\.PhysX$'              # NVIDIA driver
  '^Apple\.Bonjour$'             # pulled in by other installers
)

function Write-Step($msg, $color = "Green") { Write-Host "[ui] $msg" -ForegroundColor $color }

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")
if (-not $isAdmin -and -not $DryRun)
{
  Write-Warning "Please run as administrator (or pass -DryRun)"
  exit 1
}

if (-not (Get-Command winget -ErrorAction SilentlyContinue))
{
  Write-Error "Winget is not installed. Please install the App Installer from the Microsoft Store."
  exit 1
}

# Parse the Wingetfile: "<id> [extra winget install args]  # comment", and
# "startup <regex>" allowlist lines. A comment starts at a `#` that begins the
# line or follows whitespace, so a `#` inside a word or regex is kept.
$lines = Get-Content $wingetfile | ForEach-Object { ($_ -replace '(^|\s)#.*$', '').Trim() } | Where-Object { $_ }
$startupAllow = @($lines | Where-Object { $_ -match '^startup\b' } | ForEach-Object { ($_ -replace '^startup\b', '').Trim() })
$packages = $lines | Where-Object { $_ -notmatch '^startup\b' } | ForEach-Object {
  $parts = $_ -split '\s+'
  [pscustomobject]@{ Id = $parts[0]; Args = @($parts | Select-Object -Skip 1) }
}

# A typo'd regex would otherwise fail every match and switch off what it was
# meant to keep.
foreach ($pattern in $startupAllow)
{
  try { $null = [regex]::new($pattern) } catch { Write-Error "Bad startup regex in Wingetfile: '$pattern'"; exit 1 }
  if (-not $pattern) { Write-Error "Empty startup line in Wingetfile"; exit 1 }
}

$failures = @()

# Rex ships from its own winget source; add it before anything asks for it.
if ($packages | Where-Object { $_.Args -contains 'rex' })
{
  if (-not (winget source list | Select-String -Pattern '^rex\s'))
  {
    Write-Step "Adding rex winget source..."
    if (-not $DryRun)
    {
      winget source add --name rex --arg https://pkgs.superlogical.com/rex/winget --type Microsoft.Rest --explicit --accept-source-agreements
    }
  }
}

# What's installed, by winget ID (only packages winget can match to a source).
function Get-InstalledIds
{
  $tmp = [IO.Path]::GetTempFileName()
  winget export -o $tmp --accept-source-agreements --disable-interactivity *> $null
  $ids = (Get-Content $tmp -Raw | ConvertFrom-Json).Sources | ForEach-Object { $_.Packages.PackageIdentifier }
  Remove-Item $tmp
  return $ids
}

Write-Step "Checking installed packages..."
$installed = Get-InstalledIds

foreach ($pkg in $packages)
{
  if ($installed -contains $pkg.Id) { continue }
  # export skips explicit sources (rex) and some older installs; ask directly.
  $sourceArgs = @()
  $i = [array]::IndexOf($pkg.Args, '--source')
  if ($i -ge 0) { $sourceArgs = @('--source', $pkg.Args[$i + 1]) }
  winget list --id $pkg.Id --exact @sourceArgs --accept-source-agreements --disable-interactivity *> $null
  if ($LASTEXITCODE -eq 0) { continue }
  Write-Step "Installing $($pkg.Id)..."
  if ($DryRun) { continue }
  $wingetArgs = @('install', '--id', $pkg.Id, '--exact', '--accept-source-agreements', '--accept-package-agreements', '-h') + $pkg.Args
  & winget @wingetArgs
  if ($LASTEXITCODE -ne 0) { $failures += "install $($pkg.Id)" }
}

# Drift: installed but undeclared (Brewfile parity: `brew bundle cleanup`).
$declared = $packages | ForEach-Object { $_.Id }
$extra = $installed | Sort-Object -Unique | Where-Object {
  $id = $_
  ($declared -notcontains $id) -and -not ($ignore | Where-Object { $id -match $_ })
}

if ($extra)
{
  Write-Step "Installed but not in the Wingetfile:" "Yellow"
  $extra | ForEach-Object { Write-Host "  $_" }
  if ($Cleanup -and -not $DryRun)
  {
    foreach ($id in $extra)
    {
      Write-Step "Uninstalling $id..."
      winget uninstall --id $id --exact --silent --accept-source-agreements --disable-interactivity
      if ($LASTEXITCODE -ne 0) { $failures += "uninstall $id" }
    }
  } else
  {
    Write-Step "Add them to the Wingetfile, or rerun with -Cleanup to uninstall them." "Yellow"
  }
}

# Startup: keep only the Wingetfile's `startup` allowlist, plus Windows' own
# entries below. Everything is turned off reversibly: Task Manager's Startup
# tab (or services.msc) turns any of it back on, until the next ui.ps1 run.
$startupBuiltin = @(
  '^SecurityHealth$'              # Defender tray icon
  '^RtkAudUService$'              # Realtek audio driver service
  '\\Program Files\\WSL\\'        # WSL service
  # Browser/app updaters run briefly and exit; turning them off stops security
  # updates. (LGHUB's "updater" stays resident, so it isn't listed.)
  'GoogleUpdater|EdgeUpdate'
)

function Test-StartupAllowed($name, $command)
{
  foreach ($pattern in ($startupAllow + $startupBuiltin))
  {
    if ($name -match $pattern -or $command -match $pattern) { return $true }
  }
  return $false
}

# StartupApproved holds Task Manager's on/off switch: first byte 2 = on, 3 = off.
$approvedRoot = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
$disabledBytes = [byte[]](3, 0, 0, 0) + [BitConverter]::GetBytes([DateTime]::Now.ToFileTime())

function Test-Approved($key, $name)
{
  # GetValue, not Get-ItemProperty -Name: that treats [ ] in names as wildcards.
  $item = Get-Item $key -ErrorAction SilentlyContinue
  $v = if ($item) { $item.GetValue($name) } else { $null }
  return -not ($v -and ($v[0] -band 1))
}

$entries = @()
$runKeys = @(
  @{ Key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKCU:\$approvedRoot\Run" }
  @{ Key = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKLM:\$approvedRoot\Run" }
  @{ Key = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKLM:\$approvedRoot\Run32" }
)
foreach ($rk in $runKeys)
{
  $key = Get-Item $rk.Key -ErrorAction SilentlyContinue
  if (-not $key) { continue }
  foreach ($name in $key.GetValueNames())
  {
    $entries += [pscustomobject]@{ Kind = 'Run'; Name = $name; Command = "$($key.GetValue($name))"; Approved = $rk.Approved }
  }
}
$folders = @(
  @{ Path = [Environment]::GetFolderPath('Startup'); Approved = "HKCU:\$approvedRoot\StartupFolder" }
  @{ Path = [Environment]::GetFolderPath('CommonStartup'); Approved = "HKLM:\$approvedRoot\StartupFolder" }
)
foreach ($f in $folders)
{
  Get-ChildItem $f.Path -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' } | ForEach-Object {
    $entries += [pscustomobject]@{ Kind = 'Folder'; Name = $_.Name; Command = $_.FullName; Approved = $f.Approved }
  }
}

foreach ($e in $entries)
{
  if (-not (Test-Approved $e.Approved $e.Name) -or (Test-StartupAllowed $e.Name $e.Command)) { continue }
  Write-Step "Disabling startup ($($e.Kind)): $($e.Name)" "Yellow"
  if ($DryRun) { continue }
  if (-not (Test-Path $e.Approved)) { New-Item $e.Approved -Force | Out-Null }
  Set-ItemProperty $e.Approved -Name $e.Name -Value $disabledBytes -Type Binary
}

# Store (MSIX) apps' startup tasks: State 2 = on, 1 = turned off by the user.
$appData = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
Get-ChildItem $appData -ErrorAction SilentlyContinue | ForEach-Object {
  $package = $_.PSChildName
  Get-ChildItem $_.PSPath -ErrorAction SilentlyContinue | Where-Object { $_.GetValue('State') -eq 2 } | ForEach-Object {
    if (Test-StartupAllowed $package $_.PSChildName) { return }
    Write-Step "Disabling startup (Store app): $package" "Yellow"
    if (-not $DryRun) { Set-ItemProperty $_.PSPath -Name State -Value 1 -Type DWord }
  }
}

# Third-party scheduled tasks that run at logon or boot.
Get-ScheduledTask | Where-Object {
  # Settings.Enabled, not State: a disabled task still running reports "Running".
  $_.Settings.Enabled -and $_.TaskPath -notlike '\Microsoft\*' -and
  ($_.Triggers | Where-Object { $_.CimClass.CimClassName -match 'Logon|Boot' })
} | ForEach-Object {
  $command = ($_.Actions | ForEach-Object { $_.Execute }) -join ' '
  if (Test-StartupAllowed "$($_.TaskPath)$($_.TaskName)" $command) { return }
  Write-Step "Disabling startup (scheduled task): $($_.TaskPath)$($_.TaskName)" "Yellow"
  if (-not $DryRun) { $_ | Disable-ScheduledTask | Out-Null }
}

# Third-party auto-start services go to Manual: the app can still start them.
# Windows' own are left alone: anything under C:\Windows, or whose executable
# Microsoft signed (Update Health Tools, Office ClickToRun, Defender ATP, ...).
function Test-MicrosoftSigned($pathName)
{
  $exe = if ($pathName -match '^\s*"([^"]+)"') { $Matches[1] } elseif ($pathName -match '^\s*(.+?\.exe)\b') { $Matches[1] } else { $pathName }
  if (-not (Test-Path -LiteralPath $exe)) { return $false }
  $signer = (Get-AuthenticodeSignature -LiteralPath $exe).SignerCertificate
  return ($signer -and $signer.Subject -match 'O=Microsoft Corporation')
}

Get-CimInstance Win32_Service | Where-Object {
  $_.StartMode -eq 'Auto' -and $_.PathName -and $_.PathName -notmatch '\\Windows\\'
} | ForEach-Object {
  if (Test-StartupAllowed $_.DisplayName $_.PathName) { return }
  if (Test-MicrosoftSigned $_.PathName) { return }
  Write-Step "Setting service to Manual: $($_.DisplayName)" "Yellow"
  if (-not $DryRun) { Set-Service -Name $_.Name -StartupType Manual }
}

# Tailscale stays connected: the homelab Pi-hole's social media schedule only
# applies while DNS goes through the tailnet. Disconnecting still works, but
# asks for a reason (logged in the admin console). Needs Tailscale 1.84+.
# https://tailscale.com/kb/1315/mdm-keys
$tailscalePolicyKey = 'HKLM:\SOFTWARE\Policies\Tailscale'
$tailscalePolicies = @('AlwaysOn.Enabled', 'AlwaysOn.OverrideWithReason')
$tailscalePolicyItem = Get-Item $tailscalePolicyKey -ErrorAction SilentlyContinue
$tailscalePoliciesMissing = @($tailscalePolicies | Where-Object { -not $tailscalePolicyItem -or $tailscalePolicyItem.GetValue($_) -ne 1 })
if ($tailscalePoliciesMissing)
{
  Write-Step "Setting Tailscale policy: $($tailscalePoliciesMissing -join ', ')" "Yellow"
  if (-not $DryRun)
  {
    if (-not $tailscalePolicyItem) { New-Item $tailscalePolicyKey -Force | Out-Null }
    foreach ($name in $tailscalePoliciesMissing) { Set-ItemProperty $tailscalePolicyKey -Name $name -Value 1 -Type DWord }
    # Hand-made registry values aren't picked up until the client is told.
    if (Get-Command tailscale -ErrorAction SilentlyContinue) { tailscale syspolicy reload | Out-Null }
  }
}

if ($failures)
{
  Write-Step "Failed: $($failures -join ', ')" "Red"
  exit 1
}

Write-Step "Done. Some applications may need a restart to finish installing."
