# Roadmap and checklist

Planned work, written down so nothing is lost between sessions. Tick a box when the work is done and tested. Nothing here is built yet unless it is ticked.

## 1. Devices page: columns

- [ ] Add a User column. The value is the device's reported logged-in user (shown today as "Logged-in user" in the expanded view). Check first whether the device list already carries it; if not, add it to the list response on the server.
- [ ] Add the user to the search box. For an offline PC, show the last known user and mark it as last known.
- [ ] Column picker (a Columns button next to Refresh), remembered per browser like the sort and collapse choices. Extra columns to offer: OS, Local IP, Uptime, Client version, Wake-on-LAN, Model, Serial number.
- [ ] No Last seen column. The Status pill already says "Online" or "Offline, 11 min ago". Put the exact time in a hover tooltip.
- [ ] Compact Password column: show only the Stored pill, with View, Change, Save and Clear in a menu. Allow hiding the column.
- [ ] Actions column: Connect stays visible; Files, Terminal and the rest go in a menu.
- [ ] Compact row density toggle.
- [ ] Saved views: a Support view (User, Status, Health bars, Connect) and an Admin view (all columns), switched from one dropdown.

## 2. Devices page: health display

- [ ] Replace the CPU / Mem / Disk text with three small vertical bars labeled C, M and D. Each fills to its percentage and changes colour at the thresholds. Hover shows the exact value.
- [ ] Default thresholds: amber from 75%, red from 90%, the same as the gauges in the expanded view. Disk may get its own thresholds later.
- [ ] Shade a thin stripe on the row's left edge, or the Health cell, by threshold. Do not tint the whole row, so it does not clash with the Online pill and the selected-row highlight.
- [ ] Later: per-group threshold overrides. A device in several groups uses the strictest group's thresholds.

## 3. Devices page: groups

- [ ] Group sections inside the table: header bar with the group name, device count and online count, collapsible, with collapse all and expand all. Headers stay pinned while scrolling. Collapse state is remembered in the browser.
- [ ] A "No group" section at the bottom.
- [ ] A narrow group list on the left (counts and an online dot per group) that collapses away. Replaces the All groups dropdown for jumping between groups.
- [ ] "By group" becomes the default view for a browser that has not chosen one.
- [ ] Optional later: a card grid view, not the default.

## 4. Mobile view (HopToDesk has Android and iOS apps)

- [ ] On narrow screens the table becomes a card list: name, user, status pill, health bars, Connect, and a menu for the rest.
- [ ] The group list becomes a dropdown or slide-out panel. Larger tap targets.
- [ ] Hide Terminal on mobile: it depends on a link handler installed on technician PCs.
- [ ] Test whether the HopToDesk phone apps open the Connect link format. Not tested.
- [ ] Check that Backstage and the other dashboard pages are usable on a phone.

## 5. Easy Access and web connect (review first, build later)

The README lists Easy Access and SSO for devices as not implemented. Official behaviour: the device must be linked to a dashboard, the dashboard authorizes and logs every connection, and the switch on the device follows the dashboard setting. Official web connect runs in the browser through web.hoptodesk.com. A third-party project reports that the hosted web client has HopToDesk's signal and relay addresses built in and that HopToDesk does not ship a self-hostable web client. Treat that report as a lead, not as fact.

Our devices use our own signal and relay servers, so the hosted web client probably cannot reach them.

Read-only review of the public client source (AGPL; the project is `hoptodesk` on GitLab):

- [ ] Easy Access: what does the device check before it accepts a connection with no password, and who signs it? If it checks a key only HopToDesk holds, we cannot recreate it. If it accepts a token from the dashboard it is linked to, we can.
- [ ] Which dashboard messages Easy Access needs, compared with what `docs/PROTOCOL.md` already covers.
- [ ] Web client: is any browser client code in the open-source repo, and which server addresses does it use? Can it point at our own signal and relay servers?
- [ ] Write the findings into this file, with the decision: build, build later, or not possible.
- [ ] Only then plan the build. A web client of our own is large (video decoding, input and encryption in the browser) and is only practical if the browser code is in the open source.

Still not implemented, from the README: Easy Access and SSO for devices, desk links, session recordings, multi-tenant accounts.

## 6. Wake On LAN (done)

- [x] `-WakeOnLan` switch in `tools/install-client.ps1`, and the matching parameter in `tools/action1-deploy.ps1`.
- [x] `tools/action1-set-wol.ps1` and `tools/set-wol.ps1` to check, turn on or turn off on installed PCs.
- [ ] Test the install-time seeding on a fresh PC: after the first start, is the Wake On LAN toggle still on?
- [ ] Run `tools/set-wol.ps1 -Mode Check` on one PC (the standalone copy has not been run as published).
