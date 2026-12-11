#!/bin/bash
# Slocum realtime pipeline for a single from-glider dinkum binary (xbd)

# set -euo pipefail
glider_id=$1
xbd=$2 # full path of xbd
xbdbase="$( basename $xbd)"
xba="${xbdbase%cd}ba"
tmp_dir=$(mktemp -d)
tmp_xba_file="$tmp_dir/$xba"

# Convert dinkum binary to ascii
echo "[$(date -Is)] Slocum RT file pipeline: $glider_id $xbdbase"

cache="${cache:-${SLOCUM_CAC_CACHE:-}}"
[ ! -d "$cache" ] && { echo "Slocum .cac cache dir ($cache) missing or empty"; exit 1; }
echo "dbd2asc -c $cache $xbd > $tmp_xba_file"
dbd2asc -c "$cache" "$xbd" > "$tmp_xba_file"

#[[ ! -x "$xbd2xba" ]] && { echo "ERROR missing: $xbd2xba"; exit 1; }

# Send dinkum ascii to RTD and blob storage
if [ -s "$rt_xba_dir/$xba" ]; then
  # -> RTD
  url="https://rtd.akvaplan.no/slocum/xba"
  echo "[$(date -Is)] POST $url <- $xba"
  curl -s -u "$RTD_API_USER:$RTD_API_KEY_CREATE" \
    --data-binary @"$rt_xba_dir/$xba" \
    -H "content-type: text/plain" \
    "$url"
  # -> Blob
fi

# 4. Send dinkum binary to cloud blob
# FIXME
# echo $mission_blob