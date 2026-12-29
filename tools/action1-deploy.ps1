<#
.SYNOPSIS
  Example Action1 script-library entry that downloads the official HopToDesk installer and the
  reviewed install-client.ps1, then installs and enrolls the client.

.DESCRIPTION
  Action1 parameter (create it on the script):
    Name:    InviteCode
    Type:    String
    Default: REPLACE-ME
  Action1 puts the value in a variable called $InviteCode before the script runs.

  Optional second parameter, to also switch on the client's Wake On LAN toggle on the PCs this run installs:
    Name:    WakeOnLan
    Type:    String
    Default: No
  Set it to Yes for a run that should do this. If the parameter is missing, or is anything other than
  Yes, nothing about Wake On LAN is changed.

  Before using it, edit the two values marked EDIT ME below (DashboardHost and the api.json relay
  entries). Pin $ExpectedBlobSha to the git blob SHA of the reviewed tools/install-client.ps1; the
  script refuses to run a file that does not match.

  The 32-bit and 64-bit HopToDesk installers use different install folders (Program Files (x86) or
  Program Files), so the already-installed check looks in all of them.

  Exit codes: 0 enrolled (or already installed), 2 installed but enrollment not confirmed, 1 failed.
  Use a skip-quarantine invite code with an expiry and a device limit.
#>
Write-Output "START on $env:COMPUTERNAME"
$InviteCode = ([string]$InviteCode).Trim().Trim([char]39, [char]34).Trim()
$wol = (([string]$WakeOnLan).Trim().Trim([char]39, [char]34).Trim().ToLower()) -in @('yes', 'y', 'true', '1', 'on')
$DashboardHost = 'dashboard.example.com'                              # EDIT ME
$ExpectedBlobSha = '4e2ab4a5f70c6836fec33c6fb1ea02a30a21e772'          # git blob SHA of the reviewed install-client.ps1
$app = @('ProgramW6432','ProgramFiles','ProgramFiles(x86)') |
    ForEach-Object { [Environment]::GetEnvironmentVariable($_) } | Where-Object { $_ } | Select-Object -Unique |
    ForEach-Object { Join-Path $_ 'HopToDesk\HopToDesk.exe' } | Where-Object { Test-Path $_ } | Select-Object -First 1
$work = Join-Path $env:windir ('Temp\htd-setup-' + [guid]::NewGuid().ToString('N'))

try {
    if (-not $InviteCode -or $InviteCode -eq 'REPLACE-ME') { Write-Output 'FAILED: no invite code supplied'; exit 1 }
    if ($DashboardHost -eq 'dashboard.example.com') { Write-Output 'FAILED: set DashboardHost in the script first'; exit 1 }
    if ($app) { Write-Output "NOTHING TO DO: HopToDesk already installed on $env:COMPUTERNAME (found at $app)"; exit 0 }

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    New-Item -ItemType Directory -Force $work | Out-Null

    $installer = Join-Path $work 'HopToDesk64.exe'
    $script    = Join-Path $work 'install-client.ps1'
    $apiJson   = Join-Path $work 'api.json'

    Invoke-WebRequest 'https://dl.hoptodesk.com/HopToDesk64.exe' -OutFile $installer -UseBasicParsing
    if ((Get-Item $installer).Length -lt 1MB) { Write-Output 'FAILED: HopToDesk download looks incomplete'; exit 1 }

    Invoke-WebRequest 'https://raw.githubusercontent.com/mjpcomp/htd-dashboard/main/tools/install-client.ps1' -OutFile $script -UseBasicParsing
    $bytes = [IO.File]::ReadAllBytes($script)
    $hdr   = [Text.Encoding]::ASCII.GetBytes("blob $($bytes.Length)`0")
    $sha1  = [Security.Cryptography.SHA1]::Create()
    $blob  = ([BitConverter]::ToString($sha1.ComputeHash([byte[]]($hdr + $bytes))) -replace '-', '').ToLower()
    if ($blob -ne $ExpectedBlobSha) { Write-Output "FAILED: install-client.ps1 does not match the reviewed version ($blob)"; exit 1 }

    # EDIT ME: replace TURN-HOST, TURN-USER, TURN-PASSWORD and SIGNAL-HOST with the values from a working api.json.
    # {{DASHBOARD_HOST}} is filled in by install-client.ps1.
    $json = @'
{
  "turnservers": [
    { "protocol": "turn", "host": "TURN-HOST", "port": "443", "username": "TURN-USER", "password": "TURN-PASSWORD" }
  ],
  "rendezvous": { "host": "SIGNAL-HOST", "port": "80" },
  "dashboardapi": { "host": "{{DASHBOARD_HOST}}", "port": "443" },
  "dashboardws":  { "host": "{{DASHBOARD_HOST}}", "port": "443" },
  "winversion": "1.0.0",
  "macversion": "1.0.0",
  "linuxversion": "1.0.0",
  "none": "none"
}
'@
    [IO.File]::WriteAllText($apiJson, $json, (New-Object Text.UTF8Encoding $false))

    $extra = @()
    if ($wol) { $extra += '-WakeOnLan'; Write-Output 'Wake On LAN: will be switched on in the client' }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script `
        -DashboardHost $DashboardHost -InviteCode $InviteCode `
        -InstallerPath $installer -ApiTemplate $apiJson @extra 2>&1 | ForEach-Object { Write-Output "$_" }
    $code = $LASTEXITCODE

    switch ($code) {
        0 { Write-Output "APPLIED: HopToDesk enrolled on $env:COMPUTERNAME (exit 0)" }
        2 { Write-Output "WARNING: Installed on $env:COMPUTERNAME but enrollment not confirmed (exit 2)" }
        default { Write-Output "FAILED: Installer returned exit $code on $env:COMPUTERNAME" }
    }
    exit $code
}
catch {
    Write-Output "FAILED: $($_.Exception.Message)"
    exit 1
}
finally {
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
