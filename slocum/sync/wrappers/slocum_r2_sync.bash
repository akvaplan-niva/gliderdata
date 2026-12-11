#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $(basename -- "$0") [--dry-run] [rclone_extra_args...]
EOF
}

_has_staging_root="${SLOCUM_STAGING_ROOT+set}"
_orig_staging_root="${SLOCUM_STAGING_ROOT:-}"
_has_r2_remote="${SLOCUM_R2_REMOTE+set}"
_orig_r2_remote="${SLOCUM_R2_REMOTE:-}"
_has_r2_mode="${SLOCUM_R2_MODE+set}"
_orig_r2_mode="${SLOCUM_R2_MODE:-}"
_has_lock_file="${SLOCUM_R2_LOCK_FILE+set}"
_orig_lock_file="${SLOCUM_R2_LOCK_FILE:-}"
_has_lock_wait="${SLOCUM_R2_LOCK_WAIT+set}"
_orig_lock_wait="${SLOCUM_R2_LOCK_WAIT:-}"
_has_rclone_bin="${SLOCUM_RCLONE_BIN+set}"
_orig_rclone_bin="${SLOCUM_RCLONE_BIN:-}"

ENV_FILE="${SLOCUM_ENV_FILE:-/home/ubuntu/gliderdata/.env}"
if [[ -r "$ENV_FILE" ]]; then
  set -a
  # shellcheck source=/dev/null
  source "$ENV_FILE"
  set +a
fi

[[ -n "$_has_staging_root" ]] && SLOCUM_STAGING_ROOT="$_orig_staging_root"
[[ -n "$_has_r2_remote" ]] && SLOCUM_R2_REMOTE="$_orig_r2_remote"
[[ -n "$_has_r2_mode" ]] && SLOCUM_R2_MODE="$_orig_r2_mode"
[[ -n "$_has_lock_file" ]] && SLOCUM_R2_LOCK_FILE="$_orig_lock_file"
[[ -n "$_has_lock_wait" ]] && SLOCUM_R2_LOCK_WAIT="$_orig_lock_wait"
[[ -n "$_has_rclone_bin" ]] && SLOCUM_RCLONE_BIN="$_orig_rclone_bin"

DRY_RUN=0
EXTRA_ARGS=()
while (( $# > 0 )); do
  case "$1" in
    --dry-run|-n)
      DRY_RUN=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    --)
      shift
      EXTRA_ARGS+=("$@")
      break
      ;;
    *)
      EXTRA_ARGS+=("$1")
      shift
      ;;
  esac
done

STAGING_ROOT="${SLOCUM_STAGING_ROOT:-/srv/r2/realtime/slocum}"
R2_REMOTE="${SLOCUM_R2_REMOTE:?SLOCUM_R2_REMOTE must be set}"
R2_MODE="${SLOCUM_R2_MODE:-copy}"
RCLONE_BIN="${SLOCUM_RCLONE_BIN:-rclone}"
LOCK_WAIT="${SLOCUM_R2_LOCK_WAIT:-120}"

case "$R2_MODE" in
  copy|sync) ;;
  *)
    echo "[$(date -Is)] ERROR: Unsupported SLOCUM_R2_MODE '$R2_MODE' (expected 'copy' or 'sync')" >&2
    exit 2
    ;;
esac

if [[ ! -d "$STAGING_ROOT" ]]; then
  echo "[$(date -Is)] ERROR: Staging root does not exist: $STAGING_ROOT" >&2
  exit 1
fi

LOCK_FILE="${SLOCUM_R2_LOCK_FILE:-/run/lock/slocum-r2-sync.lock}"
open_lock_fd() {
  local target="$1"
  local dir
  dir="$(dirname -- "$target")"
  [[ -d "$dir" ]] || mkdir -p -- "$dir" 2>/dev/null || return 1
  { exec 9>"$target"; } 2>/dev/null || return 1
  return 0
}

if ! open_lock_fd "$LOCK_FILE"; then
  if [[ -z "${SLOCUM_R2_LOCK_FILE:-}" ]]; then
    LOCK_FILE="/tmp/slocum-r2-sync.lock"
    if ! open_lock_fd "$LOCK_FILE"; then
      echo "[$(date -Is)] ERROR: Unable to open fallback lock file $LOCK_FILE" >&2
      exit 1
    fi
  else
    echo "[$(date -Is)] ERROR: Unable to open lock file $LOCK_FILE" >&2
    exit 1
  fi
fi

if ! flock -w "$LOCK_WAIT" -x 9; then
  echo "[$(date -Is)] WARN: Timed out waiting ${LOCK_WAIT}s for lock $LOCK_FILE; exiting cleanly" >&2
  exec 9>&-
  exit 0
fi

cmd=("$RCLONE_BIN" "$R2_MODE" "$STAGING_ROOT" "$R2_REMOTE")
if (( DRY_RUN )); then
  cmd+=(--dry-run)
fi
if (( ${#EXTRA_ARGS[@]} > 0 )); then
  cmd+=("${EXTRA_ARGS[@]}")
fi

rc=0
"${cmd[@]}" || rc=$?
exec 9>&-
exit "$rc"
