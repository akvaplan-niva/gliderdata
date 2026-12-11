import assert from "node:assert/strict";
import { resolve } from "node:path";
import {
  nmeaToDecimal,
  parseNmeaCoords,
  parseNmeaLat,
  parseNmeaLon,
} from "../nmea.ts";
import {
  formatFromFilename,
  resolveGliderName,
  transformFilesystemFileEvent,
  transformGliderMissedConnectionAlert,
  transformLogAppendFileEvent,
  transformMissionExecutionAbortAlert,
  transformOutOfBandAbortAlert,
  transformSurfaceEvent,
  transformSurfaceMovementToGpsEvent,
  transformZmodemTransferToFileEvent,
  uncompressedFilenameForCompressed,
  utcIso,
  xbaFilenameForBinary,
} from "../transforms.ts";
import type {
  ConnectionRow,
  DeploymentRow,
  GliderRow,
  SurfaceEventRow,
  SurfaceMovementRow,
  ZmodemTransferRow,
} from "../types.ts";

const TSV_DIR = resolve(
  Deno.cwd(),
  "slocum/realtime/database/sl_936_2026-07_v2",
);

function parseTsv(path: string): Record<string, string>[] {
  const raw = Deno.readTextFileSync(path).replace(/\r\n/g, "\n").trimEnd();
  const lines = raw.split("\n");
  if (lines.length === 0) return [];
  const headers = lines[0].split("\t");
  const rows: Record<string, string>[] = [];
  for (let i = 1; i < lines.length; i++) {
    const cols = lines[i].split("\t");
    const rec: Record<string, string> = {};
    for (let j = 0; j < headers.length; j++) {
      rec[headers[j]] = cols[j] ?? "";
    }
    rows.push(rec);
  }
  return rows;
}

Deno.test("nmeaToDecimal converts Slocum DDMM.MMMM and rejects sentinels/out-of-bounds", () => {
  // Known sl_936 coordinates
  assert.equal(nmeaToDecimal(6938.581), 69.643017);
  assert.equal(nmeaToDecimal(1856.816), 18.946933);
  assert.equal(nmeaToDecimal("6922.18"), 69.369667);
  assert.equal(nmeaToDecimal("1551.513"), 15.85855);

  // Negative hemispheres & boundaries
  assert.equal(nmeaToDecimal(-3415.3), -34.255);
  assert.equal(nmeaToDecimal(-12030.0), -120.5);
  assert.equal(nmeaToDecimal(0), 0);
  assert.equal(parseNmeaLat(9000.0), 90);
  assert.equal(parseNmeaLat(-9000.0), -90);
  assert.equal(parseNmeaLon(18000.0), 180);
  assert.equal(parseNmeaLon(-18000.0), -180);

  // Sentinel & invalid minute values
  assert.equal(nmeaToDecimal(69696969), null);
  assert.equal(nmeaToDecimal(-69696969), null);
  assert.equal(nmeaToDecimal(690000), null);
  assert.equal(nmeaToDecimal(6960.0), null);
  assert.equal(nmeaToDecimal(1899.5), null);
  assert.equal(nmeaToDecimal(Number.NaN), null);
  assert.equal(nmeaToDecimal(Number.POSITIVE_INFINITY), null);
  assert.equal(nmeaToDecimal(""), null);
  assert.equal(nmeaToDecimal(null), null);
  assert.equal(nmeaToDecimal(undefined), null);
  assert.equal(nmeaToDecimal(true), null);

  // Latitude / longitude bounds
  assert.equal(parseNmeaLat(9000.01), null);
  assert.equal(parseNmeaLat(-9100.0), null);
  assert.equal(parseNmeaLon(18000.01), null);
  assert.equal(parseNmeaLon(-18100.0), null);

  assert.deepEqual(parseNmeaCoords(6938.581, 1856.816), {
    lat: 69.643017,
    lon: 18.946933,
  });
  assert.equal(parseNmeaCoords(69696969, 1856.816), null);
  assert.equal(parseNmeaCoords(6938.581, 18100.0), null);
});

Deno.test("helper transforms normalize UTC timestamps, filenames, and fallback gliders", () => {
  assert.equal(utcIso("2026-07-03 10:54:44.266"), "2026-07-03T10:54:44.266Z");
  assert.equal(utcIso("2026-07-08 13:27:37"), "2026-07-08T13:27:37.000Z");
  assert.equal(utcIso(""), null);
  assert.equal(utcIso(null), null);

  assert.equal(
    resolveGliderName(null, "sl_936_20260705T105821_network_net_0.log"),
    "sl_936",
  );
  assert.equal(resolveGliderName("sl_936", null), "sl_936");
  assert.equal(resolveGliderName(null, null), "unknown");

  assert.equal(xbaFilenameForBinary("08000000.scd"), "08000000.sba");
  assert.equal(xbaFilenameForBinary("08000000.tcd"), "08000000.tba");
  assert.equal(xbaFilenameForBinary("08000000.sbd"), "08000000.sba");
  assert.equal(xbaFilenameForBinary("goto_l69.ma"), null);

  assert.equal(uncompressedFilenameForCompressed("08000000.scd"), "08000000.sbd");
  assert.equal(uncompressedFilenameForCompressed("08000000.tcd"), "08000000.tbd");
  assert.equal(uncompressedFilenameForCompressed("08000000.sbd"), null);

  assert.equal(formatFromFilename("08000000.scd"), "dinkum_cbinary");
  assert.equal(formatFromFilename("08000000.sbd"), "dinkum_binary");
  assert.equal(formatFromFilename("08000000.sba"), "dinkum_ascii");
  assert.equal(formatFromFilename("sl_936.log"), "logs");
  assert.equal(formatFromFilename("6900778d.cac"), "cache");
});

Deno.test("July 2026 TSV fixture transformation: surface_movements, surface_events, zmodem_transfers", () => {
  const gliders = new Map<number, GliderRow>();
  for (const r of parseTsv(resolve(TSV_DIR, "glider.tsv"))) {
    gliders.set(Number(r.id), {
      id: Number(r.id),
      name: r.name,
      group_id: Number(r.group_id),
    });
  }

  const deployments = new Map<number, DeploymentRow>();
  for (const r of parseTsv(resolve(TSV_DIR, "deployment.tsv"))) {
    deployments.set(Number(r.id), {
      id: Number(r.id),
      name: r.name,
      glider_id: r.glider_id ? Number(r.glider_id) : null,
      state: r.state,
      start_date_time: r.start_date_time,
      end_date_time: r.end_date_time || null,
    });
  }

  const connections = new Map<number, ConnectionRow>();
  for (const r of parseTsv(resolve(TSV_DIR, "connections.tsv"))) {
    connections.set(Number(r.id), {
      id: Number(r.id),
      active: r.active === "t",
      start_date_time: r.start_date_time,
      end_date_time: r.end_date_time || null,
      log_file_path: r.log_file_path,
      type: r.type,
      dock_server_port_id: r.dock_server_port_id
        ? Number(r.dock_server_port_id)
        : null,
      deployment_id: r.deployment_id ? Number(r.deployment_id) : null,
    });
  }

  const enrichConnection = (connId: number) => {
    const conn = connections.get(connId);
    const dep = conn?.deployment_id ? deployments.get(conn.deployment_id) : undefined;
    const glider = dep?.glider_id ? gliders.get(dep.glider_id) : undefined;
    return {
      glider_name: glider?.name ?? null,
      deployment_name: dep?.name ?? null,
      log_file_path: conn?.log_file_path ?? null,
    };
  };

  // 1. surface_movements.tsv (290 rows)
  const smRaw = parseTsv(resolve(TSV_DIR, "surface_movements.tsv"));
  assert.equal(smRaw.length, 290);

  const gpsEvents = [];
  for (const r of smRaw) {
    const connInfo = enrichConnection(Number(r.dock_server_connection_id));
    const row: SurfaceMovementRow = {
      id: Number(r.id),
      gps_date_time: r.gps_date_time,
      gps_invalid_reason: r.gps_invalid_reason || null,
      gps_lat: r.gps_lat,
      gps_lon: r.gps_lon,
      gps_valid: r.gps_valid,
      creation_date_time: r.creation_date_time,
      dock_server_connection_id: Number(r.dock_server_connection_id),
      ...connInfo,
    };
    const ev = transformSurfaceMovementToGpsEvent(row);
    if (ev) gpsEvents.push(ev);
  }

  assert.equal(gpsEvents.length, 287);
  const ev2700 = gpsEvents.find((e) => e.payload.source_id === 2700);
  assert.ok(ev2700, "Row 2700 should produce a GPS event");
  assert.equal("id" in ev2700, false);
  assert.equal(ev2700.time, "2026-07-03T10:54:44.266Z");
  assert.equal(ev2700.platform, "sl_936");
  assert.equal(ev2700.substream, "gps");
  assert.equal(ev2700.source, "sl_936_20260705T105821_network_net_0.log");
  assert.equal(ev2700.lon, 18.946933);
  assert.equal(ev2700.lat, 69.643017);
  assert.equal(ev2700.payload.deployment, "sl_936-2026-07-03T10:59");
  assert.equal(ev2700.payload.gps_valid, true);
  assert.equal(ev2700.payload.gps_lat_nmea, 6938.581);
  assert.equal(ev2700.payload.gps_lon_nmea, 1856.816);

  // Dead-reckoning / invalid rows excluded
  assert.equal(
    gpsEvents.find((e) => e.payload.source_id === 2703),
    undefined,
  );
  assert.equal(
    gpsEvents.find((e) => e.payload.source_id === 2704),
    undefined,
  );
  assert.equal(
    gpsEvents.find((e) => e.payload.source_id === 2705),
    undefined,
  );

  // 2. surface_events.tsv (144 rows)
  const seRaw = parseTsv(resolve(TSV_DIR, "surface_events.tsv"));
  assert.equal(seRaw.length, 144);

  const surfaceEvents = [];
  const surfaceAbortAlerts = [];
  for (const r of seRaw) {
    const connInfo = enrichConnection(Number(r.dock_server_connection_id));
    const row: SurfaceEventRow = {
      id: Number(r.id),
      abort: r.abort,
      abort_date_time: r.abort_date_time || null,
      gps_date_time: r.gps_date_time,
      gps_invalid_reason: r.gps_invalid_reason || null,
      gps_lat: r.gps_lat,
      gps_lon: r.gps_lon,
      gps_valid: r.gps_valid,
      mission_errors: r.mission_errors || null,
      mission_oddities: r.mission_oddities || null,
      mission_warnings: r.mission_warnings || null,
      next_waypoint_bearing_in_deg: r.next_waypoint_bearing_in_deg || null,
      next_waypoint_lat: r.next_waypoint_lat || null,
      next_waypoint_lon: r.next_waypoint_lon || null,
      next_waypoint_range_inm: r.next_waypoint_range_inm || null,
      reason: r.reason,
      segment_errors: r.segment_errors || null,
      segment_oddities: r.segment_oddities || null,
      segment_warnings: r.segment_warnings || null,
      more_details: r.more_details || null,
      surface_date_time: r.surface_date_time,
      time_of_last_update: r.time_of_last_update,
      total_errors: r.total_errors || null,
      total_oddities: r.total_oddities || null,
      total_warnings: r.total_warnings || null,
      dock_server_connection_id: Number(r.dock_server_connection_id),
      mission_execution_segment_id: r.mission_execution_segment_id
        ? Number(r.mission_execution_segment_id)
        : null,
      ...connInfo,
    };
    const { surface, alert } = transformSurfaceEvent(row);
    surfaceEvents.push(surface);
    if (alert) surfaceAbortAlerts.push(alert);
  }

  assert.equal(surfaceEvents.length, 144);
  const se1247 = surfaceEvents.find((e) => e.payload.source_id === 1247);
  assert.ok(se1247);
  assert.equal("id" in se1247, false);
  assert.equal(se1247.time, "2026-07-06T18:27:03.611175Z");
  assert.equal(se1247.lon, 15.85855);
  assert.equal(se1247.lat, 69.369667);
  assert.deepEqual(se1247.payload.next_waypoint, {
    lat: 69.345333,
    lon: 15.790667,
    bearing_deg: 218,
    range_m: 3807,
  });
  assert.equal(se1247.payload.counts.mission_oddities, 1);
  assert.equal(se1247.payload.counts.total_warnings, 2);

  // Nullable waypoint & counts on row 1388
  const se1388 = surfaceEvents.find((e) => e.payload.source_id === 1388);
  assert.ok(se1388);
  assert.equal(se1388.payload.abort, true);
  assert.equal(se1388.payload.next_waypoint, null);
  assert.deepEqual(se1388.payload.counts, {
    mission_errors: null,
    mission_oddities: null,
    mission_warnings: null,
    segment_errors: null,
    segment_oddities: null,
    segment_warnings: null,
    total_errors: null,
    total_oddities: null,
    total_warnings: null,
  });

  // Abort rows 1270, 1316, 1388
  assert.deepEqual(
    surfaceAbortAlerts.map((a) => [a.payload.source_id, a.payload.alert_type]),
    [
      [1270, "MS_ABORT_USER_INTERRUPT"],
      [1316, "MS_ABORT_SAMEDEPTH_FOR"],
      [1388, "MS_ABORT_LOW_REL_CHARGE"],
    ],
  );
  for (const alert of surfaceAbortAlerts) {
    assert.equal(alert.substream, "alert");
    assert.equal(alert.payload.alert_source, "surface_events");
    assert.equal(alert.payload.severity, "error");
    assert.equal(alert.payload.acknowledged, false);
  }

  // 3. zmodem_transfers.tsv (371 rows -> 287 DOWNLOAD+COMPLETED)
  const ztRaw = parseTsv(resolve(TSV_DIR, "zmodem_transfers.tsv"));
  assert.equal(ztRaw.length, 371);

  const completedDownloads = ztRaw.filter(
    (r) => r.transfer_type === "DOWNLOAD" && r.transfer_status === "COMPLETED",
  );
  assert.equal(completedDownloads.length, 287);

  const fileEvents = completedDownloads.map((r) => {
    const connInfo = enrichConnection(Number(r.dock_server_connection_id));
    const row: ZmodemTransferRow = {
      id: Number(r.id),
      transfer_type: r.transfer_type,
      transfer_status: r.transfer_status,
      dock_server_connection_id: Number(r.dock_server_connection_id),
      start_date_time: r.start_date_time,
      last_status_update_date_time: r.last_status_update_date_time,
      file_name: r.file_name,
      num_bytes_transferred: r.num_bytes_transferred,
      ...connInfo,
    };
    return transformZmodemTransferToFileEvent(row);
  });

  assert.equal(fileEvents.length, 287);
  const uniqueNames = new Set(fileEvents.map((e) => e.payload.filename));
  assert.equal(uniqueNames.size, 286);
  const dup0032 = fileEvents.filter((e) => e.payload.filename === "00320000.scd");
  assert.equal(dup0032.length, 2);

  const ev4746 = fileEvents.find((e) => e.payload.transfer_id === 4746);
  assert.ok(ev4746);
  assert.equal("id" in ev4746, false);
  assert.equal(ev4746.substream, "file");
  assert.equal(ev4746.source, "zmodem_transfers");
  assert.equal(ev4746.payload.filename, "00230002.scd");
  assert.equal(ev4746.payload.format, "dinkum_cbinary");
  assert.equal(ev4746.payload.num_bytes_transferred, 3639);
  assert.equal(ev4746.time, "2026-07-06T20:10:44.209879Z");
});

Deno.test("Alert & filesystem/log file transformers emit conforming NDJSON shapes", () => {
  const meaa = transformMissionExecutionAbortAlert({
    id: 42,
    acknowledged: "f",
    acknowledgement_date_time: null,
    creation_date_time: "2026-07-14 14:11:00",
    type: "MISSION_ABORT",
    acknowledged_by_username: null,
    mission_execution_segment_id: 1950,
    abort_cause: "MS_ABORT_SAMEDEPTH_FOR",
    abort_details: "depth stuck for 600s",
    abort_date_time: "2026-07-14 14:10:47",
    segment: "sl_936-2026-195-0-0",
    mission_name: "arctic26.mi",
    deployment_name: "sl_936-2026-07-03T10:59",
    glider_name: "sl_936",
  });
  assert.equal("id" in meaa, false);
  assert.equal(meaa.substream, "alert");
  assert.equal(meaa.source, "mission_execution_abort_alerts");
  assert.equal(meaa.payload.alert_source, "mission_execution_abort_alerts");
  assert.equal(meaa.payload.severity, "error");
  assert.equal(meaa.payload.acknowledged, false);
  assert.equal(meaa.time, "2026-07-14T14:10:47.000Z");
  assert.equal(meaa.payload.mission_name, "arctic26.mi");

  const oob = transformOutOfBandAbortAlert({
    id: 7,
    acknowledged: "t",
    acknowledgement_date_time: "2026-07-15 08:00:00",
    creation_date_time: "2026-07-15 07:55:00",
    type: "DEVICE_ABORT",
    acknowledged_by_username: "operator",
    glider_deployment_id: 13,
    abort_date_time: "2026-07-15 07:54:59.500",
    deployment_name: "sl_936-2026-07-03T10:59",
    glider_name: "sl_936",
  });
  assert.equal("id" in oob, false);
  assert.equal(oob.payload.alert_source, "out_of_band_abort_alerts");
  assert.equal(oob.payload.acknowledged, true);
  assert.equal(oob.time, "2026-07-15T07:54:59.500Z");

  const gmca = transformGliderMissedConnectionAlert({
    id: 99,
    acknowledged: false,
    acknowledgement_date_time: null,
    creation_date_time: "2026-07-20 12:00:00",
    type: "MISSED_CONNECTION",
    acknowledged_by_username: null,
    prior_dock_server_connection_id: 2200,
    prior_connection_end: "2026-07-20 08:00:00",
    deployment_name: null,
    glider_name: null,
    log_file_path: "sl_936_20260720T080000_network_net_0.log",
  });
  assert.equal("id" in gmca, false);
  assert.equal(gmca.platform, "sl_936");
  assert.equal(gmca.payload.alert_source, "glider_missed_connection_alerts");
  assert.equal(gmca.payload.severity, "warning");
  assert.equal(gmca.payload.prior_connection_id, 2200);
  assert.equal(gmca.payload.prior_connection_end, "2026-07-20T08:00:00.000Z");

  const fsEv = transformFilesystemFileEvent({
    platform: "sl_936",
    time: "2026-07-06 20:10:44",
    filename: "08000000.scd",
    format: "dinkum_cbinary",
    sha256: "abc123",
    byteSize: 703,
    stagedPath: "sl_936/dinkum_cbinary/2026/07/06/08000000.scd",
    xbaFilename: "08000000.sba",
    xbaStagedPath: "sl_936/dinkum_ascii/2026/07/06/08000000.sba",
  });
  assert.equal(fsEv.source, "from-glider");
  assert.equal(fsEv.time, "2026-07-06T20:10:44.000Z");

  const logEv = transformLogAppendFileEvent({
    platform: "sl_936",
    time: "2026-07-06T20:15:00.000Z",
    filename: "sl_936_20260706T200000_network_net_0.log",
    sha256: "def456",
    byteSize: 1024,
    stagedPath: "sl_936/logs/2026/07/06/sl_936_20260706T200000_network_net_0.log",
    byteOffsetStart: 0,
    byteOffsetEnd: 1024,
    lineCount: 25,
  });
  assert.equal(logEv.source, "logs");
  assert.equal(logEv.payload.format, "logs");
  assert.equal(logEv.payload.byte_offset_end, 1024);
});
