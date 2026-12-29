# Deploying with Action1

`tools/action1-deploy.ps1` is an example script-library entry for [Action1](https://www.action1.com/). It downloads the official HopToDesk installer and the reviewed `tools/install-client.ps1`, checks the script against a pinned hash, writes `api.json`, then installs and enrolls the client. It has been run successfully on one Windows PC through Action1. The version in this repo has placeholders and was not run as published.

## Set up

1. In the script, set `$DashboardHost` and fill in the `api.json` placeholders (`TURN-HOST`, `TURN-USER`, `TURN-PASSWORD`, `SIGNAL-HOST`) from a working `api.json`. The script stops if `$DashboardHost` is still the example value; the placeholders are caught by `install-client.ps1`.
2. Add the script to the Action1 script library with one parameter: name `InviteCode`, type `String`, default `REPLACE-ME`. Action1 sets `$InviteCode` before the script runs. To let a run also turn on the client's Wake On LAN setting, add a second parameter: name `WakeOnLan`, type `String`, default `No`, and set it to `Yes` for that run (see Wake On LAN at install below).
3. Create an invite code on the New devices page that skips quarantine, with a destination group, an expiry and a device limit.
4. Run the script on one PC that does not have HopToDesk installed, giving it the invite code.

## Pinned hash

`$ExpectedBlobSha` is the git blob SHA of the reviewed `tools/install-client.ps1`. If you change that file, get the new value (for example with `git hash-object tools/install-client.ps1`) and update the script. A mismatch makes the script refuse to run. Your own copy of the script in Action1 needs the same new value.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Enrolled, or HopToDesk was already installed |
| 2 | Installed, but enrollment was not confirmed in time |
| 1 | Failed (no code supplied, bad download, hash mismatch, installer error) |

## Notes

- The invite code is visible on the installer's command line and in Action1's run history. Use an expiry and a device limit, and revoke the code afterwards.
- The installer is downloaded from `dl.hoptodesk.com` and is not signature-checked by this script.
- A PC that already has HopToDesk exits 0 and is left alone. To update such a PC, use `tools/update-client.ps1` (next section).

## Keeping the client up to date

HopToDesk has no policy or setting that makes the standard client update itself. `tools/update-client.ps1` updates a PC that already has HopToDesk, and does nothing on a PC without it.

The script does this:

1. Finds `HopToDesk.exe` (from the service, or in the usual Program Files folders) and reads its version and its processor type from the file. A 32-bit client gets the 32-bit installer (`HopToDesk.exe`), a 64-bit client the 64-bit installer (`HopToDesk64.exe`) and an ARM64 client the ARM64 installer (`hoptodesk-arm64.exe`), so an update never creates a second copy in another folder. That covers a 32-bit client on a 64-bit PC, such as one installed from the website's default download.
2. Reads the newest version, the download address and the SHA-256 of that installer from `https://dl.hoptodesk.com/latest.json`.
3. If the installed version is older, downloads the installer from the address in `latest.json` (it must be an `https://dl.hoptodesk.com/` address), checks its SHA-256, and runs it with `--silent-install`. HopToDesk documents that running the installer again updates an installed client in place and keeps its ID, settings and enrollment.
4. Waits up to two minutes for the service to run with the new version, then reports.

Exit codes: 0 up to date, updated, not installed or skipped; 2 the installer finished but the new version was not confirmed; 1 failed (no version found for that build, download or hash problem, installer error). The output starts lines with `NOTHING TO DO`, `UPDATE AVAILABLE`, `APPLIED`, `WARNING` or `FAILED` so they are easy to read in Action1's run history.

### Try it first

On one PC, in an elevated PowerShell:

    powershell -ExecutionPolicy Bypass -File tools\update-client.ps1 -CheckOnly

It prints the installed and newest versions and changes nothing. Then run it without `-CheckOnly`. When the PC is already on the newest version it exits 0 with `NOTHING TO DO`. The update path has to be tested on a PC that is behind: install an older HopToDesk release on a test PC, run the script, and check the version afterwards.

### Run it on a schedule

Add the script to the Action1 script library and run it from a recurring automation, for example weekly outside working hours, because the installer restarts the HopToDesk service and ends a remote session that is open at that moment. Windows 7 and later are supported. The separate Windows XP and Vista build, and copies installed from the Microsoft Store or an MSIX package, are not handled.

### What to know

- The version, address and hash come from the same server as the installers. The hash check catches a damaged or wrong download, not a compromised server. The website lists the same SHA-256 values if you want to compare them.
- The field names the script reads (`files`, then the installer name, then `version`, `sha256` and `url`) match a copy of `latest.json` generated on 2026-12-28. `latest.json` also has a `seal` value for most files, which this script does not use. If HopToDesk changes the format, the script stops with `FAILED: latest.json has no version and sha256` instead of guessing.
- A client that was made with Client Builder (a custom build) is a different app. The script updates the standard `HopToDesk` service only.

## Turning on Remote Terminal

Remote Terminal is off by default on the client, and a dashboard policy of Allow does not switch it on (see `docs/POLICY.md`). `tools/set-terminal.ps1` turns it on and leaves the other settings alone. It finds the installed HopToDesk (32-bit or 64-bit), exports the settings and reads `enable-terminal`, stops if it is already on, otherwise imports a settings file that holds only `enable-terminal`, exports again and checks the value. A PC without HopToDesk is left alone. Add `-Off` to turn it off, or `-CheckOnly` to report the current value.

Exit codes: 0 already as wanted, changed or not installed; 2 the import ran but the new value was not confirmed; 1 failed. Output lines start with `NOTHING TO DO`, `CHANGE NEEDED`, `APPLIED`, `WARNING` or `FAILED`.

The import itself was tested by hand on two PCs (one 32-bit and one 64-bit install), and Remote Terminal connected afterwards. The script is the same steps with the checks added, and was not run as written when it was published. Try `-CheckOnly` on one PC first, then run it without the switch. The import needs administrator rights, which Action1 runs as.

## Wake On LAN at install

The client has its own Wake On LAN toggle (Settings, then Remote Access). It is stored as `enable-wol = 'Y'` or `'N'` in `HopToDesk2.toml`, and a settings import cannot change it: the client skips it as "not allowed in a settings file". `tools/install-client.ps1 -WakeOnLan` writes `enable-wol = 'Y'` into the options of both config files (the user's and the service's) before the installer runs, the same way it writes the dashboard options. It is off by default, so existing rollouts do not change. `tools/action1-deploy.ps1` passes the switch on when the Action1 parameter `WakeOnLan` is `Yes`.

On an installed PC, editing that one line by hand turned the toggle on in a test on one PC: stop the HopToDesk service and app, change `enable-wol = 'N'` to `'Y'` in the `HopToDesk2.toml` of the user and of LocalService, then start the service. Seeding the value before the first start has not been tested yet, so check the toggle on the first PC you install this way.

This is the client's toggle only. A PC that is shut down also needs Wake on Magic Packet on its network adapter, Windows Fast Startup off and the BIOS option on.

## Wake On LAN on installed PCs

For PCs that already have HopToDesk, two scripts check, turn on or turn off the same setting. They hold the same logic and differ only in how they take the mode.

- `tools/action1-set-wol.ps1` is for the Action1 script library. Create a String parameter `Mode` with the default `Check`. Action1 sets `$Mode` before the script runs, so the file has no `param()` block.
- `tools/set-wol.ps1` is for anyone not using Action1. Run it from an elevated PowerShell with `-Mode Check`, `-Mode On` or `-Mode Off`. Without `-Mode` it only checks.

Both edit the config of the HopToDesk service (and the SYSTEM profile's file if it exists), because the app follows that file. A `Check` run changes nothing. `On` and `Off` stop the service, back up each file as `.bak`, change only the `enable-wol` line, start the service and read the value back, which ends a remote session that is open at that moment. Exit codes: 0 done or nothing to do, 2 the value was changed back after the restart, 1 failed. Output lines start with `NOTHING TO DO`, `CHANGE NEEDED`, `APPLIED`, `WARNING` or `FAILED`.

The Action1 script was written and run successfully on PCs that already had HopToDesk. `tools/set-wol.ps1` is the same code with a `param()` block and an administrator check, and was not run as published. Run it with `-Mode Check` on one PC first.
