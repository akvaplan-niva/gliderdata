#!/bin/bash
echo "[$(date -Is)] Slocum log watcher (sl_936,sl_1236)"

inotifywait -m "/var/opt/sfmc-dockserver/stations/default/gliders/sl_936/logs" "/var/opt/sfmc-dockserver/stations/default/gliders/sl_1236/logs" \
  --quiet \
  --event close_write \
  --event moved_to \
  --include '\.log$' \
  --format '%w %f %e' |
while read -r dir file event; do
  echo "[$(date -Is)] Slocum RT log watcher <- $dir$file [$event]"
  if [[ "$dir" =~ /([^/]+)/(logs) ]]; then
    glider_id="${BASH_REMATCH[1]}"
    echo "$glider_id" "$dir$file"
    deno run --unstable-kv --env-file=/home/ubuntu/gliderdata/.env -EN /home/ubuntu/gliderdata/external/barentswatch/api/trackingbuoy/send_position.ts 
  fi
done
