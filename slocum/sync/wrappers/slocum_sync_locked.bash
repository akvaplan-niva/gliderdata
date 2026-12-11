#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

# Preserve explicit caller overrides across optional .env sourcing.
_has_lock_file="${SLOCUM_LOCK_FILE+set}"
_orig_lock_file="${SLOCUM_LOCK_FILE:-}"
_has_lock_wait="${SLOCUM_LOCK_WAIT+set}"
_orig_lock_wait="${SLOCUM_LOCK_WAIT:-}"
_has_sync_cli="${SLOCUM_SYNC_CLI+set}"
_orig_sync_cli="${SLOCUM_SYNC_CLI:-}"
_has_deno_bin="${SLOCUM_DENO_BIN+set}"
_orig_deno_bin="${SLOCUM_DENO_BIN:-}"

ENV_FILE="${SLOCUM_ENV_FILE:-/home/ubuntu/gliderdata/.env}"
if [[ -r "$ENV_FILE" ]]; then
  set -a
  # shellcheck source=/dev/null
  source "$ENV_FILE"
  set +a
fi

[[ -n "$_has_lock_file" ]] && SLOCUM_LOCK_FILE="$_orig_lock_file"
[[ -n "$_has_lock_wait" ]] && SLOCUM_LOCK_WAIT="$_orig_lock_wait"
[[ -n "$_has_sync_cli" ]] && SLOCUM_SYNC_CLI="$_orig_sync_cli"
[[ -n "$_has_deno_bin" ]] && SLOCUM_DENO_BIN="$_orig_deno_bin"

LOCK_WAIT="${SLOCUM_LOCK_WAIT:-120}"
CLI_TS="${SLOCUM_SYNC_CLI:-$SCRIPT_DIR/../cli.ts}"

if [[ -n "${SLOCUM_DENO_BIN:-}" ]]; then
  DENO_BIN="$SLOCUM_DENO_BIN"
elif command -v deno >/dev/null 2>&1; then
  DENO_BIN="$(command -v deno)"
elif [[ -x "${HOME:-/home/ubuntu}/.deno/bin/deno" ]]; then
  DENO_BIN="${HOME:-/home/ubuntu}/.deno/bin/deno"
else
  DENO_BIN="/home/ubuntu/.deno/bin/deno"
fi

if [[ ! -f "$CLI_TS" ]]; then
  echo "[$(date -Is)] ERROR: Slocum sync CLI not found: $CLI_TS" >&2
  exit 1
fi

LOCK_FILE="${SLOCUM_LOCK_FILE:-/run/lock/slocum-sync.lock}"
open_lock_fd() {
  local target="$1"
  local dir
  dir="$(dirname -- "$target")"
  [[ -d "$dir" ]] || mkdir -p -- "$dir" 2>/dev/null || return 1
  { exec 9>"$target"; } 2>/dev/null || return 1
  return 0
}

if ! open_lock_fd "$LOCK_FILE"; then
  if [[ -z "${SLOCUM_LOCK_FILE:-}" ]]; then
    LOCK_FILE="/tmp/slocum-sync.lock"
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

rc=0
"$DENO_BIN" run -A "$CLI_TS" "$@" || rc=$?
exec 9>&-
exit "$rc"
