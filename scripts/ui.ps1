#!/usr/bin/env pwsh

# Install a bunch of applications using Winget.
# Kept roughly in parity with the Brewfile (macOS); mac-only casks are mapped to
# Windows equivalents in comments. CLI tooling for WSL comes from the Brewfile.

if (-NOT ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator"))
{
  Write-Warning "Please run as administrator"
  break
}

try
{
  $null = winget --version
} catch
{
  Write-Error "Winget is not installed. Please install the App Installer from the Microsoft Store."
  exit 1
}

# See more at https://winstall.app
$apps = @(
  # Core Windows Utilities
  "Microsoft.PowerShell"
  "Microsoft.WindowsTerminal"
  "Microsoft.WSL"
  "Canonical.Ubuntu"

  # Utilities
  "7zip.7zip"                   # the-unarchiver
  "AutoHotkey.AutoHotkey"       # karabiner-elements
  "Microsoft.PowerToys"         # rectangle (FancyZones), alfred (Command Palette)
  "xanderfrangos.twinkletray"   # monitorcontrol
  "Calibre.Calibre"
  "WinDirStat.WinDirStat"
  "DominikReichl.KeePass"
  "JanDeDobbeleer.OhMyPosh"

  # Command line tools (native Windows; WSL gets the full Brewfile)
  "Git.Git"
  "GitHub.cli"
  "vim.vim"
  "SQLite.SQLite"
  "QPDF.QPDF"
  "Kitware.CMake"
  "BurntSushi.ripgrep.MSVC"
  "sharkdp.fd"
  "sharkdp.bat"
  "junegunn.fzf"
  "jqlang.jq"
  "eza-community.eza"
  "JesseDuffield.lazygit"
  "dandavison.delta"
  "ajeetdsouza.zoxide"
  "Gyan.FFmpeg"
  "Ookla.Speedtest.CLI"

  # Development
  "Microsoft.VisualStudioCode"
  "ZedIndustries.Zed"
  "CoreyButler.NVMforWindows"
  "astral-sh.uv"
  "Rustlang.Rustup"
  "Microsoft.VisualStudio.2022.BuildTools" # MSVC linker for Rust
  "Docker.DockerDesktop"
  "Tailscale.Tailscale"
  # Coding agents. Claude Code uses its native installer (~/.local/bin/claude)
  "Anthropic.Claude"
  "OpenAI.Codex"
  "OpenAI.ChatGPT"

  # Browsers and Communication
  "Mozilla.Firefox"
  "Google.Chrome"
  "SlackTechnologies.Slack"
  "Discord.Discord"
  "Zoom.Zoom"
  "Mozilla.Thunderbird"

  # Media and File Management
  "DupeGuru.DupeGuru"
  "FlorianHeidenreich.Mp3tag"
  "VideoLAN.VLC"
  "GIMP.GIMP"
  "darktable.darktable"
  "RawTherapee.RawTherapee"
  "IrfanSkiljan.IrfanView"
  "HandBrake.HandBrake"
  "OBSProject.OBSStudio"
  "Spotify.Spotify"
  "Automattic.PocketCasts"
  "SumatraPDF.SumatraPDF"       # skim

  # Office and Productivity
  "Notion.Notion"
  "Notion.NotionCalendar"
  "LinearOrbit.Linear"
  "Figma.Figma"
  "Beeper.Beeper"
  "ColdTurkeySoftware.ColdTurkeyBlocker"
  "Logitech.OptionsPlus"
  "Logitech.GHUB"
  "Garmin.Express"
  "TheDocumentFoundation.LibreOffice"
  "Notepad++.Notepad++"
  "flux.flux"

  # Cloud Storage
  "Dropbox.Dropbox"
  "Google.GoogleDrive"
  "Nextcloud.NextcloudDesktop"

  # VPN and Downloads
  "PrivateInternetAccess.PrivateInternetAccess"
  "MullvadVPN.MullvadVPN"
  "qBittorrent.qBittorrent"

  # Gaming
  "Valve.Steam"
  "EpicGames.EpicGamesLauncher"
  "GOG.Galaxy"
)

foreach ($app in $apps)
{
  Write-Host "Installing $app..." -ForegroundColor Green
  winget install --id $app --exact --accept-source-agreements --accept-package-agreements -h
}

# Rex (terminal multiplexer, superlogical.com) ships from its own winget source.
# Config lives in config/rex.
if (-not (winget source list | Select-String -Pattern '^rex\s'))
{
  Write-Host "Adding rex winget source..." -ForegroundColor Green
  winget source add --name rex --arg https://pkgs.superlogical.com/rex/winget --type Microsoft.Rest --explicit --accept-source-agreements
}
Write-Host "Installing Superlogical.RexServer..." -ForegroundColor Green
winget install --id Superlogical.RexServer --exact --source rex --installer-type msi --accept-source-agreements --accept-package-agreements -h

Write-Host "Installation complete!" -ForegroundColor Green
Write-Host "Note: Some applications may require a system restart to complete installation." -ForegroundColor Yellow
