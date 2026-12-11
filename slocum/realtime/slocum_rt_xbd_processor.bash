#!/bin/bash
# Slocum RT file pipeline for a single dinkum binary (XBD)
# The pipeline simply copies incoming files into a pre-defined
# directory structure suitable for blob storage:
# $root/slocum/$vehicle/rt_dinkum_binary/$yyyy/$mm/$dd

set -euo pipefail

ensure_dir() {
  local dir=$1
  # local shasumfile=shasum.txt
  # local present=`pwd`
  # cd $dir
  # find . -type f ! -iname $shasumfile -print0 | xargs -0 sha256sum > $shasumfile
  # cat $shasumfile | grep -v $shasumfile
  # cd $present > /dev/null
}


glider_id=$1
xcd=$2 # full path of xcd
mission_dir="${3:-${RTD_MISSION_DIR:-}}"
mission_blob="${4:-${RTD_MISSION_BLOB:-}}"

xcdbase="$( basename $xcd)"
xba="${xcdbase%cd}ba"

rt_xcd_dir="$mission_dir/slocum/$glider_id/rt_dinkum_cbinary"
rt_xba_dir="$mission_dir/slocum/$glider_id/rt_dinkum_ascii"

echo "[$(date -Is)] Slocum RT file pipeline: $glider_id $xcdbase"
echo "[$(date -Is)] Slocum RT cbinary: $rt_xcd_dir"
echo "[$(date -Is)] Slocum RT ascii: $rt_xba_dir"

# 0. Create/ensure local mission archive dir
mkdir -p $rt_xcd_dir
mkdir -p $rt_xba_dir

# 1. Copy incoming file to local archive
cp -f "$xcd" "$rt_xcd_dir"

# 2. Convert to dinkum ascii using slocum_xcd2xba.bash
here="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
xcd2xba="$here/slocum_xcd2xba.bash"
[[ ! -x "$xcd2xba" ]] && { echo "ERROR missing: $xcd2xba"; exit 1; }

$xcd2xba "$xcd" "$rt_xba_dir/$xba"

# 3. Send dinkum ascii (XBA) to RTD and blob storage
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