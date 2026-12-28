<#
.SYNOPSIS
  Turns the Remote Terminal setting of an installed HopToDesk client on (or off with -Off) and leaves its other settings alone.

.DESCRIPTION
  A dashboard policy of Allow for Remote Terminal only stops the dashboard from blocking it. It does not switch the
  client's own Remote Terminal setting on, and the client has it off by default. This script switches it on with the
  settings import that HopToDesk documents for copying settings between computers:
  1. Finds the installed HopToDesk.exe (the service path first, then the Program Files folders), so 32-bit and 64-bit
     installs both work.
  2. Exports the current settings (--export-settings) and reads enable-terminal. If it is already as wanted, it stops.
  3. Writes a settings file that holds only enable-terminal and applies it with --import-settings.
  4. Exports again and checks the new value.

  Run it as administrator, or as SYSTEM from Action1: the import needs administrator rights. It works in Windows
  PowerShell 5.1 and in PowerShell 7. A PC without HopToDesk is left alone.

.PARAMETER Off
  Turn Remote Terminal off instead of on.

.PARAMETER CheckOnly
  Report the current value and change nothing.

.NOTES
  Exit codes: 0 already as wanted, changed, or not installed; 2 the import ran but the new value was not confirmed;
  1 failed.
#>
[CmdletBinding()]
param(
  [switch]$Off,
  [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
Write-Output "START on $env:COMPUTERNAME"
$want = -not $Off
$wantText = if ($want) { 'on' } else { 'off' }
$work = Join-Path $env:windir ('Temp\htd-terminal-' + [guid]::NewGuid().ToString('N'))

function Get-InstalledExe {
  $svc = Get-CimInstance Win32_Service -Filter "Name='HopToDesk'" -ErrorAction SilentlyContinue
  if ($svc -and $svc.PathName -match '^"?([^"]+?\.exe)') { if (Test-Path $Matches[1]) { return $Matches[1] } }
  @('ProgramW6432', 'ProgramFiles', 'ProgramFiles(x86)') |
    ForEach-Object { [Environment]::GetEnvironmentVariable($_) } | Where-Object { $_ } | Select-Object -Unique |
    ForEach-Object { Join-Path $_ 'HopToDesk\HopToDesk.exe' } | Where-Object { Test-Path $_ } | Select-Object -First 1
}

function Read-Terminal([string]$Exe, [string]$File) {
  Remove-Item $File -Force -ErrorAction SilentlyContinue
  $p = Start-Process -FilePath $Exe -ArgumentList '--export-settings', ('"' + $File + '"') -Wait -PassThru -NoNewWindow
  if (-not (Test-Path $File)) { throw "The export did not create a settings file (exit code $($p.ExitCode))" }
  $j = Get-Content $File -Raw | ConvertFrom-Json
  $prop = $null
  if ($j -and $j.settings) { $prop = $j.settings.PSObject.Properties['enable-terminal'] }
  if (-not $prop) { throw 'The exported settings have no enable-terminal value' }
  [bool]$prop.Value
}

try {
  $exe = Get-InstalledExe
  if (-not $exe) { Write-Output "NOTHING TO DO: HopToDesk is not installed on $env:COMPUTERNAME"; exit 0 }
  New-Item -ItemType Directory -Force $work | Out-Null

  $current = Read-Terminal $exe (Join-Path $work 'before.json')
  Write-Output "Remote Terminal is currently $(if ($current) { 'on' } else { 'off' }) on $env:COMPUTERNAME ($exe)"
  if ($current -eq $want) { Write-Output "NOTHING TO DO: Remote Terminal is already $wantText on $env:COMPUTERNAME"; exit 0 }
  if ($CheckOnly) { Write-Output "CHANGE NEEDED: would turn Remote Terminal $wantText on $env:COMPUTERNAME (check only, nothing changed)"; exit 0 }

  $file = Join-Path $work 'terminal.json'
  $json = '{"hoptodesk_settings":1,"settings":{"enable-terminal":' + $(if ($want) { 'true' } else { 'false' }) + '}}'
  [IO.File]::WriteAllText($file, $json, (New-Object Text.UTF8Encoding($false)))

  $p = Start-Process -FilePath $exe -ArgumentList '--import-settings', ('"' + $file + '"') -Wait -PassThru -NoNewWindow
  Write-Output "Import exit code: $($p.ExitCode)"
  Start-Sleep -Seconds 3

  $after = Read-Terminal $exe (Join-Path $work 'after.json')
  if ($after -eq $want) { Write-Output "APPLIED: Remote Terminal is now $wantText on $env:COMPUTERNAME"; exit 0 }
  Write-Output "WARNING: the import ran on $env:COMPUTERNAME but Remote Terminal is not $wantText afterwards"
  exit 2
}
catch {
  Write-Output "FAILED: $($_.Exception.Message)"
  exit 1
}
finally {
  Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
