<#
.SYNOPSIS
  Updates an installed HopToDesk client on Windows to the newest release, keeping the same build type (32-bit, 64-bit or ARM64).

.DESCRIPTION
  1. Finds the installed HopToDesk.exe and reads its version and its processor type from the file itself, so a
     32-bit client on a 64-bit PC gets the 32-bit installer.
  2. Reads the newest version, the download address and the SHA-256 of the matching installer from
     https://dl.hoptodesk.com/latest.json.
  3. If the installed version is older, downloads that installer, checks its SHA-256 and runs it with --silent-install.
     HopToDesk documents that running the installer again updates an installed client in place and keeps its ID,
     settings and enrollment.
  4. Waits for the service to run and checks that the new version is in place.

  Run it as administrator, or as SYSTEM from Action1. It works in Windows PowerShell 5.1 and in PowerShell 7.
  A PC without HopToDesk is left alone: use install-client.ps1 for a first install.

.PARAMETER CheckOnly
  Report the installed and newest versions and change nothing.

.PARAMETER LatestUrl
  Where the newest version, download addresses and installer hashes are read from.

.NOTES
  Exit codes: 0 up to date, updated, skipped or not installed; 2 the installer finished but the new version was not
  confirmed; 1 failed.
#>
[CmdletBinding()]
param(
  [switch]$CheckOnly,
  [string]$LatestUrl = 'https://dl.hoptodesk.com/latest.json'
)

$ErrorActionPreference = 'Stop'
Write-Output "START on $env:COMPUTERNAME"
$work = Join-Path $env:windir ('Temp\htd-update-' + [guid]::NewGuid().ToString('N'))

function Get-Machine([string]$Path) {
  $fs = [IO.File]::OpenRead($Path)
  try {
    $br = New-Object IO.BinaryReader($fs)
    $null = $fs.Seek(0x3C, 'Begin')
    $pe = $br.ReadInt32()
    $null = $fs.Seek($pe + 4, 'Begin')
    $m = $br.ReadUInt16()
  } finally { $fs.Dispose() }
  switch ($m) { 0x014c { 'x86' } 0x8664 { 'x64' } 0xAA64 { 'arm64' } default { "unknown-$m" } }
}

function Get-InstalledExe {
  $svc = Get-CimInstance Win32_Service -Filter "Name='HopToDesk'" -ErrorAction SilentlyContinue
  if ($svc -and $svc.PathName -match '^"?([^"]+?\.exe)') { if (Test-Path $Matches[1]) { return $Matches[1] } }
  @('ProgramW6432', 'ProgramFiles', 'ProgramFiles(x86)') |
    ForEach-Object { [Environment]::GetEnvironmentVariable($_) } | Where-Object { $_ } | Select-Object -Unique |
    ForEach-Object { Join-Path $_ 'HopToDesk\HopToDesk.exe' } | Where-Object { Test-Path $_ } | Select-Object -First 1
}

function Get-FileVer([string]$Path) {
  $v = (Get-Item $Path).VersionInfo
  foreach ($s in @($v.FileVersion, $v.ProductVersion)) {
    if (([string]$s).Trim() -match '^\d+(\.\d+){1,3}') { return [version]$Matches[0] }
  }
  throw "Cannot read the version of $Path"
}

try {
  if ([Environment]::OSVersion.Version -lt [version]'6.1') {
    Write-Output 'SKIPPED: this script is for Windows 7 and later (XP and Vista use a separate HopToDesk build)'
    exit 0
  }
  $exe = Get-InstalledExe
  if (-not $exe) { Write-Output "NOTHING TO DO: HopToDesk is not installed on $env:COMPUTERNAME"; exit 0 }

  $installed = Get-FileVer $exe
  $machine = Get-Machine $exe
  $names = @{ x86 = 'HopToDesk.exe'; x64 = 'HopToDesk64.exe'; arm64 = 'hoptodesk-arm64.exe' }
  if (-not $names.ContainsKey($machine)) { throw "Unrecognized processor type '$machine' in $exe" }
  $name = $names[$machine]
  Write-Output "Installed: $installed ($machine) at $exe"

  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $manifest = Invoke-RestMethod -Uri $LatestUrl -UseBasicParsing
  $entry = $null
  if ($manifest -and $manifest.files) {
    $prop = $manifest.files.PSObject.Properties[$name]
    if ($prop) { $entry = $prop.Value }
  }
  if (-not $entry -or -not $entry.version -or -not $entry.sha256) { throw "latest.json has no version and sha256 for $name" }
  $latest = [version]([string]$entry.version)
  Write-Output "Newest:    $latest ($name)"

  if ($installed -ge $latest) { Write-Output "NOTHING TO DO: up to date ($installed) on $env:COMPUTERNAME"; exit 0 }
  if ($CheckOnly) { Write-Output "UPDATE AVAILABLE: $installed -> $latest on $env:COMPUTERNAME (check only, nothing changed)"; exit 0 }

  $url = if ($entry.url) { [string]$entry.url } else { "https://dl.hoptodesk.com/$name" }
  if ($url -notmatch '^https://dl\.hoptodesk\.com/[A-Za-z0-9._-]+$') { throw "Unexpected download address in latest.json: $url" }

  New-Item -ItemType Directory -Force $work | Out-Null
  $installer = Join-Path $work $name
  Invoke-WebRequest -Uri $url -OutFile $installer -UseBasicParsing
  $hash = (Get-FileHash $installer -Algorithm SHA256).Hash
  if ($hash -ne [string]$entry.sha256) { throw "SHA-256 of $name does not match latest.json (got $hash)" }

  Write-Output "Installing $latest over $installed ..."
  $p = Start-Process -FilePath $installer -ArgumentList '--silent-install' -Wait -PassThru
  Write-Output "Installer exit code: $($p.ExitCode)"
  if ($p.ExitCode -ne 0) { throw "The installer returned exit code $($p.ExitCode)" }

  $ok = $false
  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 2
    $svc = Get-Service -Name HopToDesk -ErrorAction SilentlyContinue
    $after = $null
    try { $after = Get-FileVer $exe } catch { $after = $null }
    if ($svc -and $svc.Status -eq 'Running' -and $after -and $after -ge $latest) { $ok = $true; break }
  }
  if ($ok) { Write-Output "APPLIED: HopToDesk updated $installed -> $after on $env:COMPUTERNAME"; exit 0 }
  Write-Output "WARNING: the installer finished on $env:COMPUTERNAME but the service is not running with version $latest yet"
  exit 2
}
catch {
  Write-Output "FAILED: $($_.Exception.Message)"
  exit 1
}
finally {
  Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
