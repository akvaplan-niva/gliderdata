export type SyncCommand =
  | "sync"
  | "bootstrap"
  | "backfill-xba"
  | "flush-outbox"
  | "retry-xba"
  | "status";

export type Substream = "gps" | "surface" | "alert" | "file";

export type FileFormat =
  | "dinkum_binary"
  | "dinkum_cbinary"
  | "dinkum_ascii"
  | "logs"
  | "cache";

export type StagingFormat = FileFormat | "events";

export type FileStatus = "staged" | "converted" | "xba_pending" | "failed";

export type OutboxEndpoint = "/slocum/xba" | "/stream/slocum";
export type OutboxContentType = "text/plain" | "application/x-ndjson";
export type OutboxStatus = "pending" | "delivered" | "dead_letter";

export type XbaRetryStatus =
  | "pending"
  | "resolved"
  | "superseded"
  | "permanent_error";

export type StreamName =
  | "surface_movements"
  | "surface_events"
  | "zmodem_transfers"
  | "mission_execution_abort_alerts"
  | "out_of_band_abort_alerts"
  | "glider_missed_connection_alerts";

export interface SyncConfig {
  command: SyncCommand;
  dryRun: boolean;
  glider?: string;
  deployment?: string;
  since?: string;
  until?: string;
  stateDbPath: string;
  stagingRoot: string;
  dockserverRoot: string;
  cacheDir: string;
  fallbackCacheDir: string;
  rtdUrl: string;
  rtdUser: string;
  rtdPassword: string;
  pgUrl?: string;
  tsvDir?: string;
  skipPostgres: boolean;
  batchSize: number;
  force: boolean;
  json: boolean;
  updateCursors: boolean;
  help: boolean;
}

export type DbValue = Date | string | number | boolean | null | undefined;

export interface GliderRow {
  id: number;
  name: string;
  group_id: number;
}

export interface DeploymentRow {
  id: number;
  name: string;
  glider_id: number | null;
  state: string;
  start_date_time: Date | string;
  end_date_time: Date | string | null;
}

export interface ConnectionRow {
  id: number;
  active: boolean;
  start_date_time: Date | string;
  end_date_time: Date | string | null;
  log_file_path: string;
  type: string;
  dock_server_port_id: number | null;
  deployment_id: number | null;
}

export interface MissionRow {
  id: number;
  complete: boolean;
  end_date_time: Date | string | null;
  end_status: number | null;
  last_reported_date_time: Date | string;
  mission_name: string;
  mission_time: number;
  start_date_time: Date | string;
  deployment_id: number | null;
}

export interface MissionSegmentRow {
  id: number;
  first: boolean;
  last_reported_date_time: Date | string;
  mission_number_long_name: string;
  mission_number_short_name: string;
  start_date_time: Date | string;
  mission_execution_id: number | null;
  abort: boolean;
}

export interface SurfaceMovementRow {
  id: number;
  gps_date_time: Date | string;
  gps_invalid_reason: string | null;
  gps_lat: number | string;
  gps_lon: number | string;
  gps_valid: boolean | string;
  creation_date_time: Date | string;
  dock_server_connection_id: number;
  glider_name?: string | null;
  deployment_name?: string | null;
  log_file_path?: string | null;
}

export interface SurfaceEventRow {
  id: number;
  abort: boolean | string;
  abort_date_time: Date | string | null;
  gps_date_time: Date | string;
  gps_invalid_reason: string | null;
  gps_lat: number | string;
  gps_lon: number | string;
  gps_valid: boolean | string;
  mission_errors: number | string | null;
  mission_oddities: number | string | null;
  mission_warnings: number | string | null;
  next_waypoint_bearing_in_deg: number | string | null;
  next_waypoint_lat: number | string | null;
  next_waypoint_lon: number | string | null;
  next_waypoint_range_inm: number | string | null;
  reason: string;
  segment_errors: number | string | null;
  segment_oddities: number | string | null;
  segment_warnings: number | string | null;
  more_details: string | null;
  surface_date_time: Date | string;
  time_of_last_update: Date | string;
  total_errors: number | string | null;
  total_oddities: number | string | null;
  total_warnings: number | string | null;
  dock_server_connection_id: number;
  mission_execution_segment_id: number | null;
  glider_name?: string | null;
  deployment_name?: string | null;
  log_file_path?: string | null;
}

export interface ZmodemTransferRow {
  id: number;
  transfer_type: string;
  transfer_status: string;
  dock_server_connection_id: number;
  start_date_time: Date | string;
  last_status_update_date_time: Date | string;
  file_name: string;
  num_bytes_transferred: number | string;
  glider_name?: string | null;
  deployment_name?: string | null;
  log_file_path?: string | null;
}

export interface MissionExecutionAbortAlertRow {
  id: number;
  acknowledged: boolean | string;
  acknowledgement_date_time: Date | string | null;
  creation_date_time: Date | string;
  type: string;
  acknowledged_by_username: string | null;
  mission_execution_segment_id: number;
  abort_cause: string;
  abort_details: string;
  abort_date_time: Date | string;
  segment?: string | null;
  mission_name?: string | null;
  deployment_name?: string | null;
  glider_name?: string | null;
}

export interface OutOfBandAbortAlertRow {
  id: number;
  acknowledged: boolean | string;
  acknowledgement_date_time: Date | string | null;
  creation_date_time: Date | string;
  type: string;
  acknowledged_by_username: string | null;
  glider_deployment_id: number;
  abort_date_time: Date | string;
  deployment_name?: string | null;
  glider_name?: string | null;
}

export interface GliderMissedConnectionAlertRow {
  id: number;
  acknowledged: boolean | string;
  acknowledgement_date_time: Date | string | null;
  creation_date_time: Date | string;
  type: string;
  acknowledged_by_username: string | null;
  prior_dock_server_connection_id: number;
  prior_connection_end?: Date | string | null;
  deployment_name?: string | null;
  glider_name?: string | null;
  log_file_path?: string | null;
}

export interface BaseRtdEvent<
  TSubstream extends Substream = Substream,
  TPayload extends Record<string, unknown> = Record<string, unknown>,
> {
  time: string;
  platform: string;
  substream: TSubstream;
  source?: string;
  received?: string;
  lon?: number;
  lat?: number;
  depth?: number;
  dive?: number;
  payload: TPayload;
}

export interface GpsEventPayload extends Record<string, unknown> {
  deployment?: string | null;
  source: "surface_movements";
  source_id: number;
  dock_server_connection_id: number;
  log_file_path: string | null;
  gps_valid: true;
  gps_lat_nmea: number;
  gps_lon_nmea: number;
}

export interface GpsRtdEvent extends BaseRtdEvent<"gps", GpsEventPayload> {
  lon: number;
  lat: number;
}

export interface SurfaceNextWaypoint {
  lat: number;
  lon: number;
  bearing_deg: number | null;
  range_m: number | null;
}

export interface SurfaceEventCounts {
  mission_errors: number | null;
  mission_oddities: number | null;
  mission_warnings: number | null;
  segment_errors: number | null;
  segment_oddities: number | null;
  segment_warnings: number | null;
  total_errors: number | null;
  total_oddities: number | null;
  total_warnings: number | null;
}

export interface SurfaceEventPayload extends Record<string, unknown> {
  deployment?: string | null;
  source: "surface_events";
  source_id: number;
  dock_server_connection_id: number;
  mission_execution_segment_id: number | null;
  log_file_path?: string | null;
  surface_time: string;
  gps_time: string | null;
  gps_valid: boolean;
  reason: string;
  more_details: string | null;
  abort: boolean;
  abort_time: string | null;
  next_waypoint: SurfaceNextWaypoint | null;
  counts: SurfaceEventCounts;
}

export type SurfaceRtdEvent = BaseRtdEvent<"surface", SurfaceEventPayload>;

export type AlertSource =
  | "surface_events"
  | "mission_execution_abort_alerts"
  | "out_of_band_abort_alerts"
  | "glider_missed_connection_alerts";

export interface AlertEventPayload extends Record<string, unknown> {
  deployment?: string | null;
  alert_source: AlertSource;
  alert_type: string;
  severity: "error" | "warning" | "info";
  source_id: number;
  acknowledged: boolean;
  details?: string | null;
  abort_cause?: string | null;
  abort_details?: string | null;
  segment?: string | null;
  mission_name?: string | null;
  prior_connection_id?: number | null;
  prior_connection_end?: string | null;
}

export type AlertRtdEvent = BaseRtdEvent<"alert", AlertEventPayload>;

export type FileEventSource =
  | "zmodem_transfers"
  | "from-glider"
  | "logs"
  | "xba_conversion";

export interface FileEventPayload extends Record<string, unknown> {
  deployment?: string | null;
  source: FileEventSource;
  filename: string;
  format: string;
  sha256?: string | null;
  byte_size?: number | null;
  staged_path?: string | null;
  xba_filename?: string | null;
  xba_staged_path?: string | null;
  transfer_id?: number | null;
  num_bytes_transferred?: number | null;
  byte_offset_start?: number;
  byte_offset_end?: number;
  line_count?: number;
  dock_server_connection_id?: number | null;
}

export type FileRtdEvent = BaseRtdEvent<"file", FileEventPayload>;

export type RtdEvent =
  | GpsRtdEvent
  | SurfaceRtdEvent
  | AlertRtdEvent
  | FileRtdEvent;

export interface CursorRecord {
  stream: string;
  last_id: number;
  last_ts: string | null;
  updated_at: string;
}

export interface FileRecord {
  id: number;
  glider: string;
  filename: string;
  sha256: string;
  format: FileFormat;
  source_path: string;
  staged_path: string | null;
  xba_staged_path: string | null;
  file_mtime: string | null;
  byte_size: number;
  zmodem_transfer_id: number | null;
  status: FileStatus;
  last_error: string | null;
  first_seen_at: string;
  updated_at: string;
}

export interface LogOffsetRecord {
  glider: string;
  filename: string;
  inode: string | null;
  byte_offset: number;
  last_sha256: string | null;
  staged_path: string | null;
  updated_at: string;
}

export interface OutboxRecord {
  id: string;
  endpoint: OutboxEndpoint;
  content_type: OutboxContentType;
  dedup_key: string | null;
  payload_text: string | null;
  payload_path: string | null;
  glider: string | null;
  status: OutboxStatus;
  attempts: number;
  next_attempt_at: string;
  last_http_status: number | null;
  last_error: string | null;
  created_at: string;
  delivered_at: string | null;
}

export interface XbaRetryRecord {
  id: number;
  glider: string;
  filename: string;
  sha256: string;
  source_path: string;
  staged_binary_path: string;
  file_mtime: string;
  missing_cac: string | null;
  attempts: number;
  next_retry_at: string;
  last_error: string;
  status: XbaRetryStatus;
  created_at: string;
  updated_at: string;
}

export interface StateStatusSummary {
  cursors: CursorRecord[];
  files_by_status: Record<string, number>;
  outbox_by_status: Record<string, number>;
  xba_retry_by_status: Record<string, number>;
}

export interface XbaArtifact {
  glider: string;
  filename: string;
  xbaFilename: string;
  sha256: string;
  stagedXbaPath: string;
  content: Uint8Array;
}

export interface SinkResult {
  sink: string;
  ok: boolean;
  httpStatus?: number;
  error?: string;
  count?: number;
  retryAfterSeconds?: number;
  permanent?: boolean;
}

export interface EventSink {
  readonly name: string;
  supports(substream: Substream): boolean;
  sendEvents(events: RtdEvent[]): Promise<SinkResult>;
}

export interface XbaSink {
  readonly name: string;
  sendXba(item: XbaArtifact): Promise<SinkResult>;
}

export interface CmdResult {
  code: number;
  stdout: Uint8Array;
  stderr: string;
}

export interface ConverterRunner {
  runCompexp(inPath: string, outPath: string): Promise<CmdResult>;
  runDbd2asc(cacheDir: string, inPath: string): Promise<CmdResult>;
}

export interface SourceQueryOptions {
  glider?: string;
  deployment?: string;
  since?: string;
  until?: string;
  limit?: number;
}

export interface SourceProvider {
  readonly name: string;
  fetchSurfaceMovementsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<SurfaceMovementRow[]>;
  fetchSurfaceEventsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<SurfaceEventRow[]>;
  fetchCompletedZmodemTransfersAfter(
    lastTs: string,
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<ZmodemTransferRow[]>;
  fetchMissionExecutionAbortAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<MissionExecutionAbortAlertRow[]>;
  fetchOutOfBandAbortAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<OutOfBandAbortAlertRow[]>;
  fetchGliderMissedConnectionAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<GliderMissedConnectionAlertRow[]>;
  close?(): Promise<void>;
}
