<#
.SYNOPSIS
  Checks, turns on or turns off the HopToDesk client's Wake On LAN setting on this PC.

.DESCRIPTION
  Standalone version of tools/action1-set-wol.ps1, for use outside Action1. Run it as administrator.

  The setting is enable-wol in HopToDesk2.toml. A settings import cannot change it, so the script edits the
  config file of the HopToDesk service (and the SYSTEM profile's file, if there is one). It stops the service,
  backs up each file as .bak, changes only the enable-wol line, starts the service again and reads the value back.
  Stopping the service ends a remote session that is open at that moment. -Mode Check does not stop anything.

  This is the client's own toggle only. A PC that is shut down also needs Wake on Magic Packet on its network
  adapter, Windows Fast Startup off and the BIOS option on.

.PARAMETER Mode
  Check (report only, the default), On or Off.

.EXAMPLE
  .\set-wol.ps1
  .\set-wol.ps1 -Mode On

.NOTES
  Exit codes: 0 done or nothing to do, 2 the value was changed back after the restart, 1 failed.
#>
[CmdletBinding()]
param(
  [ValidateSet('Check', 'On', 'Off')][string]$Mode = 'Check'
)

$ErrorActionPreference = 'Stop'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Output 'FAILED: run this script as administrator.'; exit 1 }
Write-Output "START on $env:COMPUTERNAME"
$want = ($Mode -ne 'Off')
$wantText = if ($want) { 'on' } else { 'off' }
$wantValue = if ($want) { 'Y' } else { 'N' }
$CheckOnly = ($Mode -eq 'Check')
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$svcToml = 'C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\HopToDesk\config\HopToDesk2.toml'
$sysToml = Join-Path $env:windir 'System32\config\systemprofile\AppData\Roaming\HopToDesk\config\HopToDesk2.toml'
$svcName = 'HopToDesk'
$wasRunning = $false

function Get-InstalledExe {
  $svc = Get-CimInstance Win32_Service -Filter "Name='$svcName'" -ErrorAction SilentlyContinue
  if ($svc -and $svc.PathName -match '^"?([^"]+?\.exe)') { if (Test-Path $Matches[1]) { return $Matches[1] } }
  @('ProgramW6432', 'ProgramFiles', 'ProgramFiles(x86)') |
    ForEach-Object { [Environment]::GetEnvironmentVariable($_) } | Where-Object { $_ } | Select-Object -Unique |
    ForEach-Object { Join-Path $_ 'HopToDesk\HopToDesk.exe' } | Where-Object { Test-Path $_ } | Select-Object -First 1
}

function Get-WolValue([string]$Path) {
  if (-not (Test-Path $Path)) { return $null }
  $m = [regex]::Match([IO.File]::ReadAllText($Path), "(?m)^enable-wol\s*=\s*['""]?([^'""\r\n\s]+)")
  if ($m.Success) { return $m.Groups[1].Value }
  return 'absent'
}
function Test-On($v) { if ($v) { return ($v.ToLower() -in @('y', 'yes', 'true', '1', 'on')) } else { return $false } }

function Set-WolValue([string]$Path, [string]$Value) {
  New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null
  $text = ''
  if (Test-Path $Path) { $text = [IO.File]::ReadAllText($Path); Copy-Item $Path "$Path.bak" -Force }
  if ($text -notmatch '(?m)^\[options\][ \t]*\r?$') { $text = $text.TrimEnd() + "`r`n[options]`r`n" }
  $line = "enable-wol = '$Value'"
  if ($text -match '(?m)^enable-wol\s*=.*$') {
    $text = [regex]::Replace($text, '(?m)^enable-wol\s*=.*$', { param($m) $line })
  } else {
    $header = New-Object System.Text.RegularExpressions.Regex('(?m)^\[options\][ \t]*\r?$')
    $text = $header.Replace($text, { param($m) "[options]`r`n$line" }, 1)
  }
  [IO.File]::WriteAllText($Path, $text, $utf8NoBom)
}

try {
  $exe = Get-InstalledExe
  if (-not $exe) { Write-Output "NOTHING TO DO: HopToDesk is not installed on $env:COMPUTERNAME"; exit 0 }

  $curSvc = Get-WolValue $svcToml
  $curSys = Get-WolValue $sysToml
  Write-Output "Current enable-wol: service profile = $(if ($null -eq $curSvc) { 'no file' } else { $curSvc }), system profile = $(if ($null -eq $curSys) { 'no file' } else { $curSys }) ($exe)"
  if ((Test-On $curSvc) -eq $want) { Write-Output "NOTHING TO DO: Wake On LAN is already $wantText in the service config on $env:COMPUTERNAME"; exit 0 }
  if ($CheckOnly) { Write-Output "CHANGE NEEDED: would turn Wake On LAN $wantText on $env:COMPUTERNAME (check only, nothing changed)"; exit 0 }

  $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
  if ($svc -and $svc.Status -eq 'Running') { $wasRunning = $true; Stop-Service -Name $svcName -Force; $svc.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(30)) }

  Set-WolValue $svcToml $wantValue
  if (Test-Path $sysToml) { Set-WolValue $sysToml $wantValue }
  Write-Output "Wrote enable-wol = '$wantValue' to the config file(s); backups saved as .bak"

  if ($wasRunning) { Start-Service -Name $svcName }
  Start-Sleep -Seconds 15

  $afterSvc = Get-WolValue $svcToml
  if ((Test-On $afterSvc) -eq $want) { Write-Output "APPLIED: enable-wol is '$afterSvc' in the service config after restart on $env:COMPUTERNAME - confirm the toggle in HopToDesk Settings"; exit 0 }
  Write-Output "WARNING: enable-wol is '$afterSvc' after restart on $env:COMPUTERNAME - the client may have rewritten it"
  exit 2
}
catch {
  Write-Output "FAILED: $($_.Exception.Message)"
  if ($wasRunning) { Start-Service -Name $svcName -ErrorAction SilentlyContinue }
  exit 1
}
