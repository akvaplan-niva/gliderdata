#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

_has_watch_dir="${SFMC_DOCKSERVER_GLIDERS_DIR+set}"
_orig_watch_dir="${SFMC_DOCKSERVER_GLIDERS_DIR:-}"
_has_sync_locked="${SLOCUM_SYNC_LOCKED+set}"
_orig_sync_locked="${SLOCUM_SYNC_LOCKED:-}"

ENV_FILE="${SLOCUM_ENV_FILE:-/home/ubuntu/gliderdata/.env}"
if [[ -r "$ENV_FILE" ]]; then
  set -a
  # shellcheck source=/dev/null
  source "$ENV_FILE"
  set +a
fi

[[ -n "$_has_watch_dir" ]] && SFMC_DOCKSERVER_GLIDERS_DIR="$_orig_watch_dir"
[[ -n "$_has_sync_locked" ]] && SLOCUM_SYNC_LOCKED="$_orig_sync_locked"

WATCH_DIR="${SFMC_DOCKSERVER_GLIDERS_DIR:-/var/opt/sfmc-dockserver/stations/default/gliders}"
WATCH_DIR="${WATCH_DIR%/}"
SYNC_LOCKED="${SLOCUM_SYNC_LOCKED:-$SCRIPT_DIR/slocum_sync_locked.bash}"

if [[ ! -d "$WATCH_DIR" ]]; then
  echo "[$(date -Is)] ERROR: Watch directory does not exist: $WATCH_DIR" >&2
  exit 1
fi

if [[ ! -x "$SYNC_LOCKED" ]]; then
  echo "[$(date -Is)] ERROR: Locked sync runner is not executable: $SYNC_LOCKED" >&2
  exit 1
fi

FIFO_DIR="$(mktemp -d)"
FIFO="$FIFO_DIR/inotify.fifo"
mkfifo "$FIFO"
INOTIFY_PID=""

cleanup() {
  if [[ -n "$INOTIFY_PID" ]]; then
    kill "$INOTIFY_PID" 2>/dev/null || true
    wait "$INOTIFY_PID" 2>/dev/null || true
    INOTIFY_PID=""
  fi
  rm -rf -- "$FIFO_DIR"
}

trap 'cleanup; exit 0' SIGTERM SIGINT
trap 'cleanup' EXIT

echo "[$(date -Is)] Starting Slocum log watcher on $WATCH_DIR"

# Do not pass --include to inotifywait -r so newly created <glider>/logs dirs are watched dynamically.
inotifywait -m -r --quiet \
  --event create \
  --event close_write \
  --event moved_to \
  --format '%w|%f|%e' \
  "$WATCH_DIR" > "$FIFO" &
INOTIFY_PID=$!

while IFS='|' read -r dir file event; do
  # Skip directory creation notifications.
  if [[ "$event" == *ISDIR* ]]; then
    continue
  fi

  full_path="${dir}${file}"
  rel_path="${full_path#"$WATCH_DIR"/}"

  if [[ "$rel_path" =~ ^([^/]+)/logs/[^/]+\.log$ ]]; then
    glider_id="${BASH_REMATCH[1]}"
    echo "[$(date -Is)] Log event [$event] glider=$glider_id path=$full_path"
    if ! "$SYNC_LOCKED" sync --glider "$glider_id"; then
      echo "[$(date -Is)] WARN: Sync failed for glider=$glider_id (watcher continuing)" >&2
    fi
  fi
done < "$FIFO"

inotify_rc=0
wait "$INOTIFY_PID" || inotify_rc=$?
INOTIFY_PID=""
echo "[$(date -Is)] inotifywait exited with status $inotify_rc" >&2
exit "$inotify_rc"
