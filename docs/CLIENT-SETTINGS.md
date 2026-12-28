# Client settings

The HopToDesk client can export its shareable settings to a file and import such a file. The dashboard exposes the same mechanism through the device's `export_settings` and `import_settings` MCP tools.

## Settings file and command line (verified)

This works today and does not need the dashboard. Tested on client 1.46.99 on Windows, run from an elevated prompt:

    HopToDesk.exe --export-settings C:\Temp\current.json
    HopToDesk.exe --import-settings C:\Temp\terminal-on.json

A settings file has a wrapper and a `settings` object. A file with only the settings is refused with "This is not a HopToDesk settings file":

    {"hoptodesk_settings":1,"settings":{"enable-terminal":true}}

An import applies only the settings in the file and prints "Applied N settings". Importing a file with only `enable-terminal` changed that one setting and nothing else (compared by exporting before and after). The import needs administrator rights. `tools/set-terminal.ps1` does this for Remote Terminal and checks the result (see ACTION1.md).

The file never holds the device ID, keys, passwords, server addresses or the dashboard link.

## Remote Terminal

Remote Terminal is off by default on the client. A policy of Allow for `terminal` does not switch it on: it only stops the dashboard from blocking it, and the user can still switch it off or on in Settings, then Remote Access. A connection to a PC where it is off fails with "Terminal is not enabled on the remote machine". Turn it on with the settings import above or with `tools/set-terminal.ps1`. The import was not skipped on a device whose policy sets `terminal` to Allow.

## Actions (admin API)

- getClientSettingsSchema: lists the settings that can be changed.
- getClientSettings: device_id. Returns the current values from the device (the export settings tool).
- setClientSettings: settings object, and either device_id or device_ids (up to 200). Returns the result per device: applied and skipped keys. Offline devices fail with code offline.

Example: let a device accept a permanent password again.

    POST /admin/api?action=setClientSettings
    { "device_id": "137695354", "settings": { "verification-method": "both" } }

verification-method takes use-temporary-password, use-permanent-password, use-both-passwords or both. The value both clears the option to the client default, which allows both kinds of password.

### Known problem: these actions time out

On client 1.46.99 (Windows 11, x86 install) getClientSettings and setClientSettings returned code `timeout`: the dashboard waits 30 seconds for the device's reply to the tool call and gets none. The device does answer `tools/list` (which includes export_settings and import_settings) and Backstage operations such as get_system_info, so MCP works in general. The cause of the silent settings tools is not known. Until it is found, use the command line above.

## What can be changed

Switches (true or false): enable-keyboard, allow-local-mouse-priority, enable-clipboard, enable-file-transfer, enable-remote-restart, enable-tunnel, enable-terminal, enable-usb-devices, enable-audio, direct-server, relay-443-only, allow-direct-connections, allow-sni, enable-lan-discovery, allow-remote-config-modification, unattended-access, allow-auto-record-incoming, allow-new-otp-after-session, allow-lock-after-session.

Choices: approve-mode (password or click) and verification-method. Also recording-retention-days (0 to 3650) and whitelist (a list of IP addresses or CIDR ranges, needs confirm=true because a wrong list can lock everyone out).

## What cannot

Identity, keys, passwords, server and network addresses, and the dashboard link itself are not allowed in a settings file. Settings that a dashboard policy sets, or that the app build locks, are skipped by the client and reported in skipped.

## Loading order

clientsettings.js has to be loaded after extensions.js and before backstage.js in server.js. Until a permission is added to admins.js, only global admins can call these actions.
