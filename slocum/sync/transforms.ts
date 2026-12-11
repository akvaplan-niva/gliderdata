import { parseNmeaCoords, toFiniteNumber } from "./nmea.ts";
import type {
  AlertRtdEvent,
  DbValue,
  FileEventSource,
  FileRtdEvent,
  GliderMissedConnectionAlertRow,
  GpsRtdEvent,
  MissionExecutionAbortAlertRow,
  OutOfBandAbortAlertRow,
  SurfaceEventRow,
  SurfaceMovementRow,
  SurfaceNextWaypoint,
  SurfaceRtdEvent,
  ZmodemTransferRow,
} from "./types.ts";

const BINARY_UNCOMPRESSED_EXTS = new Set([".sbd", ".tbd", ".dbd", ".ebd"]);
const BINARY_COMPRESSED_EXTS = new Set([".scd", ".tcd", ".dcd", ".ecd"]);
const ASCII_XBA_EXTS = new Set([".sba", ".tba", ".dba", ".eba"]);

export function normalizeBool(value: DbValue): boolean {
  if (typeof value === "boolean") {
    return value;
  }
  if (typeof value === "number") {
    return value !== 0;
  }
  if (typeof value === "string") {
    const norm = value.trim().toLowerCase();
    return norm === "t" || norm === "true" || norm === "1" || norm === "yes";
  }
  return false;
}

export function normalizeNullableString(value: DbValue): string | null {
  if (value === null || value === undefined) {
    return null;
  }
  if (typeof value === "string") {
    return value === "" ? null : value;
  }
  if (value instanceof Date) {
    return utcIso(value);
  }
  return String(value);
}

export function normalizeNullableNumber(value: DbValue): number | null {
  return toFiniteNumber(value);
}

/**
 * Normalize Postgres `timestamp without time zone` (stored in UTC), ISO strings,
 * or Date instances into canonical UTC ISO-8601 strings ending with `Z`.
 */
export function utcIso(value: DbValue): string | null {
  if (value === null || value === undefined) {
    return null;
  }
  if (value instanceof Date) {
    const ms = value.getTime();
    return Number.isFinite(ms) ? value.toISOString() : null;
  }
  const s = String(value).trim();
  if (!s) {
    return null;
  }

  // Naive SFMC Postgres UTC timestamp: "2026-07-03 10:54:44.266" or "2026-07-08 13:27:37"
  const naiveMatch = s.match(
    /^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2}:\d{2})(\.\d+)?$/,
  );
  if (naiveMatch) {
    const iso = `${naiveMatch[1]}T${naiveMatch[2]}${naiveMatch[3] ?? ".000"}Z`;
    return Number.isFinite(Date.parse(iso)) ? iso : null;
  }

  // Already UTC with Z suffix: preserve fractional digits if valid, else add .000
  const utcMatch = s.match(
    /^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2}:\d{2})(\.\d+)?Z$/i,
  );
  if (utcMatch) {
    const iso = `${utcMatch[1]}T${utcMatch[2]}${utcMatch[3] ?? ".000"}Z`;
    return Number.isFinite(Date.parse(iso)) ? iso : null;
  }

  const ms = Date.parse(s);
  return Number.isFinite(ms) ? new Date(ms).toISOString() : null;
}

export function utcDateParts(
  isoOrDate: string | Date,
): { year: string; month: string; day: string } {
  const iso = isoOrDate instanceof Date
    ? isoOrDate.toISOString()
    : (utcIso(isoOrDate) ?? new Date(isoOrDate).toISOString());
  return {
    year: iso.slice(0, 4),
    month: iso.slice(5, 7),
    day: iso.slice(8, 10),
  };
}

export function resolveGliderName(
  gliderName: DbValue,
  logFilePath: DbValue,
): string {
  const direct = normalizeNullableString(gliderName)?.trim();
  if (direct) {
    return direct;
  }
  const logPath = normalizeNullableString(logFilePath);
  if (logPath) {
    const base = logPath.split("/").pop() ?? logPath;
    const match = base.match(/^(.+?)_\d{8}T\d{6}_/);
    if (match?.[1]) {
      return match[1];
    }
  }
  return "unknown";
}

export function fileExtensionLower(filename: string): string {
  const dot = filename.lastIndexOf(".");
  if (dot === -1) return "";
  return filename.slice(dot).toLowerCase();
}

export function isCompressedBinary(filename: string): boolean {
  return BINARY_COMPRESSED_EXTS.has(fileExtensionLower(filename));
}

export function isUncompressedBinary(filename: string): boolean {
  return BINARY_UNCOMPRESSED_EXTS.has(fileExtensionLower(filename));
}

export function isConvertibleBinary(filename: string): boolean {
  const ext = fileExtensionLower(filename);
  return BINARY_COMPRESSED_EXTS.has(ext) || BINARY_UNCOMPRESSED_EXTS.has(ext);
}

export function xbaFilenameForBinary(filename: string): string | null {
  if (!isConvertibleBinary(filename)) {
    return null;
  }
  const uncompressed = uncompressedFilenameForCompressed(filename) ?? filename;
  const ext = fileExtensionLower(uncompressed);
  const stem = uncompressed.slice(0, uncompressed.length - ext.length);
  return `${stem}${ext.slice(0, -1)}a`;
}

export function uncompressedFilenameForCompressed(filename: string): string | null {
  if (!isCompressedBinary(filename)) {
    return null;
  }
  const ext = fileExtensionLower(filename);
  const stem = filename.slice(0, filename.length - ext.length);
  // .scd -> .sbd, .tcd -> .tbd, .dcd -> .dbd, .ecd -> .ebd
  return `${stem}.${ext[1]}bd`;
}

export function formatFromFilename(filename: string): string {
  const ext = fileExtensionLower(filename);
  if (BINARY_UNCOMPRESSED_EXTS.has(ext)) return "dinkum_binary";
  if (BINARY_COMPRESSED_EXTS.has(ext)) return "dinkum_cbinary";
  if (ASCII_XBA_EXTS.has(ext)) return "dinkum_ascii";
  if (ext === ".log") return "logs";
  if (ext === ".cac") return "cache";
  return "other";
}

export function transformSurfaceMovementToGpsEvent(
  row: SurfaceMovementRow,
): GpsRtdEvent | null {
  const gpsValid = normalizeBool(row.gps_valid);
  if (!gpsValid) {
    return null;
  }

  const coords = parseNmeaCoords(row.gps_lat, row.gps_lon);
  if (!coords) {
    return null;
  }

  const time = utcIso(row.gps_date_time) ?? utcIso(row.creation_date_time);
  if (!time) {
    return null;
  }

  const latNmea = toFiniteNumber(row.gps_lat);
  const lonNmea = toFiniteNumber(row.gps_lon);
  if (latNmea === null || lonNmea === null) {
    return null;
  }

  const platform = resolveGliderName(row.glider_name, row.log_file_path);
  const idNum = Number(row.id);
  const logFilePath = normalizeNullableString(row.log_file_path);
  const received = utcIso(row.creation_date_time) ?? undefined;

  return {
    time,
    platform,
    substream: "gps",
    source: logFilePath ?? "surface_movements",
    ...(received ? { received } : {}),
    lon: coords.lon,
    lat: coords.lat,
    payload: {
      deployment: normalizeNullableString(row.deployment_name),
      source: "surface_movements",
      source_id: idNum,
      dock_server_connection_id: Number(row.dock_server_connection_id),
      log_file_path: logFilePath,
      gps_valid: true,
      gps_lat_nmea: latNmea,
      gps_lon_nmea: lonNmea,
    },
  };
}

export interface TransformedSurfaceEvent {
  surface: SurfaceRtdEvent;
  alert: AlertRtdEvent | null;
}

export function transformSurfaceEvent(
  row: SurfaceEventRow,
): TransformedSurfaceEvent {
  const platform = resolveGliderName(row.glider_name, row.log_file_path);
  const deployment = normalizeNullableString(row.deployment_name);
  const idNum = Number(row.id);

  const surfaceTime =
    utcIso(row.surface_date_time) ??
    utcIso(row.time_of_last_update) ??
    utcIso(row.gps_date_time) ??
    new Date(0).toISOString();
  const gpsTime = utcIso(row.gps_date_time);
  const received = utcIso(row.time_of_last_update) ?? undefined;
  const logFilePath = normalizeNullableString(row.log_file_path);
  const gpsValid = normalizeBool(row.gps_valid);
  const coords = gpsValid ? parseNmeaCoords(row.gps_lat, row.gps_lon) : null;

  const wpCoords = parseNmeaCoords(
    row.next_waypoint_lat,
    row.next_waypoint_lon,
  );
  const nextWaypoint: SurfaceNextWaypoint | null = wpCoords
    ? {
      lat: wpCoords.lat,
      lon: wpCoords.lon,
      bearing_deg: normalizeNullableNumber(row.next_waypoint_bearing_in_deg),
      range_m: normalizeNullableNumber(row.next_waypoint_range_inm),
    }
    : null;

  const abort = normalizeBool(row.abort);
  const abortTime = utcIso(row.abort_date_time);
  const reason = normalizeNullableString(row.reason) ?? "";
  const moreDetails = normalizeNullableString(row.more_details);

  const surface: SurfaceRtdEvent = {
    time: surfaceTime,
    platform,
    substream: "surface",
    source: logFilePath ?? "surface_events",
    ...(received ? { received } : {}),
    ...(coords ? { lon: coords.lon, lat: coords.lat } : {}),
    payload: {
      deployment,
      source: "surface_events",
      source_id: idNum,
      dock_server_connection_id: Number(row.dock_server_connection_id),
      mission_execution_segment_id: normalizeNullableNumber(
        row.mission_execution_segment_id,
      ),
      log_file_path: logFilePath,
      surface_time: surfaceTime,
      gps_time: gpsTime,
      gps_valid: gpsValid,
      reason,
      more_details: moreDetails,
      abort,
      abort_time: abortTime,
      next_waypoint: nextWaypoint,
      counts: {
        mission_errors: normalizeNullableNumber(row.mission_errors),
        mission_oddities: normalizeNullableNumber(row.mission_oddities),
        mission_warnings: normalizeNullableNumber(row.mission_warnings),
        segment_errors: normalizeNullableNumber(row.segment_errors),
        segment_oddities: normalizeNullableNumber(row.segment_oddities),
        segment_warnings: normalizeNullableNumber(row.segment_warnings),
        total_errors: normalizeNullableNumber(row.total_errors),
        total_oddities: normalizeNullableNumber(row.total_oddities),
        total_warnings: normalizeNullableNumber(row.total_warnings),
      },
    },
  };

  let alert: AlertRtdEvent | null = null;
  if (abort) {
    alert = {
      time: abortTime ?? surfaceTime,
      platform,
      substream: "alert",
      source: "surface_events",
      ...(received ? { received } : {}),
      ...(coords ? { lon: coords.lon, lat: coords.lat } : {}),
      payload: {
        deployment,
        alert_source: "surface_events",
        alert_type: reason || "surface_abort",
        severity: "error",
        source_id: idNum,
        details: moreDetails,
        acknowledged: false,
      },
    };
  }

  return { surface, alert };
}

export function transformMissionExecutionAbortAlert(
  row: MissionExecutionAbortAlertRow,
): AlertRtdEvent {
  const platform = resolveGliderName(row.glider_name, null);
  const time =
    utcIso(row.abort_date_time) ??
    utcIso(row.creation_date_time) ??
    new Date(0).toISOString();
  const received = utcIso(row.creation_date_time) ?? undefined;
  const idNum = Number(row.id);

  return {
    time,
    platform,
    substream: "alert",
    source: "mission_execution_abort_alerts",
    ...(received ? { received } : {}),
    payload: {
      deployment: normalizeNullableString(row.deployment_name),
      alert_source: "mission_execution_abort_alerts",
      alert_type: normalizeNullableString(row.type) ?? "MISSION_ABORT",
      severity: "error",
      source_id: idNum,
      acknowledged: normalizeBool(row.acknowledged),
      abort_cause: normalizeNullableString(row.abort_cause),
      abort_details: normalizeNullableString(row.abort_details),
      segment: normalizeNullableString(row.segment),
      mission_name: normalizeNullableString(row.mission_name),
    },
  };
}

export function transformOutOfBandAbortAlert(
  row: OutOfBandAbortAlertRow,
): AlertRtdEvent {
  const platform = resolveGliderName(row.glider_name, null);
  const time =
    utcIso(row.abort_date_time) ??
    utcIso(row.creation_date_time) ??
    new Date(0).toISOString();
  const received = utcIso(row.creation_date_time) ?? undefined;
  const idNum = Number(row.id);

  return {
    time,
    platform,
    substream: "alert",
    source: "out_of_band_abort_alerts",
    ...(received ? { received } : {}),
    payload: {
      deployment: normalizeNullableString(row.deployment_name),
      alert_source: "out_of_band_abort_alerts",
      alert_type: normalizeNullableString(row.type) ?? "OUT_OF_BAND_ABORT",
      severity: "error",
      source_id: idNum,
      acknowledged: normalizeBool(row.acknowledged),
    },
  };
}

export function transformGliderMissedConnectionAlert(
  row: GliderMissedConnectionAlertRow,
): AlertRtdEvent {
  const platform = resolveGliderName(row.glider_name, row.log_file_path);
  const time = utcIso(row.creation_date_time) ?? new Date(0).toISOString();
  const idNum = Number(row.id);

  return {
    time,
    platform,
    substream: "alert",
    source: "glider_missed_connection_alerts",
    payload: {
      deployment: normalizeNullableString(row.deployment_name),
      alert_source: "glider_missed_connection_alerts",
      alert_type: normalizeNullableString(row.type) ?? "MISSED_CONNECTION",
      severity: "warning",
      source_id: idNum,
      acknowledged: normalizeBool(row.acknowledged),
      prior_connection_id: Number(row.prior_dock_server_connection_id),
      prior_connection_end: utcIso(row.prior_connection_end),
    },
  };
}

export interface ZmodemFileEventOptions {
  format?: string;
  sha256?: string | null;
  byteSize?: number | null;
  stagedPath?: string | null;
  xbaFilename?: string | null;
  xbaStagedPath?: string | null;
}

export function transformZmodemTransferToFileEvent(
  row: ZmodemTransferRow,
  opts: ZmodemFileEventOptions = {},
): FileRtdEvent {
  const platform = resolveGliderName(row.glider_name, row.log_file_path);
  const time =
    utcIso(row.last_status_update_date_time) ??
    utcIso(row.start_date_time) ??
    new Date(0).toISOString();
  const transferId = Number(row.id);
  const filename = row.file_name;
  const sha256 = opts.sha256 ?? null;
  const numBytes = normalizeNullableNumber(row.num_bytes_transferred);

  return {
    time,
    platform,
    substream: "file",
    source: "zmodem_transfers",
    payload: {
      deployment: normalizeNullableString(row.deployment_name),
      source: "zmodem_transfers",
      filename,
      format: opts.format ?? formatFromFilename(filename),
      sha256,
      byte_size: opts.byteSize ?? numBytes,
      staged_path: opts.stagedPath ?? null,
      xba_filename: opts.xbaFilename ?? null,
      xba_staged_path: opts.xbaStagedPath ?? null,
      transfer_id: transferId,
      num_bytes_transferred: numBytes,
      dock_server_connection_id: Number(row.dock_server_connection_id),
    },
  };
}

export interface FilesystemFileEventInput {
  platform: string;
  time: string;
  filename: string;
  format: string;
  sha256: string;
  byteSize: number;
  stagedPath: string;
  xbaFilename?: string | null;
  xbaStagedPath?: string | null;
  transferId?: number | null;
  deployment?: string | null;
  source?: FileEventSource;
}

export function transformFilesystemFileEvent(
  input: FilesystemFileEventInput,
): FileRtdEvent {
  const source = input.source ?? "from-glider";
  return {
    time: utcIso(input.time) ?? input.time,
    platform: input.platform,
    substream: "file",
    source,
    payload: {
      deployment: input.deployment ?? null,
      source,
      filename: input.filename,
      format: input.format,
      sha256: input.sha256,
      byte_size: input.byteSize,
      staged_path: input.stagedPath,
      xba_filename: input.xbaFilename ?? null,
      xba_staged_path: input.xbaStagedPath ?? null,
      transfer_id: input.transferId ?? null,
    },
  };
}

export interface LogAppendFileEventInput {
  platform: string;
  time: string;
  filename: string;
  sha256: string;
  byteSize: number;
  stagedPath: string;
  byteOffsetStart: number;
  byteOffsetEnd: number;
  lineCount?: number;
  deployment?: string | null;
}

export function transformLogAppendFileEvent(
  input: LogAppendFileEventInput,
): FileRtdEvent {
  return {
    time: utcIso(input.time) ?? input.time,
    platform: input.platform,
    substream: "file",
    source: "logs",
    payload: {
      deployment: input.deployment ?? null,
      source: "logs",
      filename: input.filename,
      format: "logs",
      sha256: input.sha256,
      byte_size: input.byteSize,
      staged_path: input.stagedPath,
      byte_offset_start: input.byteOffsetStart,
      byte_offset_end: input.byteOffsetEnd,
      line_count: input.lineCount,
    },
  };
}
