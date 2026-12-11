# /etc/systemd/system/slocum_xbd_watcher.service
[Unit]
Description=Slocum XBD watcher
After=network.target

[Service]
User=ubuntu
EnvironmentFile=/home/ubuntu/gliderdata/.env
ExecStart=/bin/bash -c '/home/ubuntu/gliderdata/slocum/realtime/slocum_xbd_watcher.bash'

Restart=always
RestartSec=10
StandardOutput=append:/home/ubuntu/gliderdata/slocum/realtime/log/slocum_xbd_watcher.stdout
StandardError=append:/home/ubuntu/gliderdata/slocum/realtime/log/slocum_xbd_watcher.stderr

[Install]
WantedBy=multi-user.target