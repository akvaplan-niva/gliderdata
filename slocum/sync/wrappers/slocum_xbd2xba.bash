#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $(basename -- "$0") [-c primary_cache] [-f fallback_cache] <input_xbd_or_xcd> [output_xba]
EOF
}

PRIMARY_CACHE="${SLOCUM_CAC_CACHE:-/var/opt/sfmc-dataserver/stations/default/dataFiles/cache}"
FALLBACK_CACHE="${SLOCUM_CAC_FALLBACK_CACHE:-/home/ubuntu/gliderdata/slocum/scripts/cache}"
PRIMARY_EXPLICIT=0
FALLBACK_EXPLICIT=0

while getopts ":hc:f:" opt; do
  case "$opt" in
    c)
      PRIMARY_CACHE="$OPTARG"
      PRIMARY_EXPLICIT=1
      ;;
    f)
      FALLBACK_CACHE="$OPTARG"
      FALLBACK_EXPLICIT=1
      ;;
    h)
      usage
      exit 0
      ;;
    :)
      echo "ERROR: Option -$OPTARG requires an argument" >&2
      usage
      exit 2
      ;;
    \?)
      echo "ERROR: Unknown option -$OPTARG" >&2
      usage
      exit 2
      ;;
  esac
done
shift $((OPTIND - 1))

if (( $# < 1 || $# > 2 )); then
  usage
  exit 2
fi

INPUT_FILE="$1"
OUTPUT_FILE="${2:-}"

if [[ ! -f "$INPUT_FILE" ]]; then
  echo "ERROR: Input file not found: $INPUT_FILE" >&2
  exit 1
fi

if (( PRIMARY_EXPLICIT )) && [[ ! -d "$PRIMARY_CACHE" ]]; then
  echo "ERROR: Primary cache directory not found: $PRIMARY_CACHE" >&2
  exit 1
fi

if (( FALLBACK_EXPLICIT )) && [[ ! -d "$FALLBACK_CACHE" ]]; then
  echo "ERROR: Fallback cache directory not found: $FALLBACK_CACHE" >&2
  exit 1
fi

if [[ ! -d "$PRIMARY_CACHE" && ! -d "$FALLBACK_CACHE" ]]; then
  echo "ERROR: Neither primary ($PRIMARY_CACHE) nor fallback ($FALLBACK_CACHE) cache directory exists" >&2
  exit 1
fi

COMPEXP_BIN="${SLOCUM_COMPEXP_BIN:-compexp}"
DBD2ASC_BIN="${SLOCUM_DBD2ASC_BIN:-dbd2asc}"

TMP_DIR="$(mktemp -d)"
TMP_TARGET=""
cleanup() {
  if [[ -n "$TMP_TARGET" && -e "$TMP_TARGET" ]]; then
    rm -f -- "$TMP_TARGET"
  fi
  rm -rf -- "$TMP_DIR"
}
trap cleanup EXIT

base="$(basename -- "$INPUT_FILE")"
ext="${base##*.}"
ext_lower="${ext,,}"
stem="${base%.*}"

case "$ext_lower" in
  scd|tcd|dcd|ecd)
    uncompressed_ext="${ext_lower:0:1}bd"
    dbd_input="$TMP_DIR/${stem}.${uncompressed_ext}"
    "$COMPEXP_BIN" x "$INPUT_FILE" "$dbd_input"
    ;;
  sbd|tbd|dbd|ebd)
    dbd_input="$INPUT_FILE"
    ;;
  *)
    echo "ERROR: Unsupported Slocum binary extension '.$ext' for $INPUT_FILE" >&2
    exit 1
    ;;
esac

MERGED_CACHE="$TMP_DIR/cache"
mkdir -p -- "$MERGED_CACHE"

link_cache_dir() {
  local src_dir="$1"
  [[ -d "$src_dir" ]] || return 0
  local prev_nullglob
  prev_nullglob="$(shopt -p nullglob || true)"
  shopt -s nullglob
  local cac abs_cac dest
  for cac in "$src_dir"/*.cac "$src_dir"/*.CAC; do
    [[ -e "$cac" ]] || continue
    abs_cac="$(realpath -e -- "$cac")"
    dest="$MERGED_CACHE/$(basename -- "$cac")"
    ln -sf -- "$abs_cac" "$dest" 2>/dev/null || cp -f -- "$abs_cac" "$dest"
  done
  eval "$prev_nullglob"
}

# Fallback first, primary second so primary overrides on filename collision.
link_cache_dir "$FALLBACK_CACHE"
link_cache_dir "$PRIMARY_CACHE"

TMP_OUT="$TMP_DIR/output.xba"
"$DBD2ASC_BIN" -c "$MERGED_CACHE" "$dbd_input" > "$TMP_OUT"

if [[ ! -s "$TMP_OUT" ]]; then
  echo "ERROR: dbd2asc produced empty output for $INPUT_FILE" >&2
  exit 1
fi

if [[ -n "$OUTPUT_FILE" ]]; then
  OUT_DIR="$(dirname -- "$OUTPUT_FILE")"
  mkdir -p -- "$OUT_DIR"
  TMP_TARGET="$(mktemp "$OUT_DIR/.tmp.$(basename -- "$OUTPUT_FILE").XXXXXX")"
  cat -- "$TMP_OUT" > "$TMP_TARGET"
  mv -f -- "$TMP_TARGET" "$OUTPUT_FILE"
  TMP_TARGET=""
else
  cat -- "$TMP_OUT"
fi
