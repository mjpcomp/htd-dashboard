#!/usr/bin/env bash
# Update the dashboard on a Linux server that runs it from a git checkout under systemd
# (the layout in INSTALL.md). Run it as root:
#
#   sudo bash tools/update.sh --check      report only (exit code 10 when an update is available)
#   sudo bash tools/update.sh              show what changed, ask, back up, update, restart, check health
#   sudo bash tools/update.sh --yes        the same without the question
#   sudo bash tools/update.sh --rollback   go back to the version before the last update
#
# Optional settings, as environment variables:
#   APP_DIR=/opt/dashboard  SERVICE=dashboard  ENV_FILE=/etc/dashboard.env  BRANCH=main
#   BACKUP_DIR=/var/backups/dashboard  KEEP=10  LOG=/var/log/dashboard-update.log
set -Eeuo pipefail

APP_DIR="${APP_DIR:-/opt/dashboard}"
SERVICE="${SERVICE:-dashboard}"
ENV_FILE="${ENV_FILE:-/etc/dashboard.env}"
BRANCH="${BRANCH:-main}"
BACKUP_DIR="${BACKUP_DIR:-/var/backups/dashboard}"
KEEP="${KEEP:-10}"
LOG="${LOG:-/var/log/dashboard-update.log}"

MODE=update
YES=0
for a in "$@"; do
  case "$a" in
    --check) MODE=check ;;
    --rollback) MODE=rollback ;;
    --yes|-y) YES=1 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Unknown option: $a" >&2; exit 2 ;;
  esac
done

say() { printf '%s\n' "$*"; printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG" 2>/dev/null || true; }
die() { say "ERROR: $*"; exit 1; }
trap 'say "Stopped by an unexpected error at line $LINENO."' ERR

[ "$(id -u)" -eq 0 ] || die "run this with sudo"
for c in git node npm systemctl sudo flock; do command -v "$c" >/dev/null 2>&1 || die "$c is not installed"; done
[ -d "$APP_DIR/.git" ] || die "$APP_DIR is not a git checkout"

exec 9>/var/lock/dashboard-update.lock
flock -n 9 || die "another update is already running"

envval() { { [ -r "$ENV_FILE" ] && grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//'; } || true; }
DB_PATH="$(envval DB_PATH)"
DB_PATH="${DB_PATH:-dashboard.db}"
case "$DB_PATH" in /*) ;; *) DB_PATH="$APP_DIR/$DB_PATH" ;; esac
PORT="$(envval PORT)"
PORT="${PORT:-3000}"
SEC_FILE="$(envval SECURITY_CONFIG)"
SEC_FILE="${SEC_FILE:-$APP_DIR/security.json}"

OWNER="$(stat -c %U "$APP_DIR/.git")"
as_owner() { sudo -H -u "$OWNER" "$@"; }
git_o() { as_owner git -C "$APP_DIR" "$@"; }
short() { git_o rev-parse --short "$1"; }
ver() { git_o show "$1:version.json" 2>/dev/null | grep -o '[0-9]\{10\}' | head -n1 || true; }

confirm() {
  [ "$YES" = 1 ] && return 0
  [ -t 0 ] || die "there is no terminal for the question. Use --yes"
  read -r -p "Continue? [y/N] " ans
  [[ "$ans" =~ ^[Yy]$ ]] || die "Cancelled. Nothing was changed."
}

install_deps() { (cd "$APP_DIR" && npm install --omit=dev --no-audit --no-fund >/dev/null); }

check_syntax() {
  local f bad=0
  for f in "$APP_DIR"/*.js; do
    node --check "$f" 2>/dev/null || { say "Syntax error in $f"; bad=1; }
  done
  [ "$bad" = 0 ]
}

restart_and_wait() {
  local i
  systemctl restart "$SERVICE"
  for i in $(seq 1 30); do
    sleep 1
    if systemctl is-active --quiet "$SERVICE" && node -e "fetch('http://127.0.0.1:$PORT/healthz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"; then
      sleep 3
      systemctl is-active --quiet "$SERVICE" && return 0
      return 1
    fi
  done
  return 1
}

revert() {
  say "Going back to $(short "$1")"
  git_o reset --hard --quiet "$1"
  install_deps || true
  systemctl restart "$SERVICE" || true
}

show_log() { journalctl -u "$SERVICE" --since "3 minutes ago" --no-pager 2>/dev/null | grep -E 'dashboard version|local sign-in|\[update\]|rror' | tail -n 8 || true; }

if [ "$MODE" = rollback ]; then
  [ -r "$BACKUP_DIR/last-update" ] || die "no earlier version is recorded in $BACKUP_DIR/last-update"
  PREV="$(cat "$BACKUP_DIR/last-update")"
  git_o cat-file -e "$PREV^{commit}" 2>/dev/null || die "the recorded commit $PREV is not in this checkout"
  say "This puts the code back to commit $(short "$PREV") (version $(ver "$PREV")). The database is not changed."
  say "If the update changed the database, restore the backup from $BACKUP_DIR as well."
  confirm
  git_o reset --hard --quiet "$PREV"
  install_deps
  if restart_and_wait; then say "Rolled back. The service is running again."; show_log; else die "the service did not come back. Check: journalctl -u $SERVICE -n 50"; fi
  exit 0
fi

CUR="$(git_o symbolic-ref --short -q HEAD || true)"
[ "$CUR" = "$BRANCH" ] || die "the checkout is on '${CUR:-a detached commit}', not '$BRANCH'. Run: sudo -H -u $OWNER git -C $APP_DIR checkout $BRANCH"
[ -z "$(git_o status --porcelain --untracked-files=no)" ] || die "tracked files in $APP_DIR have local changes. Put them aside first (git stash) so the update does not overwrite them"

say "Checking GitHub for $BRANCH ..."
git_o fetch --quiet origin "$BRANCH"
OLD="$(git_o rev-parse HEAD)"
NEW="$(git_o rev-parse "origin/$BRANCH")"

if [ "$OLD" = "$NEW" ]; then
  say "Already up to date: version $(ver HEAD), commit $(short HEAD)."
  exit 0
fi
git_o merge-base --is-ancestor "$OLD" "$NEW" || die "this checkout has commits that are not on origin/$BRANCH, so it cannot be fast-forwarded"

say "Running:   version $(ver "$OLD"), commit $(short "$OLD")"
say "Available: version $(ver "$NEW"), commit $(short "$NEW")"
say ""
say "What is new:"
git_o log --oneline --no-decorate "$OLD..$NEW" | head -n 30
git_o diff --stat --no-color "$OLD" "$NEW" | tail -n 1
say ""

if [ "$MODE" = check ]; then
  say "An update is available. Run: sudo bash $0"
  exit 10
fi

confirm

TS="$(date +%Y%m%d-%H%M%S)"
OUT="$BACKUP_DIR/$TS"
umask 077
mkdir -p "$OUT"
chmod 700 "$BACKUP_DIR" "$OUT"
if [ -f "$DB_PATH" ]; then
  DB_PATH="$DB_PATH" OUT_FILE="$OUT/dashboard.db" node --no-warnings - <<'JS' || die "the database backup failed, so nothing was changed"
const { DatabaseSync } = require('node:sqlite');
const db = new DatabaseSync(process.env.DB_PATH, { readOnly: true });
db.exec('PRAGMA busy_timeout = 5000');
db.exec("VACUUM INTO '" + process.env.OUT_FILE.replace(/'/g, "''") + "'");
db.close();
JS
else
  say "Note: no database file at $DB_PATH, so no database backup was made."
fi
[ -r "$ENV_FILE" ] && cp -p "$ENV_FILE" "$OUT/"
[ -r "$SEC_FILE" ] && cp -p "$SEC_FILE" "$OUT/"
say "Backup saved in $OUT (database and settings, including SECRET_KEY: root only)."
printf '%s\n' "$OLD" > "$BACKUP_DIR/last-update"
ls -1d "$BACKUP_DIR"/2* 2>/dev/null | sort -r | tail -n +$((KEEP + 1)) | xargs -r rm -rf

say "Updating the code ..."
git_o merge --ff-only --quiet "origin/$BRANCH"
if ! install_deps || ! check_syntax; then
  say "The new code did not install cleanly."
  revert "$OLD"
  die "rolled back to commit $(short "$OLD"). The service is on the old code."
fi

say "Restarting $SERVICE ..."
if ! restart_and_wait; then
  say "The service did not become healthy. Last log lines:"
  journalctl -u "$SERVICE" -n 15 --no-pager 2>/dev/null || true
  revert "$OLD"
  if restart_and_wait; then
    die "rolled back to commit $(short "$OLD"); the old version is running again. Send the log lines above to whoever maintains the dashboard."
  fi
  die "the service is still not healthy after the rollback. Restore the backup in $OUT and check: journalctl -u $SERVICE -n 50"
fi

say ""
say "Updated to version $(ver HEAD), commit $(short HEAD). The service is healthy."
show_log
say ""
say "Reload the admin pages with Ctrl+F5. To undo this update: sudo bash $0 --rollback"
