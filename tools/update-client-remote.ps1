$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$work = $null
$started = $false
Write-Output ('START on {0} as {1}' -f $env:COMPUTERNAME, [Security.Principal.WindowsIdentity]::GetCurrent().Name)

function Get-Machine([string]$Path) {
  $fs = [IO.File]::OpenRead($Path)
  try {
    $br = New-Object IO.BinaryReader($fs)
    $null = $fs.Seek(0x3C, 'Begin')
    $pe = $br.ReadInt32()
    $null = $fs.Seek($pe + 4, 'Begin')
    $m = $br.ReadUInt16()
  } finally { $fs.Dispose() }
  switch ($m) { 0x014c { 'x86' } 0x8664 { 'x64' } 0xAA64 { 'arm64' } default { 'unknown-' + $m } }
}

function Get-InstalledExe {
  $svc = Get-CimInstance Win32_Service -Filter 'Name=''HopToDesk''' -ErrorAction SilentlyContinue
  if ($svc -and $svc.PathName -match '^"?([^"]+?\.exe)') { if (Test-Path $Matches[1]) { return $Matches[1] } }
  foreach ($v in @('ProgramW6432', 'ProgramFiles', 'ProgramFiles(x86)')) {
    $base = [Environment]::GetEnvironmentVariable($v)
    if ($base) {
      $p = Join-Path $base 'HopToDesk\HopToDesk.exe'
      if (Test-Path $p) { return $p }
    }
  }
}

function Get-FileVer([string]$Path) {
  $v = (Get-Item $Path).VersionInfo
  foreach ($s in @($v.FileVersion, $v.ProductVersion)) {
    if (([string]$s).Trim() -match '^\d+(\.\d+){1,3}') { return [version]$Matches[0] }
  }
  throw ('Cannot read the version of ' + $Path)
}

try {
  $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
  if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'This script is not running with administrator rights, so it cannot install the update' }
  if ([Environment]::OSVersion.Version -lt [version]'6.1') { Write-Output 'SKIPPED: Windows 7 or later is required'; exit 0 }
  $exe = Get-InstalledExe
  if (-not $exe) { Write-Output ('NOTHING TO DO: the standard HopToDesk is not installed on ' + $env:COMPUTERNAME); exit 0 }

  $installed = Get-FileVer $exe
  $machine = Get-Machine $exe
  $names = @{ x86 = 'HopToDesk.exe'; x64 = 'HopToDesk64.exe'; arm64 = 'hoptodesk-arm64.exe' }
  if (-not $names.ContainsKey($machine)) { throw ('Unrecognized processor type ' + $machine + ' in ' + $exe) }
  $name = $names[$machine]
  Write-Output ('Installed: {0} ({1}) at {2}' -f $installed, $machine, $exe)

  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $manifest = Invoke-RestMethod -Uri 'https://dl.hoptodesk.com/latest.json' -UseBasicParsing
  $entry = $null
  if ($manifest -and $manifest.files) {
    $prop = $manifest.files.PSObject.Properties[$name]
    if ($prop) { $entry = $prop.Value }
  }
  if (-not $entry -or -not $entry.version -or -not $entry.sha256) { throw ('latest.json has no version and sha256 for ' + $name) }
  $latest = [version]([string]$entry.version)
  Write-Output ('Newest:    {0} ({1})' -f $latest, $name)
  if ($installed -ge $latest) { Write-Output ('NOTHING TO DO: up to date ({0}) on {1}' -f $installed, $env:COMPUTERNAME); exit 0 }

  $url = if ($entry.url) { [string]$entry.url } else { 'https://dl.hoptodesk.com/' + $name }
  if ($url -notmatch '^https://dl\.hoptodesk\.com/[A-Za-z0-9._-]+$') { throw ('Unexpected download address in latest.json: ' + $url) }

  $old = Get-ChildItem (Join-Path $env:windir 'Temp') -Directory -Filter 'htd-update-*' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) }
  foreach ($d in $old) { Remove-Item $d.FullName -Recurse -Force -ErrorAction SilentlyContinue }

  $work = Join-Path $env:windir ('Temp\htd-update-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force $work | Out-Null
  $installer = Join-Path $work $name
  Invoke-WebRequest -Uri $url -OutFile $installer -UseBasicParsing
  $hash = (Get-FileHash $installer -Algorithm SHA256).Hash
  if ($hash -ne [string]$entry.sha256) { throw ('SHA-256 of ' + $name + ' does not match latest.json (got ' + $hash + ')') }

  $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = ('"' + $installer + '" --silent-install'); CurrentDirectory = $work }
  if ($r.ReturnValue -ne 0) { throw ('Could not start the installer (Win32_Process.Create returned ' + $r.ReturnValue + ')') }
  $started = $true
  Write-Output ('STARTED: installing {0} over {1} on {2}. HopToDesk restarts and the device reconnects when the install finishes.' -f $latest, $installed, $env:COMPUTERNAME)
  exit 0
}
catch {
  if ($work -and -not $started) { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
  Write-Output ('FAILED: ' + $_.Exception.Message)
  exit 1
}
