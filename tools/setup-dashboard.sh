#!/usr/bin/env bash
# Sets up htd-dashboard on Ubuntu Server (written for 26.04 LTS) behind a Cloudflare Tunnel that runs on another machine.
# Run with sudo:  sudo bash setup-dashboard.sh
# It is safe to run again: it keeps an existing /etc/dashboard.env and security.json, pulls the latest code and rewrites the service file.
# To skip the questions, pass HOST, TUNNEL_IP and ADMIN:  sudo env HOST=htd.example.com TUNNEL_IP=10.0.0.5 ADMIN=you@example.com bash setup-dashboard.sh
# SKIP_FIREWALL=1 leaves the firewall alone (TUNNEL_IP is then not needed).
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Run this with sudo."; exit 1; }
export DEBIAN_FRONTEND=noninteractive

HOST="${HOST:-}"
TUNNEL_IP="${TUNNEL_IP:-}"
ADMIN="${ADMIN:-}"
SKIP_FIREWALL="${SKIP_FIREWALL:-0}"
[ -n "$HOST" ] || read -rp "Dashboard hostname (for example htd.example.com): " HOST
if [ "$SKIP_FIREWALL" != "1" ] && [ -z "$TUNNEL_IP" ]; then
  read -rp "IP address of the machine that runs cloudflared: " TUNNEL_IP
fi
[ -n "$ADMIN" ] || read -rp "Sign-in identity for the first global admin (for example you@example.com): " ADMIN

[[ "$HOST" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ && "$HOST" == *.* ]] || { echo "That hostname does not look right."; exit 1; }
if [ "$SKIP_FIREWALL" != "1" ]; then
  [[ "$TUNNEL_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || { echo "That is not an IPv4 address."; exit 1; }
fi
[ -n "$ADMIN" ] || { echo "The admin identity cannot be empty."; exit 1; }

APP=/opt/dashboard
DATA=/var/lib/dashboard
ENV_FILE=/etc/dashboard.env

echo "== Packages"
apt-get update
apt-get install -y curl git ufw ca-certificates openssl

echo "== Node.js 24 from NodeSource"
if ! command -v node >/dev/null || [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 24 ]; then
  curl -fsSL https://deb.nodesource.com/setup_24.x -o /tmp/nodesource_setup.sh
  bash /tmp/nodesource_setup.sh
  apt-get install -y nodejs
fi
node -v
NODE_BIN="$(command -v node)"

echo "== Service user and code"
id dashboard >/dev/null 2>&1 || useradd --system --home "$APP" --shell /usr/sbin/nologin dashboard
mkdir -p "$APP"
if [ -d "$APP/.git" ]; then
  OWNER="$(stat -c %U "$APP/.git")"
  sudo -H -u "$OWNER" git -C "$APP" pull --ff-only
else
  [ -z "$(ls -A "$APP")" ] || { echo "$APP exists and is not empty, and it is not a git checkout. Move it away and run this again."; exit 1; }
  chown dashboard:dashboard "$APP"
  sudo -H -u dashboard git clone https://github.com/mjpcomp/htd-dashboard.git "$APP"
fi
(cd "$APP" && npm install --omit=dev)

mkdir -p "$DATA" "$APP/logs" "$APP/audit-archive"

echo "== Settings"
if [ ! -f "$ENV_FILE" ]; then
  (
    umask 077
    cat > "$ENV_FILE" <<EOF
SECRET_KEY=$(openssl rand -hex 32)
ADMIN_TOKEN=$(openssl rand -hex 24)
BOOTSTRAP_ADMINS=$ADMIN
PORT=3000
BIND=0.0.0.0
TRUST_PROXY=1
DB_PATH=$DATA/dashboard.db
EOF
  )
  chmod 600 "$ENV_FILE"
  echo "Created $ENV_FILE. Copy SECRET_KEY somewhere safe (sudo grep SECRET_KEY $ENV_FILE): without it, stored passwords cannot be read."
else
  echo "Keeping the existing $ENV_FILE"
fi

if [ ! -f "$APP/security.json" ]; then
  cp "$APP/security.example.json" "$APP/security.json"
  HOST="$HOST" APP="$APP" "$NODE_BIN" - <<'JS'
const fs = require('fs');
const f = process.env.APP + '/security.json';
const j = JSON.parse(fs.readFileSync(f, 'utf8'));
j.webauthn = Object.assign({}, j.webauthn, { rp_id: process.env.HOST });
fs.writeFileSync(f, JSON.stringify(j, null, 2) + '\n');
JS
  echo "Created security.json with the passkey hostname set to $HOST"
fi
chown -R dashboard:dashboard "$APP" "$DATA"

echo "== Service"
cat > /etc/systemd/system/dashboard.service <<EOF
[Unit]
Description=Device dashboard
After=network.target

[Service]
User=dashboard
WorkingDirectory=$APP
EnvironmentFile=$ENV_FILE
ExecStart=$NODE_BIN server.js
Restart=on-failure
NoNewPrivileges=true
ProtectSystem=full
ReadWritePaths=$DATA $APP

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable dashboard
systemctl restart dashboard

echo "== Firewall"
if [ "$SKIP_FIREWALL" = "1" ]; then
  echo "Skipped (SKIP_FIREWALL=1)."
else
  ufw default deny incoming
  ufw default allow outgoing
  ufw allow 22/tcp
  ufw allow from "$TUNNEL_IP" to any port 3000 proto tcp
  ufw --force enable
fi

echo "== Check"
OK=0
for i in $(seq 1 20); do
  if curl -fsS http://127.0.0.1:3000/healthz >/dev/null 2>&1; then OK=1; break; fi
  sleep 1
done
if [ "$OK" = 1 ]; then
  echo "The dashboard is running."
else
  echo "The dashboard did not answer. See: journalctl -u dashboard -n 50"
  exit 1
fi
IP="$(hostname -I | awk '{print $1}')"
cat <<EOF

Next, in the Cloudflare dashboard (Networking > Tunnels > your tunnel > Routes):
  Published application:  $HOST  ->  Service URL  http://$IP:3000
Protect only /admin* with Cloudflare Access if you use it. Do not put a login in front of /api or /socket.io.
Then open https://$HOST/admin/ to sign in. Setup uses ADMIN_TOKEN from $ENV_FILE until a global admin finishes sign-in setup.

To update the dashboard later:  sudo bash $APP/tools/update.sh
EOF
