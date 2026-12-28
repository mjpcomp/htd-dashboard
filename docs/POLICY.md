# Policies and stored passwords

## Layers

The effective policy of a device is built from three layers, lowest first:

1. Global policy (Policy tab, or setGlobalPolicy).
2. The policies of the groups the device belongs to (saveGroup, addDeviceToGroup, removeDeviceFromGroup, addDevicesToGroup, removeDevicesFromGroup). A device can belong to several groups.
3. A per-device override (setPolicy with a device_id; an empty policy clears it).

A later layer replaces a setting from an earlier one, unless the setting is locked by the global policy (see Locked settings). A setting that is not set in a layer is inherited.

The server stores the computed policy on the device row and pushes it (settings:device_policy) to every socket of the device whenever the global policy, a group, a membership or an override changes, and again when the device registers. The client treats missing keys as released, so each push is the full desired state.

## Locked settings

The global policy decides what groups and devices may change. Each setting is in one of these states:

- Inherit (no value): nothing is pushed for that setting, so the client keeps its own value. A group or a device can still set it, unless it is locked.
- Set in the global policy: the value applies to every device, and groups and devices may override it only when `allow_group_override` is on.
- Locked: the key is in `locked_keys`. The global value applies, or the client's own value if the global policy leaves it on Inherit. Groups and device overrides cannot change it.

The switch `allow_group_override=false` ("Allow groups and devices to override global settings" on the Policy page) locks every setting the global policy itself sets. Settings the global policy leaves on Inherit stay open.

A locked setting cannot be adjusted:

- saveGroup and setPolicy refuse a locked key that is new or changed, with `code: locked` and an error that names the keys. The refusal is audited as denied. A value that was stored before the lock can stay as it is, or be removed.
- The Policy page shows locked settings in the group editor as disabled, marked Locked by the global policy.
- When a new lock makes saved group or device values ineffective, setGlobalPolicy lists them in `ignored`, and the Policy page reports the counts. The values stay stored and apply again if the lock is removed.
- getEffectivePolicy returns the list of locked keys.

A lock applies to the policy layers on the dashboard. It does not lock the setting inside the HopToDesk client: with Remote Terminal set to Allow and locked, a user could still switch it on and off in the client's Settings.

## Devices in several groups

The groups of a device are merged into one group layer before the device override is applied. When two groups set the same key:

- A switch (deny or force) is true if any group sets it to true.
- approval_countdown and recording_retention_days take the highest value.
- session_timeout takes the shortest value that is not 0. A value of 0 means no timeout and loses to any other value.
- session_rights_strictest and other keys take the value of the first group (alphabetically by group name) that sets them.

The Effective policy view shows each layer and the groups the device belongs to. The older setDeviceGroup action is kept for compatibility: it replaces the memberships the caller may change with a single group, or clears them.

## Setting values

- Deny settings (file_transfer, clipboard, keyboard, audio, remote_printing, terminal, tunnel, kvm, sensor_reads, usb_devices): false blocks, true allows.
- Allow means not blocked. It does not switch the client's own setting on. For terminal on client 1.46.99, a policy of Allow (locked) left Remote Terminal off on a PC where it was off: the connection failed with "Terminal is not enabled on the remote machine", and the user could still change the setting in the client. To turn it on, import a settings file (see CLIENT-SETTINGS.md and `tools/set-terminal.ps1`).
- Force settings (recording, require_approval, direct_connections, remote_printing_on, skip_approval_file_transfer, skip_approval_terminal, settings_admin_only, keep_screen_on, lock_after_session): true forces the setting on.
- Numbers: approval_countdown (0 to 300 seconds), recording_retention_days (0 to 3650), session_timeout (0 to 1000000).
- session_rights_strictest: an object that is passed to the client unchanged. It has no editor in the dashboard.

A key that is not in this list is refused with `unknown policy key`. Group names can be up to 60 characters and must be unique.

## Connection passwords

- setPassword pushes a new connection password to the device (settings:password) and, unless save=false, stores it. Passwords are 8 to 64 characters of letters, digits and _ . ~ - so they can travel inside a connect link. Leave the password empty or send generate=true to get a random 16 character one back once. The device must be online.
- setPasswordMany does the same for 1 to 500 devices at once and reports each device. Offline devices are listed and skipped.
- A stored password has a status: pending until the device confirms the change, then ok. If the device reports a failure, the stored password is removed.
- savePassword stores the password a device already has (up to 128 characters), without changing the device.
- clearPassword forgets it.
- revealPassword shows the stored password to admins who hold passwords.reveal, and is audited.
- Storage is AES-256-GCM with SECRET_KEY, 64 hex characters. Generate one with: node -e "console.log(require('crypto').randomBytes(32).toString('hex'))". Without SECRET_KEY nothing is stored, and setPassword needs save=false. Keep the key outside the database and back it up, because stored passwords cannot be read without it. If the key changes, reveal fails with a message that the password could not be decrypted.
- getConnectionLink returns hoptodesk://connect/ID/PASSWORD when a link-safe password is stored, and records the request in the audit table. File transfer links never carry the password.

A connect link with a password in it is visible to the administrator's browser and to the local HopToDesk client. Only give the admin API to people allowed to connect to those devices.
