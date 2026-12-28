# Rolling out the client to many devices

This explains how to point the official HopToDesk client at your own dashboard and enroll many Windows PCs without visiting each one. It is written for any deployment tool (Group Policy startup script, Intune, SCCM, an RMM, or a plain script). Use whichever tool you already have.

The client stays the official, unmodified build. Everything below is configuration that sits next to it.

## What you need first

- The **final hostname** of the dashboard, served over HTTPS with WebSockets. Every device keeps this name, so do not roll out against a temporary hostname such as a Cloudflare quick tunnel. Changing it later means touching every device again.
- The official HopToDesk installer for Windows, from the HopToDesk website.
- An **invite code** from the New devices page (Invite codes tab). For a rollout, make a code that skips quarantine, with a label, a destination group, an expiry time and a device limit. The dashboard refuses to create a skip-quarantine code that has neither an expiry time nor a device limit (see `ENROLLMENT.md`).
- The values for the `turnservers` and `rendezvous` entries below. They are the same ones your working `api.json` already uses.

## Why two files need changing

By default the client talks to HopToDesk's own dashboard. Two things change that:

1. **`api.json`** tells the client your dashboard hostname (`dashboardapi` and `dashboardws`). Because it replaces the settings the client would fetch online, it must also carry the `turnservers` and `rendezvous` entries. Keep the ones your client already uses. This dashboard handles device management only. Connections between devices still use whatever signal and relay servers `api.json` names.
2. **`HopToDesk2.toml`**, under `[options]`, needs `dashboard-api-url`, `dashboard-ws-url` and `dashboard-region-pinned`. On a fresh install the client's first invite check can query the HopToDesk dashboard before it reads `api.json`. See the note in `docs/PROTOCOL.md`.

### api.json

Copy `tools/api.json.example`, replace `TURN-HOST`, `TURN-USER`, `TURN-PASSWORD` and `SIGNAL-HOST` with the values from your working `api.json`, and leave `{{DASHBOARD_HOST}}` as it is. The script fills it in. Save it as UTF-8 **without** a byte order mark. The location on a device is:

    C:\ProgramData\HopToDesk\config\api.json

This folder is read by all users and by the background service. Create the folder if it does not exist yet.

### HopToDesk2.toml

Add these three lines under `[options]` (create the section if it is missing):

    dashboard-api-url = 'https://dashboard.example.com/api'
    dashboard-ws-url = 'wss://dashboard.example.com/socket.io/'
    dashboard-region-pinned = 'Y'

The file is per profile. A user's copy is at `%APPDATA%\HopToDesk\config\HopToDesk2.toml`. The background service runs as LocalService, whose copy is at `C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\HopToDesk\config\HopToDesk2.toml`.

## Install and enroll

The installer accepts these options on Windows ([HopToDesk command line options](https://help.hoptodesk.com/)):

    HopToDesk.exe --silent-install --invite-code <CODE> --wait-for-enrollment

`--silent-install` installs without prompts. `--invite-code` enrolls the device during install. `--wait-for-enrollment` makes the installer wait up to a minute and return an exit code: 0 enrolled, 2 installed but enrollment not confirmed in time, 1 install failed. Run it as administrator or SYSTEM, after the two files are in place. An invite code on a command line is visible to other processes while it runs, so use a code with an expiry and a device limit.

## Sample script

`tools/install-client.ps1` does all of the above in one run:

    powershell -ExecutionPolicy Bypass -File install-client.ps1 `
        -DashboardHost dashboard.example.com `
        -InviteCode <CODE> `
        -InstallerPath C:\Deploy\HopToDesk.exe `
        -ApiTemplate C:\Deploy\api.json

Put the installer and your filled-in `api.json` on a share or package that your tool can deliver, then run the script as administrator or SYSTEM. It does nothing on a PC where HopToDesk is already installed.

To run it from Action1, see `ACTION1.md`. It covers the wrapper script `tools/action1-deploy.ps1`, the `InviteCode` parameter, and the script's pinned hash.

## Test on one machine first

Use a spare PC or a fresh virtual machine, and a code limited to one device.

1. Run the script.
2. Check the exit code and the **Waiting for approval** list (or the code's destination group, for a skip-quarantine code).
3. Look in the client logs for `Dashboard WebSocket connected`. The user's log is in `%APPDATA%\HopToDesk\log` and the service's is in `C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\HopToDesk\log`.

Then widen to a small group before the full rollout.

## Troubleshooting

| Symptom | Likely cause |
| --- | --- |
| The device shows up on HopToDesk's own dashboard | `HopToDesk2.toml` was not seeded before enrollment, or `api.json` is missing. |
| The invite code is refused | The code expired, ran out of uses, or was revoked. The Audit page shows `enroll_refused`. |
| The device went to quarantine | The code does not skip quarantine, or quarantine was applied by the re-enrollment rules. Approve it from the Waiting list. |
| Exit code 2 | The install worked but the dashboard did not confirm in time. Look at the Waiting list and the client log. |
| The client cannot connect to the dashboard | Check that `/socket.io/` is proxied with WebSocket upgrades. See `INSTALL.md`. |
