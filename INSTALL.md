# Installing the dashboard

Pick one: Windows, Linux or Docker. All three need the same things first.

1. A server that the HopToDesk devices can reach over HTTPS, with WebSockets allowed.
2. A hostname for it. Do not put the hostname in this repository.
3. A `SECRET_KEY` (64 hex characters). Keep a copy somewhere safe. Without it, stored device passwords and authenticator secrets cannot be read.

Generate the key once:

    node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"

## HTTPS

The client requires `https://` and `wss://`, so the dashboard sits behind something that handles TLS. Either of these works:

- **Reverse proxy** (Caddy, nginx, IIS with ARR, and so on) on the same machine, forwarding to `127.0.0.1:3000`. Forward `/api`, `/admin` and `/socket.io/`, and allow WebSocket upgrades. Set `BIND=127.0.0.1` and `TRUST_PROXY=1`.
- **Cloudflare** (proxied record with WebSockets on, or a Cloudflare Tunnel). Set `TRUST_PROXY=1`.

A minimal Caddy site looks like this:

    dashboard.example.com {
        reverse_proxy 127.0.0.1:3000
    }

Caddy gets and renews the certificate itself and handles WebSockets without extra settings.

## Windows

1. Install Node.js 22.13 or newer (Node 24 LTS is the better choice) from nodejs.org.
2. Get the code and install the dependencies:

       git clone https://github.com/mjpcomp/htd-dashboard.git
       cd htd-dashboard
       npm install

3. Create the settings:

       Copy-Item .env.example .env
       Copy-Item security.example.json security.json

   Edit `.env` (at least `SECRET_KEY`, `ADMIN_TOKEN` and `BOOTSTRAP_ADMINS`) and `security.json` (branding, and `webauthn.rp_id` once the hostname is known). The server does not load `.env` by itself. For a manual run, pass it in:

       node --env-file=.env server.js

4. Run it as a service so it starts at boot. NSSM is a simple option:

       nssm install DeviceDashboard "C:\Program Files\nodejs\node.exe" server.js
       nssm set DeviceDashboard AppDirectory "C:\path\to\htd-dashboard"
       nssm set DeviceDashboard AppEnvironmentExtra SECRET_KEY=<key> ADMIN_TOKEN=<token> BOOTSTRAP_ADMINS=you@example.com TRUST_PROXY=1
       nssm start DeviceDashboard

   Keep the service account's access to the folder narrow: it needs write access to the database, `logs` and `audit-archive` only.
5. Open the firewall for the proxy only (443). Do not expose port 3000.

## Linux

### Quick setup on Ubuntu

For an Ubuntu Server behind a Cloudflare Tunnel that runs on another machine, `tools/setup-dashboard.sh` does the manual steps below. Download it and run it with sudo:

    curl -fsSL https://raw.githubusercontent.com/mjpcomp/htd-dashboard/main/tools/setup-dashboard.sh -o setup-dashboard.sh
    sudo bash setup-dashboard.sh

It asks for the dashboard hostname, the IP address of the machine that runs cloudflared, and the sign-in identity of the first global admin. To skip the questions, pass them in: `sudo env HOST=htd.example.com TUNNEL_IP=10.0.0.5 ADMIN=you@example.com bash setup-dashboard.sh`.

Then it does this:

1. Installs the packages and Node.js 24.
2. Creates the `dashboard` account and clones the code into `/opt/dashboard`, owned by that account.
3. Writes `/etc/dashboard.env` with a new `SECRET_KEY` and `ADMIN_TOKEN`, and creates `security.json` with your hostname as the passkey `rp_id`.
4. Installs and starts the systemd service.
5. Turns on the firewall with SSH open and port 3000 open only to the machine that runs cloudflared. Set `SKIP_FIREWALL=1` to leave the firewall alone.
6. Checks `/healthz` and prints the route to add in Cloudflare.

Running it again is safe. It keeps the existing settings, pulls the latest code and rewrites the service file. Copy `SECRET_KEY` somewhere safe straight away (`sudo grep SECRET_KEY /etc/dashboard.env`). Update later with `tools/update.sh` (see Updating).

### Manual setup

1. Install Node.js 22.13 or newer and git.
2. Create a user and fetch the code:

       sudo useradd --system --home /opt/dashboard --shell /usr/sbin/nologin dashboard
       sudo git clone https://github.com/mjpcomp/htd-dashboard.git /opt/dashboard
       cd /opt/dashboard
       sudo npm install --omit=dev
       sudo cp security.example.json security.json

3. Put the settings in an environment file that only root can read, `/etc/dashboard.env`:

       SECRET_KEY=<64 hex characters>
       ADMIN_TOKEN=<long random string>
       BOOTSTRAP_ADMINS=you@example.com
       BIND=127.0.0.1
       TRUST_PROXY=1
       DB_PATH=/var/lib/dashboard/dashboard.db

       sudo chmod 600 /etc/dashboard.env
       sudo mkdir -p /var/lib/dashboard && sudo chown dashboard: /var/lib/dashboard
       sudo chown -R dashboard: /opt/dashboard/logs /opt/dashboard/audit-archive 2>/dev/null || true

4. Create `/etc/systemd/system/dashboard.service`:

       [Unit]
       Description=Device dashboard
       After=network.target

       [Service]
       User=dashboard
       WorkingDirectory=/opt/dashboard
       EnvironmentFile=/etc/dashboard.env
       ExecStart=/usr/bin/node server.js
       Restart=on-failure
       NoNewPrivileges=true
       ProtectSystem=full
       ReadWritePaths=/var/lib/dashboard /opt/dashboard

       [Install]
       WantedBy=multi-user.target

       sudo systemctl daemon-reload
       sudo systemctl enable --now dashboard

   Logs also go to the journal (`journalctl -u dashboard`). If you rely on the journal's rotation, set `"logging": { "file": false }` in `security.json`.

## Docker

The image uses Node 22, runs as a non-root user, and keeps the database in the `/data` volume. Everything the server writes must live under `/data`, or it is lost when the container is rebuilt. The image's app folder is not writable.

1. Create `.env` from `.env.example` and set `SECRET_KEY`, `ADMIN_TOKEN`, `BOOTSTRAP_ADMINS` and `TRUST_PROXY=1`. Add:

       SECURITY_CONFIG=/data/security.json

2. Create `security.json` for the container, with these paths:

       {
         "logging": { "dir": "/data/logs" },
         "audit": { "archive_dir": "/data/audit-archive" }
       }

   Add your branding and webauthn sections too. Copy it into the volume after the first start, for example:

       docker compose up -d
       docker compose cp security.json dashboard:/data/security.json
       docker compose exec -u root dashboard chown node:node /data/security.json

3. The compose file publishes port 3000. Bind it to localhost when a proxy runs on the same host, by changing the port line to `'127.0.0.1:3000:3000'`.
4. Back up the `dashboard-data` volume.

## First sign-in

1. Start the server. The startup lines list the settings in force.
2. Open `/admin/` through the proxy and sign in. While no global admin has finished setup, the `ADMIN_TOKEN` works. Accounts listed in `BOOTSTRAP_ADMINS` start as global admins.
3. A global admin creates each admin from the Admins page, which gives a one-time setup link. The person opens it, chooses a password and enrolls an authenticator app or a passkey. Links last `SETUP_LINK_HOURS` (24 by default). After a global admin finishes setup, token sign-in is turned off unless `ALLOW_API_TOKENS=true`.
4. Add a passkey or security key as soon as you can, and keep backup codes somewhere safe.

## Recovery and checks

`localauth.js` has a command line for lockouts and lost devices. Run it from the project folder, with the same environment as the server (`DB_PATH` and `SECRET_KEY`). In Docker, run it inside the container, for example `docker compose exec dashboard node localauth.js list`.

| Command | What it does |
| --- | --- |
| `node localauth.js list` | Lists the local sign-in accounts. |
| `node localauth.js unlock <username>` | Clears a lockout for one account. `--all` clears every account. |
| `node localauth.js reset <username>` | Starts the account over. It removes the password, authenticator, backup codes and passkeys, ends the account's sessions, and prints a new setup link. |
| `node localauth.js passkeys-clear <username> [host]` | Removes the account's passkeys, optionally only those for one hostname. Use it after the dashboard moves to a new hostname. |
| `node localauth.js check-config` | Checks `security.json`. |

Keep at least one global admin whose sign-in works. If every global admin is locked out, `unlock` or `reset` from the server console is the way back in. A running server picks up `unlock` and `reset` within a couple of seconds, with no restart.

## New devices and invite codes

New devices wait for approval in a hidden group before they appear for most admins. Invite codes, reviewers, bulk actions and removal are described in `ENROLLMENT.md`. For a planned rollout, create a code that skips quarantine on the New devices page. It needs an expiry time, a device limit, or both.

## The Terminal button

The Terminal button opens a link of the form `htdterm://<device id>`. Each technician PC needs a one-time registration that makes that link run `hoptodesk.exe --terminal`. Run this once on each PC. It asks for administrator approval if it isn't already elevated, or deploy it as a SYSTEM script through Action1:

    powershell -ExecutionPolicy Bypass -File tools\install-terminal-link.ps1

Use `-Remove` to undo it. The device must also have Remote Terminal switched on in HopToDesk, or through the `terminal` policy setting.

## Backups

Back up three things: the database, `security.json`, and `SECRET_KEY`. Copy `audit-archive` somewhere the server cannot write if you need an audit record that cannot be altered.

## Updating

The sidebar (bottom left) shows the running version, for example `2026-12-28 #03`. The number is a date plus a revision. An unrestricted global admin also sees an Update available note under it, and a message once per browser session, when the `version.json` on GitHub is newer. The server looks about 5 seconds after it starts and then every 6 hours, so a new release can take up to 6 hours to be noticed. Restarting the service checks straight away. Set `UPDATE_CHECK=off` to stop the check, or `UPDATE_CHECK_URL` to look at your own copy.

The dashboard never updates itself. You pull the new code and restart. On Linux, `tools/update.sh` does that safely.

### Linux: the update script

Run it as root from the application folder:

    cd /opt/dashboard
    sudo bash tools/update.sh --check      # report only. Exit code 10 means an update is available
    sudo bash tools/update.sh              # show what changed, ask, then update
    sudo bash tools/update.sh --rollback   # go back to the version before the last update

An update does this, in order:

1. Fetches from GitHub and shows the running and available versions and the list of changes. It stops if the checkout has local edits, is not on `main`, or cannot be fast-forwarded.
2. Asks before going on. `--yes` skips the question.
3. Saves a backup in `/var/backups/dashboard/<date-time>`: a consistent copy of the database, the environment file and `security.json`. Only root can read it, because the environment file holds `SECRET_KEY`. The newest 10 are kept. If the database backup fails, nothing is changed.
4. Pulls the new code as the account that owns the folder (so git does not complain about ownership), runs `npm install --omit=dev`, and checks every `.js` file for syntax errors.
5. Restarts the service and waits up to 30 seconds for it to answer on `/healthz` and stay up.
6. If step 4 or 5 fails, puts the old code back and restarts it.

The script writes a log to `/var/log/dashboard-update.log`. It uses these optional environment variables: `APP_DIR` (default `/opt/dashboard`), `SERVICE` (`dashboard`), `ENV_FILE` (`/etc/dashboard.env`), `BRANCH` (`main`), `BACKUP_DIR`, `KEEP` and `LOG`. It reads `DB_PATH`, `PORT` and `SECURITY_CONFIG` from the environment file.

`--rollback` puts the code back to the commit recorded before the last update. It does not change the database. If an update changed the database, restore the backup too: stop the service, copy `dashboard.db` from the backup folder over the file named by `DB_PATH`, give it back to the service account (`sudo chown dashboard: <file>`), and start the service. Delete the old `-wal` and `-shm` files next to the database first.

Devices reconnect by themselves within seconds, and signed-in admins stay signed in, because sessions are kept in the database. Reload the admin pages with Ctrl+F5 afterwards.

### Linux: by hand

    sudo -H -u dashboard git -C /opt/dashboard pull --ff-only
    cd /opt/dashboard && sudo npm install --omit=dev
    sudo systemctl restart dashboard
    sudo journalctl -u dashboard --since "1 minute ago" --no-pager | grep -v "POST /admin/api"

Replace `dashboard` in the first line with the account that owns `/opt/dashboard` (`ls -ld /opt/dashboard/.git`). Running `sudo git` as another user fails with "detected dubious ownership". Take a virtual machine snapshot or a database backup first.

### Windows and Docker

Windows: stop the service (`nssm stop DeviceDashboard`), run `git pull --ff-only` and `npm install --omit=dev` in the folder, then `nssm start DeviceDashboard`.

Docker: run `git pull --ff-only`, then `docker compose up -d --build`. Settings and data live in the `dashboard-data` volume and are kept.
