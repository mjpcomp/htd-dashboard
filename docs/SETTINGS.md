# Settings reference

Settings live in three places.

| Where | What it holds | How it changes |
| --- | --- | --- |
| Environment variables | Server address, admin sign-in method, secrets, private network | Edit the environment and restart. For the Linux install in `INSTALL.md` that is `/etc/dashboard.env`. |
| `security.json` | Lockout, rate limits, sessions, passkeys, sign-in page branding, audit and log retention | Edit the file. The server checks it every 5 seconds (the audit and logging part about once a minute), so no restart is needed. It cannot be changed from the dashboard. |
| The dashboard | Shared token, quarantine and reviewers, webhooks, policies, roles and scopes, logo | Admin pages. Saved in the database. |

## security.json

The file is read from the path in `SECURITY_CONFIG`, or from `security.json` in the application folder (`/opt/dashboard/security.json` in the Linux install). With no file, every default below applies.

- A value that is missing or out of range is ignored with a warning in the server log, and the default is used.
- If the file is not valid JSON, or is not an object, the whole file is rejected and the previous settings stay in force. The audit log records `config_rejected`.
- Each load writes a `config_loaded` or `config_reloaded` audit entry with the changed values and a short hash of the file. The `startup` entry lists whether MFA is required, whether tokens are allowed or locked out, and the proxy setting.
- Check the file before saving it with `node localauth.js check-config`, run from the application folder with the same environment as the server.

### lockout, limits and session

| Key | Default | Allowed | What it does |
| --- | --- | --- | --- |
| `lockout.threshold` | 5 | 3 to 50 | Failed sign-in steps on one account before it is locked. The count goes back to zero after a successful sign-in, or with `node localauth.js unlock`. |
| `lockout.base_seconds` | 30 | 5 to 3600 | Length of the first lock. Each further failure doubles it. |
| `lockout.max_minutes` | 15 | 1 to 1440 | Longest a single lock can last. |
| `limits.ip_attempts` | 30 | 5 to 1000 | Attempts allowed from one address in the window. Password sign-in, second-factor checks, setup links and the branding email reveal each have their own counter. The counters are in memory and reset when the server restarts. |
| `limits.window_minutes` | 10 | 1 to 1440 | Length of that window. |
| `session.idle_minutes` | 120 | 5 to 10080 | A session ends after this long without activity. |
| `session.max_hours` | 12 | 1 to 720 | A session ends this long after sign-in, whatever the activity. |
| `session.stepup_minutes` | 10 | 1 to 60 | How long a sign-in or a fresh authenticator or passkey check counts as recent. See Step-up confirmation. |

The environment variables `SESSION_IDLE_MINUTES` and `SESSION_MAX_HOURS` set the starting values for the two session lengths. A value in `security.json` replaces them. An account keeps its 10 newest sessions, and changing the password signs out the others.

### webauthn (passkeys and security keys)

| Key | Default | What it does |
| --- | --- | --- |
| `rp_id` | empty | The hostname passkeys are tied to, for example `dashboard.example.com`. Set it for a real deployment. Left empty, passkeys are tied to whatever address the browser used, and the log warns. Passkeys saved under one `rp_id` do not work under another. |
| `rp_name` | Device Dashboard | Name shown by the browser when registering a passkey. Up to 60 characters. |
| `origins` | empty | Allowed origins. They must be `https://`, except `localhost`. When empty, `https://` plus `rp_id` is used. |
| `require_device_bound` | false | When true, only keys that cannot sync (hardware security keys) can be registered. Synced passkeys are refused. |
| `allow_totp_fallback` | true | When false, an account that has a passkey for the address can no longer use an authenticator code as the second step, and its last passkey cannot be removed. |
| `allow_localhost` | false | Off by default, so a production server only accepts passkeys for its real hostname. When true, passkeys also work when the browser address is `localhost`, which only happens when browsing from the server itself. Turn it on for testing, or to try passkeys before the hostname exists, and turn it off again afterwards. Authenticator-app sign-in does not need it. |

Passkeys need a hostname. They do not work on a bare IP address.

Up to and including the 2026-12-28 #02 release, `allow_localhost` defaulted to `true`, and `security.example.json` set it to `true`. From #03 the default is `false`. A `security.json` that sets the value explicitly keeps it. One that copied the old example still says `true`, so look for that line and set it to `false` on a production server.

### trusted_ips

A list of IP addresses or ranges such as `203.0.113.7` or `203.0.113.0/24` (IPv6 works too). Ranges broader than /8 (IPv4) or /16 (IPv6) are ignored.

This is not an allowlist and it does not restrict who can sign in. Sign-in attempts from a listed address skip the per-address rate limit and are not blocked by an account lockout. Failed password, second-factor, passkey and step-up attempts from it are logged as `not counted` instead of adding to the lockout, so guessing from that address is not slowed down. The second factor still applies, with its limit of 5 wrong codes per sign-in. Leave the list empty unless you have a reason, such as a monitoring system that signs in often. Behind a proxy the address is the client address the proxy reports, so `TRUST_PROXY` must be correct.

### branding

Shown on the sign-in page and in the legal text. Text has control characters and angle brackets removed. The email addresses are not in the page itself: they are only shown when someone clicks Show email address on a legal page, and that request is rate limited.

| Key | Default | Limit | Notes |
| --- | --- | --- | --- |
| `product_name` | empty | 60 characters | Product name. |
| `tagline` | empty | 160 characters | Line under the name. |
| `points` | empty | 5 lines, 80 characters each | Short bullet points. |
| `company_name` | empty | 100 characters | |
| `contact_email`, `privacy_email`, `security_email` | empty | 120 characters | Must be valid email addresses. |
| `legal_effective_date` | empty | 40 characters | |
| `retention` | empty | 80 characters | Text such as `12 months`. |
| `network_provider` | empty | 80 characters | |
| `show_legal` | true | true or false | Shows or hides the legal text. |
| `logo_style` | auto | `auto`, `transparent` or `plate` | How the logo sits on the page. |
| `logo_height` | 96 | whole number, 32 to 220 | Logo height in pixels. |

### Logo

The logo image is not in `security.json`. A global admin uploads it in the dashboard (Appearance) and it is stored in the database, so every admin sees the same one. It must be a PNG, SVG, JPEG, WebP or GIF of at most 512 KB, and the file content must match its type. Saving and clearing are audited as `save_logo` and `clear_logo`.

### audit and logging

What these settings do is explained in `AUDIT-AND-LOGGING.md`. The same rules apply as above: an invalid value is ignored with a warning and the default is used, and an unreadable file is rejected with the previous settings kept. This part of the file is re-read about once a minute.

| Key | Default | Allowed |
| --- | --- | --- |
| `audit.retention_days` | 365 | whole number, 30 to 3650 |
| `audit.archive_dir` | `audit-archive` | folder path, up to 260 characters, no control characters. Relative paths are relative to the application folder. |
| `audit.max_db_mb` | 2048 | 1 to 1048576 |
| `audit.reserve_percent` | 10 | 0 to 100 |
| `audit.min_free_mb` | 500 | 0 to 1048576. `0` turns off the free-disk check. |
| `audit.when_full` | `block` | `block` or `continue` |
| `logging.file` | true | true or false |
| `logging.dir` | `logs` | folder path, same rules as `archive_dir` |
| `logging.max_mb` | 10 | 1 to 1024 |
| `logging.keep` | 10 | whole number, 1 to 100 |

Audit entries written by this part: `audit_config_loaded`, `audit_config_reloaded`, `audit_config_rejected`, `audit_storage` (when the storage level changes) and `audit_archive`.

## Sign-in rules

- Usernames are 3 to 32 characters: lowercase letters, digits, dot, dash and underscore, starting with a letter or digit.
- Passwords are 12 to 256 characters, with at least 5 different characters, and must not contain the username. They are stored with scrypt.
- Authenticator codes are 6 digits. The code before and after the current one are accepted, and a code works once.
- Each account gets 10 backup codes, each usable once. Making new ones needs the password and a code.
- A sign-in lasts 10 minutes from the password step and allows 5 wrong second-factor codes (8 while setting up an authenticator).
- Setup links last `SETUP_LINK_HOURS`.
- Lockouts and lost devices are handled from the server console. See Recovery and checks in `INSTALL.md` for `list`, `unlock`, `reset` and `passkeys-clear`.

## Step-up confirmation

Some actions ask for a fresh authenticator code or passkey when the last check on the session is older than `session.stepup_minutes`. The check applies to:

- Viewing, setting, saving or clearing device passwords, including setting one password on many devices.
- Running a command, raw MCP, and Backstage actions that change a device, including the bulk Backstage actions.
- Removing devices, one at a time or in bulk.
- Creating invite codes, the global policy, network settings and client settings.
- Enrollment settings (quarantine, reviewers, webhook), ticket settings, and testing either webhook.
- Managing admins, roles, tokens, admin settings, setup links, resets and session revocation.

It does not apply to viewing devices, connecting, files, notes, wake, group and per-device policy, approving or quarantining devices, or revoking invite codes. A bearer token, when tokens are allowed, is not asked.

## Environment variables

### Server

| Variable | Default | What it does |
| --- | --- | --- |
| `PORT`, `BIND` | `3000`, `0.0.0.0` | Where the server listens. Use `BIND=127.0.0.1` when a proxy runs on the same machine. |
| `DB_PATH` | `./dashboard.db` | SQLite database file. |
| `TRUST_PROXY` | none | How many proxies sit in front of the server. `1` for one, such as a Cloudflare Tunnel. `true` means 1, a number is a hop count, and any other value is passed to Express as is. Needed for correct client addresses, rate limits and secure cookies. |
| `SECURITY_CONFIG` | `./security.json` | Path of the security settings file. |
| `ACCOUNT_ID`, `ACCOUNT_NAME` | `acct-1`, `My Organization` | Account details sent to devices. `ACCOUNT_ID` must not start with `DASH-`. |
| `MAX_DEVICES` | `0` | Cap on enrolled devices. `0` means no cap. |
| `UPDATE_CHECK` | on | Set to `off` to stop the check for a newer version. The check runs shortly after start and then every 6 hours. Only unrestricted global admins see the result. See Updating in `INSTALL.md`. |
| `UPDATE_CHECK_URL` | the repo's raw `version.json` on GitHub | Where the check looks. Point it at your own copy of `version.json` if you run a fork. |
| `DEBUG_EVENTS` | off | When set, the log records the name of every event a device sends. For troubleshooting only. |

### Admin sign-in

`SECRET_KEY` is required for local sign-in. Without it the server logs `local sign-in is OFF` and only the first-layer method below works.

| Variable | Default | What it does |
| --- | --- | --- |
| `SECRET_KEY` | none | 64 hex characters. Encrypts stored device passwords and authenticator secrets, and signs backup codes. Losing it makes them unreadable. |
| `BOOTSTRAP_ADMINS` | none | Comma-separated emails created as global admins at startup if they do not exist. |
| `AUTH_REQUIRE_MFA` | `true` | Set to `false` only for testing. |
| `ALLOW_API_TOKENS` | `false` | Once a global admin has a password and an authenticator, every bearer token (shared and personal) is refused. Set to `true` to keep tokens working. |
| `SETUP_LINK_HOURS` | `24` | How long a setup link from the Admins page lasts. |
| `TOTP_ISSUER` | `Device Dashboard` | Name shown in authenticator apps. |
| `COOKIE_SECURE` | auto | `true` or `false` forces the Secure flag. Auto uses the connection. A secure cookie is named `__Host-htd_session`. |
| `PUBLIC_HOST` | none | The hostname the browser uses, for the same-origin check on sign-in requests. When unset, the proxy's forwarded host (if `TRUST_PROXY` is on) or the Host header is used. |

### First-layer admin method (AUTH_MODE)

`AUTH_MODE` chooses how requests that have no signed-in session are authenticated. Sessions from local sign-in are checked first. `docs/DEPLOY.md` has the Cloudflare Tunnel and Access setup.

| Mode | What it needs | Notes |
| --- | --- | --- |
| `token` (default) | `ADMIN_TOKEN` | The shared bearer token. The server will not start without it, even when tokens are locked out by sign-in setup. |
| `proxy` | `AUTH_PROXY_SECRET` | Trusts a header set by your own proxy. `AUTH_PROXY_HEADER` (default `x-forwarded-user`) names the header with the user, and `AUTH_PROXY_SECRET_HEADER` (default `x-proxy-secret`) the header carrying the secret. Without a secret the server refuses to start, unless `AUTH_PROXY_INSECURE=true` and the app is reachable only through the proxy. |
| `cf-access` | `CF_ACCESS_TEAM`, `CF_ACCESS_AUD` | Checks the signed Cloudflare Access token on each request: signature, audience, issuer and expiry. |
| `none` | nothing | No first-layer authentication. The server logs a warning. |

Extra variables for these modes:

- `AUTH_ALLOW_TOKEN=true` also accepts `ADMIN_TOKEN` in `proxy` and `cf-access` modes.
- `AUTH_ALLOWED_USERS` is a comma-separated list of identities allowed through in `proxy` and `cf-access` modes. When empty, any identity that has an active admin record is accepted.
- A user who passes the gateway but has no matching admin record is refused. Set the admin's sign-in email on the Admins page.

### Private network and optional features

| Variable | Default | What it does |
| --- | --- | --- |
| `SIGNAL_HOST`, `SIGNAL_PORT` | none, `80` | Signal server pushed to devices at enrollment. |
| `SIGNAL_SSL_HOST`, `SIGNAL_SSL_PORT` | none, `443` | TLS signal server. |
| `TURN_HOST`, `TURN_PORT`, `TURN_USERNAME`, `TURN_PASSWORD`, `TURN_PROTOCOL` | none, `3478`, empty, empty, `turn` | Relay server pushed to devices. Only sent when `TURN_HOST` is set. |
| `ENABLE_RUN_COMMAND` | off | Allows the run-command action on devices. It also needs the `backstage.command` permission and a confirmation. Commands time out after 30 seconds by default, and 120 at most. |
| `ENABLE_RAW_MCP` | off | Allows raw `tools/call` requests to a device. Off, only the named Backstage operations work. |
| `ALLOW_PERMANENT_SKIP_CODES` | off | Allows invite codes that skip quarantine to have no expiry and no device limit, and an expiry longer than 90 days. For closed networks only. |

The network settings are sent only to a device with a valid invite code or a registered device key, and only when `SIGNAL_HOST` or `SIGNAL_SSL_HOST` is set. Without them the client logs `getNetworkSettingsByInvite: not successful or not available`, which is harmless.

## Settings in the dashboard

| Setting | Where | Details |
| --- | --- | --- |
| Shared token on or off, and the name it signs in as | Admin settings | `docs/ADMINS.md` |
| Roles, permissions, group scope, personal tokens | Admins | `docs/ADMINS.md` |
| Quarantine on or off, reviewers, enrollment webhook | New devices, Settings | `ENROLLMENT.md` |
| Invite codes: label, expiry, device limit, skip quarantine | New devices, Invite codes | `ENROLLMENT.md` |
| Ticket webhook, signing secret, branding shown in the client, retention | Tickets, Settings | `docs/TICKETS.md` |
| Global, group and per-device policy | Policy | `docs/POLICY.md` |
| Client settings pushed to devices | Devices | `docs/CLIENT-SETTINGS.md` |
| Logo image | Dashboard, global admins only | The Logo section above |

## Limits

| Item | Limit |
| --- | --- |
| Device note | 4000 characters. The Devices list shows the first 200. |
| Tags | 20 per device, 30 characters each. Duplicates are dropped. |
| Admin display name, role name, group name | 60 characters. |
| Invite code label | 80 characters. |
| Invite code expiry and uses | 365 days (8760 hours) and 100,000 uses. Codes that skip quarantine: 90 days, unless `ALLOW_PERMANENT_SKIP_CODES` is on. |
| Webhook URL and secret | 500 and 200 characters. The URL must start with `http://` or `https://`. |
| Webhook delivery | 3 attempts, 10 seconds each, with a 2 and then 4 second pause. |
| Devices per bulk action | Remove 200. Backstage and wake 100, 8 at a time. Approve or send to quarantine 200. Client settings 200. Set one password 500. |
| Connection password | 8 to 64 characters: letters, digits and `_ . ~ -`. A generated password is 16 characters and leaves out look-alike characters such as 0, O, 1, l and I. |
| Raw MCP request | Times out after 30 seconds. |
| Tickets | See `docs/TICKETS.md`. |
