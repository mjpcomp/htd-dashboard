# Roadmap and checklist

Planned work, written down so nothing is lost between sessions. Tick a box when the work is done and tested. Nothing here is built yet unless it is ticked.

## 1. Devices page: columns

- [x] Add a User column. The value is the device's reported logged-in user (shown today as "Logged-in user" in the expanded view). Check first whether the device list already carries it; if not, add it to the list response on the server.
- [ ] Add the user to the search box. For an offline PC, show the last known user and mark it as last known.
- [ ] Column picker (a Columns button next to Refresh), remembered per browser like the sort and collapse choices. Extra columns to offer: OS, Local IP, Uptime, Client version, Wake-on-LAN, Model, Serial number.
- [ ] No Last seen column. The Status pill already says "Online" or "Offline, 11 min ago". Put the exact time in a hover tooltip.
- [ ] Compact Password column: show only the Stored pill, with View, Change, Save and Clear in a menu. Allow hiding the column.
- [x] Actions column: Connect stays visible; Files, Terminal and the rest go in a menu.
- [ ] Compact row density toggle.
- [ ] Saved views: a Support view (User, Status, Health bars, Connect) and an Admin view (all columns), switched from one dropdown.

## 2. Devices page: health display

- [x] Replace the CPU / Mem / Disk text with three small vertical bars labeled C, M and D. Each fills to its percentage and changes colour at the thresholds. Hover shows the exact value.
- [x] Sorting by the Health header uses the highest of CPU, memory and disk for each device, so a device near any limit rises to the top. Devices with no reading sort last, and offline devices use their last reported values. A hover note on the header says so.
- [ ] Default thresholds: amber from 75%, red from 90%, the same as the gauges in the expanded view. Disk may get its own thresholds later.
- [ ] Shade a thin stripe on the row's left edge, or the Health cell, by threshold. Do not tint the whole row, so it does not clash with the Online pill and the selected-row highlight.
- [ ] Later: per-group threshold overrides. A device in several groups uses the strictest group's thresholds.

## 3. Devices page: groups

Already in the page today (found in `public/index.html`): a "By group" view, a header row per group with device and online counts, collapsible sections remembered in the browser (`dev_collapsed`), and a "No group" section. The items below are what is still missing, so check each against the page before building it.

- [ ] Group sections inside the table: header bar with the group name, device count and online count, collapsible, with collapse all and expand all. Headers stay pinned while scrolling. Collapse state is remembered in the browser.
- [ ] A "No group" section at the bottom.
- [x] A narrow group list on the left (counts and an online dot per group) that collapses away. It sits under Devices in the sidebar on the Devices page, and hovering a row shows the online and offline counts.
- [x] The All groups dropdown is hidden. The sidebar list replaces it, and ticking several groups there shows their devices together.
- [ ] "By group" becomes the default view for a browser that has not chosen one.
- [x] List and Groups view buttons next to Refresh switch between the flat list and the grouped view.
- [x] Group header polish: a chevron that turns when a group opens, and a "N selected" count on each group header. The count updates as soon as the selection changes.
- [x] A checkbox on each group header selects or clears every device shown in that group. It shows a dash when only some are selected.
- [ ] Optional later: a card grid view, not the default.

## 3A. Locations (multi-site)

Design only. Nothing here is built. Write down the scope rules and the list of places that apply them before any code.

Why: one dealership has its main site, and some admins and managers also have their own devices at home. Today a home device has to sit in an ordinary group, so the people who can see that group see the dealership's groups around it. A separate location keeps it apart, and the people with off-site devices can be scoped to the dealership and to their own location only.

Model:

- [ ] A location is one value on each device, so a device is in exactly one location. Groups stay shared across locations: "Techs - Floor" means the same thing everywhere and one policy covers it. Separate copies of each group per location are not planned. Revisit only if sites need different policies.
- [ ] A default location for every existing device, so nothing changes until a second location exists.
- [ ] Create, rename and delete locations. A location that still has devices cannot be deleted.
- [ ] Invite codes get a destination location next to the destination group. Approving a quarantined device chooses its location.
- [ ] Move devices between locations, one at a time or in bulk, with an audit entry.

Visibility and scope:

- [ ] Admin scope becomes locations, and optionally groups inside them. Example: a manager is scoped to the dealership (some of its groups) plus their own home location, and sees nothing else.
- [ ] A private location, such as one person's home devices, is visible only to global admins and the people scoped to it. It does not appear in counts, search, tickets, sessions or the audit log for anyone else, using the same rules as the quarantine group.
- [ ] Every place that applies group scope today needs the same location check: device list and counts, search, tickets, sessions, audit log, Backstage, bulk actions, policy views and webhooks. List them first. A missed one would leak data between sites.
- [ ] Tests for a limited admin: they cannot see, count, search, act on or learn the name of a location outside their scope.

Interface:

- [ ] Sidebar: Devices, then locations, then groups. Each location row shows online and total devices and the same pie. Group counts under a location cover only that location.
- [ ] An admin who can see only one location does not get the location level. The page title shows its name instead.
- [ ] An optional Location column in the Columns picker.
- [ ] Group policy applies everywhere. Per-location overrides only if asked for later.

Not planned: separate tenants with their own accounts, data and branding. That is the README's "multi-tenant accounts" item and a much larger build.

## 4. Mobile view (HopToDesk has Android and iOS apps)

- [ ] On narrow screens the table becomes a card list: name, user, status pill, health bars, Connect, and a menu for the rest.
- [ ] The group list becomes a dropdown or slide-out panel. Larger tap targets.
- [ ] Hide Terminal on mobile: it depends on a link handler installed on technician PCs.
- [ ] Test whether the HopToDesk phone apps open the Connect link format. Not tested.
- [ ] Check that Backstage and the other dashboard pages are usable on a phone.
- [ ] See section 5C: the in-app Devices tab could give phones a device list without any web page.

## 5. Easy Access, in-app Devices tab and web connect

The client source was reviewed read-only (GitLab `hoptodesk/hoptodesk`, AGPL). Files read: `src/rendezvous_ws.rs`, `src/rendezvous_messages.rs`, `libs/hbb_common/src/api.rs`, `src/dashboard.rs`, `src/dashboard_devices.rs`, `src/client.rs`, `src/core_main.rs`, `src/desk.rs`, `src/server/session_rights.rs`, and the Easy Access functions of `src/server/connection.rs` (`easy_access_token_ok`, `easy_access_revoked`, `recheck_stored_rights`, read in full from the repository; the rest of that 12,000-line file was not read).

Decisions:

- Easy Access: possible. The device asks the dashboard it is linked to, so no HopToDesk-only key is involved. Build it (5A).
- In-app Devices tab (OAuth plus API actions): possible and valuable, but large. Build after Easy Access (5C).
- Desk links and SSO: later, if wanted (5D).
- Web client: not practical now (5E).

### 5A. Easy Access: what the device does

- The device accepts Easy Access only when the token is exactly 32 characters, the `enable-easy-access` option is `Y`, and the device is linked to a dashboard (or is a team-only build).
- It posts `{token, device_id}` as JSON to `<dashboard api>?action=verifyEasyAccess` (no login, no device key; `build_id` is added on custom builds). It accepts only if the reply has `ok: true` and a `dashboard_user_id` equal to the device's own account id.
- The reply also carries `authorized_by` (an object with `name` and `email`), `purpose` (a string; if the key is missing the device treats the connection as coming from a link), and `session_rights`.
- A verified token replaces the password. The device can also skip the approval prompt for file transfer and terminal, if that device policy is on.
- Verification happens once per connection: the device remembers the token for that connection. A reconnect verifies again, so a token must stay usable for the whole session, including reconnects.
- While a session runs, the device calls `<dashboard api>?action=checkEasyAccess` (same body): first 120 seconds after the connection starts, then every 120 seconds. It expects HTTP success and a boolean `ok`, plus `session_rights`.
- `ok: false` counts as a refusal. After a refusal the device asks again 15 seconds later, and after two refusals in a row it ends the session with "Connection not allowed". A revoke therefore takes effect about 15 seconds to 2 minutes 15 seconds after the admin clicks it.
- An unreachable dashboard, a non-success HTTP status (for example 403, 404 or 500) or a reply without a boolean `ok` counts as "no answer": the session stays up and the refusal count does not change. So a revoke must be answered with HTTP 200 and `{"ok": false}`. An `ok: true` answer resets the refusal count to zero.
- Rights from a re-check can only narrow the current rights, never widen them.
- With the "account access only" lock on (`account-access-only` = `Y`), password logins are refused and only a valid token gets in. Keep the lock off at first so a dashboard outage cannot lock technicians out.
- Failed attempts count towards the device's lockout (6 in a minute, 30 in total).

`session_rights` shape (anything missing or not a boolean `true` is OFF, except `privacy_mode`, which stays on unless it is `false`; if the whole object is missing the device applies NO limits, so always send it in full):

```json
{
  "rights": { "keyboard": true, "clipboard": true, "file_transfer": true,
              "terminal": false, "audio": true, "printing": false, "tunnel": false,
              "camera": false, "restart": false, "block_input": false,
              "recording": false, "switch_sides": false, "kvm": false,
              "usb": false, "privacy_mode": true },
  "ask_first": true,
  "when_no_user": "refuse"
}
```

- `ask_first` defaults to true: the person at the device gets a 60-second approval prompt. Send `false` for unattended access.
- `when_no_user: "connect"` lets the technician in at the login screen, but only when `ask_first` is true.

### 5A. How a token reaches the device

The desktop client parses links of the form `hoptodesk://connect/ID/PASSWORD/TOKEN/TOKEN_EX/NAME`. The fifth part after `connect` is `NAME` (the alias). `TOKEN_EX` is the Easy Access token: the client saves it for that device ID and uses it within 60 seconds. So the existing Connect button only needs to put a freshly minted 32-character token in the `TOKEN_EX` slot.

### 5A. Build checklist

- [ ] Token table: 32-character random token (no guessable parts), bound to device id, admin, purpose and rights, with a short use-by time for the first use and a state that stays valid for the length of the session (including reconnects) until it is revoked or ended.
- [ ] Mint a token when an admin clicks Connect, and put it in the `TOKEN_EX` slot of the link.
- [ ] Device endpoint `verifyEasyAccess`: unauthenticated, rate limited, constant-time token compare, replies in the shape above with the device's `dashboard_user_id`.
- [ ] Device endpoint `checkEasyAccess`: always HTTP 200 with a boolean `ok`. `ok: true` while the session stands; `ok: false` after revoke (never a 4xx for a revoked token), with an admin Revoke button. Expect a re-check about every 2 minutes per live session.
- [ ] Rights templates (per device or per group) that produce the `session_rights` object. Default unattended = `ask_first: false`; default attended = `ask_first: true`.
- [ ] Push the `enable-easy-access` setting to devices (the device also takes it from the deployment settings at enrollment).
- [ ] Audit log entry for each mint, verify, refuse and revoke, with the admin's name.
- [ ] Test on one PC: Connect with no stored password, then revoke during the session and confirm it ends within about 2 minutes 15 seconds.
- [ ] Decide later whether to turn on the account-access-only lock.

### 5B. Network settings and signal token

- The signal server is reached over a WebSocket: `ws://` or `wss://` host, then `/?user=<device id>&key=<8 hex>`, plus `&token=<signal_token>` when a token exists. The key is the first 4 bytes of SHA-256 of the device's public key; it identifies the device and is not a secret.
- `signal_token` is a field inside `api.json`, which the device reads from the shared config folder first. The dashboard's `getNetworkSettingsByInvite` answer can supply it. If our signal server ever needs a token, add `signal_token` to the `api.json` we write.
- When `custom-rendezvous-server` is set, the client accepts invalid TLS certificates for the signal connection. Note this in the setup docs.
- Signal messages are JSON with protocol `one-to-one`: ConnectRequest, Listening, RelayConnection, RelayReady, CloseSessions.

### 5C. In-app Devices tab (device list inside the HopToDesk app)

When a device is linked, the app can show a Devices tab that signs in against our dashboard. It needs:

- [ ] OAuth 2 with PKCE and dynamic client registration: `/oauth/register`, `/oauth/authorize`, `/oauth/token`, `/oauth/revoke`. The desktop app listens on `http://127.0.0.1:<port>/oauth/callback`; the phone app returns through `hoptodesk://oauth_callback`.
- [ ] API actions called with the bearer token at `<dashboard>/api?action=...`: `getConnectContext`, `getDevices`, `getDevicePassword`, `mintEasyAccessToken`, `getMySsoCode`, `wakeDevice`, `logActivity`.
- [ ] The `enable-dashboard-devices` option decides whether the tab shows.
- [ ] Unlinked devices that a technician types by ID can also get a token (`mintEasyAccessToken` with `by_id`).

This gives desktop and phone technicians a device list, Wake On LAN and Easy Access from inside the app. Test the phone sign-in first, because it decides how much of section 4 is still needed.

### 5D. Desk links and SSO (later)

- Desk links use tokens that start with `desk_` (128 characters at most). The device calls `deskLinkVerify` on the dashboard, and the main PC must be on the same local network, not relayed, with one step between desk positions. Device calls: `deskLinkToken`, `deskLinkVerify`, `deskLinkEnded`.
- SSO: a 32-character code is checked by running the local service with `--sso-login`. The dashboard side is `getMySsoCode`. Not planned.

### 5E. Web client

- The signal side is easy: the client already speaks WebSocket with a simple query-string login.
- The connection itself is not: it uses a relay or direct UDP-style link, ML-KEM-768 key exchange and signed peer keys. A browser cannot open those connections, so it would need a bridge service plus a full JavaScript or WebAssembly rewrite of the session layer.
- The open-source repository has no web client folder. The client links to `<dashboard>/pro/connect?id=<id>` for a web connect page on the dashboard's own address, but nothing sits behind it for us. The hosted web client (reported by a third party, not verified) has HopToDesk's own signal and relay addresses built in, so it should not reach our servers.
- Decision: not practical now. Revisit only if the phone app test in 5C fails and a browser connection is still wanted.

Still not implemented, from the README: Easy Access and SSO for devices, desk links, session recordings, multi-tenant accounts.

## 6. Wake On LAN (done)

- [x] `-WakeOnLan` switch in `tools/install-client.ps1`, and the matching parameter in `tools/action1-deploy.ps1`.
- [x] `tools/action1-set-wol.ps1` and `tools/set-wol.ps1` to check, turn on or turn off on installed PCs.
- [ ] Test the install-time seeding on a fresh PC: after the first start, is the Wake On LAN toggle still on?
- [ ] Run `tools/set-wol.ps1 -Mode Check` on one PC (the standalone copy has not been run as published).
- [ ] The device also accepts a `wol_send` event from the dashboard and sends the magic packet from its own LAN. Check whether our server's wake action uses this.
