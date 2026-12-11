# Slocum real-time data management

## Goals

- Near-realtime data on [RTD](https://rtd.akvaplan.no/#tag/slocum)
- Store incoming data files on local disk (isolated per project, campaign,
  glider, and data format)
- Sync local disk archive to cloud storage
- Observability: Capture and resend alarm states, and other error conditions
- Automatic dataset creation: Create/update data catalog entries
- geofence

last 3 in rtd ?

## Architecture

### SFMC

After surfacing, Slocum gliders connect to their [SFMC]() basestation over
iridium and then start to transmit real-time dinkum binary data files.

Incoming dinkum binary data files (SBD/TBD) are put in `from-glider`:

```sh
$ ls -t1 /var/opt/sfmc-dockserver/stations/default/gliders/sl_936/from-glider/ | head -n2
sl_936-2026-083-0-2.sbd
sl_936-2026-083-0-2.tbd
```

After each connnect, a new log file is created:

```sh
$ ls -t1 /var/opt/sfmc-dockserver/stations/default/gliders/sl_936/logs | head -n1
sl_936_20260327T184908_network_net_0.log
```

### Inotify watchers

Slocum events are captured by two
[inotify](https://github.com/inotify-tools/inotify-tools/wiki) filesystem
watchers.

The watchers are simple bash scripts, controlled by systemd.

The SFMC maintains operation metadata in [Postgres](./postgres.md) database.

### Install

Login with `ssh ubuntu@sfmc.akvaplan.com`.

```bash
sudo apt install inotify-tools
git clone https://github.com/akvaplan-niva/gliderdata /home/ubuntu/gliderdata
cd /home/ubuntu/gliderdata/slocum/realtime
cp /home/ubuntu/gliderdata/_env /home/ubuntu/gliderdata/.env
nano /home/ubuntu/gliderdata/.env
sudo cp /systemd/slocum_log_watcher.service /etc/systemd/system/
sudo cp /systemd/slocum_xbd_watcher.service /etc/systemd/system/
sudo setfacl -R -m u:ubuntu:rx,d:u:ubuntu:rx /var/opt/sfmc-dataserver
sudo systemctl enable slocum_log_watcher
sudo systemctl enable slocum_xbd_watcher
```

### Commands

### 

On the basestation, two systemd services detects new files, and starts a
realtime file _pipeline_.

The XBD pipeline

- unpacks the compressed binary file to a regular dinkum binary
- converts the dinkum binary into a dinkum ascii file
- sends a HTTP POST with the ascii as payload to RTD
- stores the compressed binary and the dinkum ascii in a local project folder

### Project and campaign

Project and mission metadata must be updated prior to each launch, in order to
isolate and archive data locally, and in blob storage.

Example for open access project `jellysafe` with planned launch on `2025-12-16`:

# Blob storage

Everything under /srv/akvaplan-{open|restricted}* is archived in Azure blob
storage account `gliderdata`: https://gliderdata.blob.core.windows.net
