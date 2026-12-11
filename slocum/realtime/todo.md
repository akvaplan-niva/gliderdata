# Slocum RT pipeline

1. Deal with SFMC drop the same filename more than once?
2. Better error logging when XBA is not created?
3. Backfilling, see #1 and #2
4. Ref #2, possibly simply make list of failed XBA conversion?
5. Projects, campaigns, active periods
6. Find used .cac
7. Systemctl Use .env file not inline
8. Systemd add to git
9. Update documentation
10. rclone to cloud

```
che@:~/akvaplan-niva/rtd/_go$ go run rtd_download.go https://rtd.akvaplan.no/slocum/xba/platform/apn_936 akvaplan-open/jellysafe/2025-12-16/slocum/apn_936 --dates=2025-12-16/ --format=ndjson
2025/12/17 15:48:06 rtd_download version 1.5.3, date 2025-06-18 10:42 UTC
2025/12/17 15:48:06 rtd_download https://rtd.akvaplan.no/slocum/xba/platform/apn_936 to akvaplan-open/jellysafe/2025-12-16/slocum/apn_936
2025-12-16: hours 09-14 from API; no data for hours 00-08,15-23; saved to akvaplan-open/jellysafe/2025-12-16/slocum/apn_936/apn_936_2025-12-16.ndjson; first: 09:36:19.765Z, last: 14:18:15.225Z.
2025-12-17: no data for hours 00-23; no save needed.
```

Missing XBA:

```
root@ip-172-31-36-247:/srv/akvaplan-open/jellysafe/2025-12-16# tree slocum/apn_936/rt_dinkum_cbinary/ | grep files
0 directories, 32 files
root@ip-172-31-36-247:/srv/akvaplan-open/jellysafe/2025-12-16# tree slocum/apn_936/rt_dinkum_ascii/ | grep files
0 directories, 10 files
```

Cache (59):

```sh
ls -lt /var/opt/sfmc-dataserver/stations/default/dataFiles/cache

-rw-rw-r--+ 1 sfmcdataserver sfmcdataserver   4688 Dec 16 13:22 0836d8a6.cac
-rw-rw-r--+ 1 sfmcdataserver sfmcdataserver 121102 Dec 16 13:20 a7bf8194.cac
-rw-rw-r--+ 1 sfmcdataserver sfmcdataserver 121102 Dec 16 13:16 3a812432.cac
-rw-rw-r--+ 1 sfmcdataserver sfmcdataserver 121102 Dec 16 10:00 80be849e.cac
-rw-rw-r--+ 1 sfmcdataserver sfmcdataserver   4083 Dec 11 14:13 c3f97771.cac
-rw-rw-r--+ 1 sfmcdataserver sfmcdataserver 121102 Dec 11 14:12 83fb9294.cac
```
