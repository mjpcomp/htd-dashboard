<#
.SYNOPSIS
  Installs the official HopToDesk client on a Windows PC and enrolls it with your own dashboard.

.DESCRIPTION
  1. Writes api.json to C:\ProgramData\HopToDesk\config, from a template you have filled in.
  2. Seeds the three dashboard options in HopToDesk2.toml, so the first invite check does not go
     to the HopToDesk dashboard. With -WakeOnLan it also seeds enable-wol = 'Y', which switches on
     the Wake On LAN toggle of the client.
  3. Runs the official installer silently with your invite code and waits for enrollment.

  Run it as administrator, or as SYSTEM from a deployment tool. It works in Windows PowerShell 5.1
  and in PowerShell 7.

.PARAMETER DashboardHost
  The hostname of your dashboard, without https:// (for example dashboard.example.com).

.PARAMETER InviteCode
  An invite code made on the New devices page. For a rollout use a code that skips quarantine,
  with an expiry time and a device limit.

.PARAMETER InstallerPath
  Full path of the official HopToDesk installer (.exe).

.PARAMETER ApiTemplate
  The filled-in api.json template (see api.json.example). {{DASHBOARD_HOST}} is replaced by -DashboardHost.

.PARAMETER WakeOnLan
  Also switch on the client's Wake On LAN setting (off by default, so existing rollouts do not change). This
  is the client's own toggle only: the network adapter, Windows Fast Startup and the BIOS still decide whether
  a PC that is shut down wakes up.

.EXAMPLE
  .\install-client.ps1 -DashboardHost dashboard.example.com -InviteCode ABCD1234 `
      -InstallerPath C:\Deploy\HopToDesk.exe -ApiTemplate C:\Deploy\api.json

.NOTES
  Exit codes: 0 enrolled (or already installed), 2 installed but enrollment not confirmed in time,
  1 failed. The HopToDesk installer reports 0, 2 and 1 in the same way.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$DashboardHost,
  [Parameter(Mandatory)][string]$InviteCode,
  [Parameter(Mandatory)][string]$InstallerPath,
  [Parameter(Mandatory)][string]$ApiTemplate,
  [switch]$WakeOnLan
)

$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Fail([string]$message) { Write-Error $message; exit 1 }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Fail 'Run this script as administrator.' }
if ($DashboardHost -match '^[a-z]+://|/') { Fail 'DashboardHost must be a bare hostname, without https:// or a path.' }
if (-not (Test-Path $InstallerPath)) { Fail "Installer not found: $InstallerPath" }
if (-not (Test-Path $ApiTemplate)) { Fail "api.json template not found: $ApiTemplate" }

# The 32-bit and 64-bit installers use different folders, so look in all of them.
$app = @('ProgramW6432','ProgramFiles','ProgramFiles(x86)') |
  ForEach-Object { [Environment]::GetEnvironmentVariable($_) } | Where-Object { $_ } | Select-Object -Unique |
  ForEach-Object { Join-Path $_ 'HopToDesk\HopToDesk.exe' } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($app) { Write-Output "HopToDesk is already installed (found at $app). Nothing to do."; exit 0 }

# 1. api.json
$json = [IO.File]::ReadAllText($ApiTemplate).Replace('{{DASHBOARD_HOST}}', $DashboardHost)
if ($json -match 'TURN-HOST|TURN-USER|TURN-PASSWORD|SIGNAL-HOST') { Fail 'The api.json template still has placeholders. Fill them in first.' }
try { $null = $json | ConvertFrom-Json } catch { Fail "The api.json template is not valid JSON: $($_.Exception.Message)" }
$configDir = Join-Path $env:ProgramData 'HopToDesk\config'
New-Item -ItemType Directory -Force $configDir | Out-Null
[IO.File]::WriteAllText((Join-Path $configDir 'api.json'), $json, $utf8NoBom)
Write-Output "Wrote $configDir\api.json"

# 2. HopToDesk2.toml, for the profile this script runs as and for the background service
function Set-TomlOptions([string]$Path, [hashtable]$Values) {
  New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null
  $text = ''
  if (Test-Path $Path) { $text = [IO.File]::ReadAllText($Path); Copy-Item $Path "$Path.bak" -Force }
  if ($text -notmatch '(?m)^\[options\][ \t]*\r?$') { $text = $text.TrimEnd() + "`r`n[options]`r`n" }
  foreach ($key in $Values.Keys) {
    $line = "$key = '$($Values[$key])'"
    $existing = '(?m)^' + [regex]::Escape($key) + '\s*=.*$'
    if ($text -match $existing) {
      $text = [regex]::Replace($text, $existing, { param($m) $line })
    } else {
      $header = New-Object System.Text.RegularExpressions.Regex('(?m)^\[options\][ \t]*\r?$')
      $text = $header.Replace($text, { param($m) "[options]`r`n$line" }, 1)
    }
  }
  [IO.File]::WriteAllText($Path, $text, $utf8NoBom)
  Write-Output "Updated $Path"
}
$options = @{
  'dashboard-api-url'       = "https://$DashboardHost/api"
  'dashboard-ws-url'        = "wss://$DashboardHost/socket.io/"
  'dashboard-region-pinned' = 'Y'
}
if ($WakeOnLan) { $options['enable-wol'] = 'Y' }
Set-TomlOptions (Join-Path $env:APPDATA 'HopToDesk\config\HopToDesk2.toml') $options
Set-TomlOptions 'C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\HopToDesk\config\HopToDesk2.toml' $options

# 3. Install and enroll
Write-Output 'Installing HopToDesk and enrolling (invite code hidden)...'
$p = Start-Process -FilePath $InstallerPath -ArgumentList @('--silent-install', '--invite-code', $InviteCode, '--wait-for-enrollment') -Wait -PassThru
switch ($p.ExitCode) {
  0 { Write-Output 'Installed and enrolled.' }
  2 { Write-Warning 'Installed, but enrollment was not confirmed in time. Check the dashboard and the client log.' }
  default { Write-Error "Installer exited with code $($p.ExitCode)." }
}
exit $p.ExitCode
