import { join } from "node:path";
import {
  normalizeBool,
  normalizeNullableNumber,
  normalizeNullableString,
  resolveGliderName,
  utcIso,
} from "../transforms.ts";
import type {
  ConnectionRow,
  DbValue,
  DeploymentRow,
  GliderMissedConnectionAlertRow,
  GliderRow,
  MissionExecutionAbortAlertRow,
  MissionRow,
  MissionSegmentRow,
  OutOfBandAbortAlertRow,
  SourceProvider,
  SourceQueryOptions,
  SurfaceEventRow,
  SurfaceMovementRow,
  ZmodemTransferRow,
} from "../types.ts";
import type { DeploymentWindow } from "./postgres.ts";

export type TsvRawRow = Record<string, string | null>;

/**
 * Parse PostgreSQL TSV (`FORMAT csv, DELIMITER E'\t', HEADER true`) or `\N` text TSV
 * into normalized `{ column: string | null }` records.
 */
export function parseTsvRecords(text: string): TsvRawRow[] {
  const rows: string[][] = [];
  const wasQuotedRows: boolean[][] = [];

  let currentRow: string[] = [];
  let currentQuoted: boolean[] = [];
  let field = "";
  let inQuotes = false;
  let fieldQuoted = false;
  let atFieldStart = true;

  const pushField = () => {
    currentRow.push(field);
    currentQuoted.push(fieldQuoted);
    field = "";
    fieldQuoted = false;
    atFieldStart = true;
  };

  const pushRow = () => {
    if (
      currentRow.length > 1 ||
      (currentRow.length === 1 && (currentRow[0] !== "" || currentQuoted[0]))
    ) {
      rows.push(currentRow);
      wasQuotedRows.push(currentQuoted);
    }
    currentRow = [];
    currentQuoted = [];
    atFieldStart = true;
  };

  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (inQuotes) {
      if (ch === '"') {
        if (text[i + 1] === '"') {
          field += '"';
          i += 1;
        } else {
          inQuotes = false;
        }
      } else {
        field += ch;
      }
      continue;
    }

    if (atFieldStart && ch === '"') {
      inQuotes = true;
      fieldQuoted = true;
      atFieldStart = false;
      continue;
    }

    if (ch === "\t") {
      pushField();
      continue;
    }

    if (ch === "\r") {
      if (text[i + 1] === "\n") {
        i += 1;
      }
      pushField();
      pushRow();
      continue;
    }

    if (ch === "\n") {
      pushField();
      pushRow();
      continue;
    }

    field += ch;
    atFieldStart = false;
  }

  if (!atFieldStart || currentRow.length > 0 || fieldQuoted) {
    pushField();
    pushRow();
  }

  if (rows.length === 0) {
    return [];
  }

  const headers = rows[0].map((h) => h.trim());
  const records: TsvRawRow[] = [];

  for (let r = 1; r < rows.length; r++) {
    const values = rows[r];
    const quoted = wasQuotedRows[r];
    const rec: TsvRawRow = {};
    for (let c = 0; c < headers.length; c++) {
      const header = headers[c];
      if (!header) continue;
      const raw = values[c];
      const isQuoted = quoted[c] ?? false;
      if (raw === undefined) {
        rec[header] = null;
      } else if (!isQuoted && (raw === "\\N" || raw === "")) {
        rec[header] = null;
      } else {
        rec[header] = raw;
      }
    }
    records.push(rec);
  }

  return records;
}

async function readOptionalTsv(
  dir: string,
  filename: string,
): Promise<TsvRawRow[]> {
  const path = join(dir, filename);
  try {
    const text = await Deno.readTextFile(path);
    return parseTsvRecords(text);
  } catch (err) {
    if (err instanceof Deno.errors.NotFound) {
      return [];
    }
    throw err;
  }
}

function splitIsoForCompare(iso: string): { secMs: number; fracPadded: string } {
  const norm = utcIso(iso) ?? iso;
  const match = norm.match(
    /^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})(?:\.(\d+))?Z$/i,
  );
  if (!match) {
    return { secMs: Date.parse(norm) || 0, fracPadded: "000000000" };
  }
  const secMs = Date.parse(`${match[1]}Z`);
  const fracPadded = (match[2] ?? "").padEnd(9, "0").slice(0, 9);
  return { secMs, fracPadded };
}

export function compareUtcTimestamps(a: DbValue, b: DbValue): number {
  const isoA = utcIso(a);
  const isoB = utcIso(b);
  if (!isoA && !isoB) return 0;
  if (!isoA) return -1;
  if (!isoB) return 1;
  const pa = splitIsoForCompare(isoA);
  const pb = splitIsoForCompare(isoB);
  if (pa.secMs !== pb.secMs) {
    return pa.secMs < pb.secMs ? -1 : 1;
  }
  if (pa.fracPadded !== pb.fracPadded) {
    return pa.fracPadded < pb.fracPadded ? -1 : 1;
  }
  return 0;
}

function matchesQueryOptions(
  row: {
    gliderName: string | null;
    logFilePath?: string | null;
    deploymentName: string | null;
    time: DbValue;
  },
  opts?: SourceQueryOptions,
): boolean {
  if (!opts) return true;
  if (opts.glider) {
    const resolved = row.gliderName?.trim() ||
      (row.logFilePath ? resolveGliderName(null, row.logFilePath) : null);
    if (resolved !== opts.glider) {
      return false;
    }
  }
  if (opts.deployment && row.deploymentName !== opts.deployment) {
    return false;
  }
  if (opts.since && compareUtcTimestamps(row.time, opts.since) < 0) {
    return false;
  }
  if (opts.until && compareUtcTimestamps(row.time, opts.until) > 0) {
    return false;
  }
  return true;
}

function applyLimit<T>(rows: T[], limit?: number): T[] {
  if (limit !== undefined && Number.isInteger(limit) && limit > 0) {
    return rows.slice(0, limit);
  }
  return rows;
}

function reqNumber(val: string | null | undefined, fallback = 0): number {
  const n = normalizeNullableNumber(val);
  return n === null ? fallback : n;
}

interface LookupTables {
  glidersById: Map<number, GliderRow>;
  deploymentsById: Map<number, DeploymentRow>;
  deploymentsByName: Map<string, DeploymentRow>;
  connectionsById: Map<number, ConnectionRow>;
  missionsById: Map<number, MissionRow>;
  segmentsById: Map<number, MissionSegmentRow>;
}

export class TsvSource implements SourceProvider {
  readonly name = "tsv";
  readonly tsvDir: string;
  private lookupsPromise: Promise<LookupTables> | null = null;

  constructor(tsvDir: string) {
    this.tsvDir = tsvDir;
  }

  private async ensureDir(): Promise<void> {
    const stat = await Deno.stat(this.tsvDir);
    if (!stat.isDirectory) {
      throw new Error(`TSV path is not a directory: ${this.tsvDir}`);
    }
  }

  private loadLookups(): Promise<LookupTables> {
    if (!this.lookupsPromise) {
      this.lookupsPromise = this.readLookupsInternal();
    }
    return this.lookupsPromise;
  }

  private async readLookupsInternal(): Promise<LookupTables> {
    await this.ensureDir();

    const [
      gliderRaw,
      deploymentRaw,
      connectionRaw,
      missionRaw,
      segmentRaw,
    ] = await Promise.all([
      readOptionalTsv(this.tsvDir, "glider.tsv"),
      readOptionalTsv(this.tsvDir, "deployment.tsv"),
      readOptionalTsv(this.tsvDir, "connections.tsv"),
      readOptionalTsv(this.tsvDir, "missions.tsv"),
      readOptionalTsv(this.tsvDir, "mission_segments.tsv"),
    ]);

    const glidersById = new Map<number, GliderRow>();
    for (const r of gliderRaw) {
      const id = reqNumber(r.id);
      if (id > 0 && r.name) {
        glidersById.set(id, {
          id,
          name: r.name,
          group_id: reqNumber(r.group_id),
        });
      }
    }

    const deploymentsById = new Map<number, DeploymentRow>();
    const deploymentsByName = new Map<string, DeploymentRow>();
    for (const r of deploymentRaw) {
      const id = reqNumber(r.id);
      if (id > 0 && r.name) {
        const dep: DeploymentRow = {
          id,
          name: r.name,
          glider_id: normalizeNullableNumber(r.glider_id),
          state: r.state ?? "",
          start_date_time: utcIso(r.start_date_time) ?? r.start_date_time ?? "",
          end_date_time: utcIso(r.end_date_time),
        };
        deploymentsById.set(id, dep);
        deploymentsByName.set(dep.name, dep);
      }
    }

    const connectionsById = new Map<number, ConnectionRow>();
    for (const r of connectionRaw) {
      const id = reqNumber(r.id);
      if (id > 0) {
        connectionsById.set(id, {
          id,
          active: normalizeBool(r.active),
          start_date_time: utcIso(r.start_date_time) ?? r.start_date_time ?? "",
          end_date_time: utcIso(r.end_date_time),
          log_file_path: r.log_file_path ?? "",
          type: r.type ?? "",
          dock_server_port_id: normalizeNullableNumber(r.dock_server_port_id),
          deployment_id: normalizeNullableNumber(r.deployment_id),
        });
      }
    }

    const missionsById = new Map<number, MissionRow>();
    for (const r of missionRaw) {
      const id = reqNumber(r.id);
      if (id > 0) {
        missionsById.set(id, {
          id,
          complete: normalizeBool(r.complete),
          end_date_time: utcIso(r.end_date_time),
          end_status: normalizeNullableNumber(r.end_status),
          last_reported_date_time:
            utcIso(r.last_reported_date_time) ??
            r.last_reported_date_time ??
            "",
          mission_name: r.mission_name ?? "",
          mission_time: reqNumber(r.mission_time),
          start_date_time: utcIso(r.start_date_time) ?? r.start_date_time ?? "",
          deployment_id: normalizeNullableNumber(r.deployment_id),
        });
      }
    }

    const segmentsById = new Map<number, MissionSegmentRow>();
    for (const r of segmentRaw) {
      const id = reqNumber(r.id);
      if (id > 0) {
        segmentsById.set(id, {
          id,
          first: normalizeBool(r.first),
          last_reported_date_time:
            utcIso(r.last_reported_date_time) ??
            r.last_reported_date_time ??
            "",
          mission_number_long_name: r.mission_number_long_name ?? "",
          mission_number_short_name: r.mission_number_short_name ?? "",
          start_date_time: utcIso(r.start_date_time) ?? r.start_date_time ?? "",
          mission_execution_id: normalizeNullableNumber(r.mission_execution_id),
          abort: normalizeBool(r.abort),
        });
      }
    }

    return {
      glidersById,
      deploymentsById,
      deploymentsByName,
      connectionsById,
      missionsById,
      segmentsById,
    };
  }

  private resolveFromConnection(
    lookups: LookupTables,
    connId: number,
  ): {
    gliderName: string | null;
    deploymentName: string | null;
    logFilePath: string | null;
    conn: ConnectionRow | undefined;
  } {
    const conn = lookups.connectionsById.get(connId);
    const dep = conn?.deployment_id !== null && conn?.deployment_id !== undefined
      ? lookups.deploymentsById.get(conn.deployment_id)
      : undefined;
    const glider = dep?.glider_id !== null && dep?.glider_id !== undefined
      ? lookups.glidersById.get(dep.glider_id)
      : undefined;
    return {
      gliderName: glider?.name ?? null,
      deploymentName: dep?.name ?? null,
      logFilePath: normalizeNullableString(conn?.log_file_path),
      conn,
    };
  }

  async getDeploymentWindow(
    deploymentName: string,
  ): Promise<DeploymentWindow | null> {
    const lookups = await this.loadLookups();
    const dep = lookups.deploymentsByName.get(deploymentName);
    if (!dep) return null;
    const glider = dep.glider_id !== null && dep.glider_id !== undefined
      ? lookups.glidersById.get(dep.glider_id)
      : undefined;
    return {
      id: dep.id,
      name: dep.name,
      glider: glider?.name ?? null,
      start_date_time: utcIso(dep.start_date_time) ?? "",
      end_date_time: utcIso(dep.end_date_time),
    };
  }

  async fetchSurfaceMovementsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<SurfaceMovementRow[]> {
    const lookups = await this.loadLookups();
    const raw = await readOptionalTsv(this.tsvDir, "surface_movements.tsv");
    const out: SurfaceMovementRow[] = [];

    for (const r of raw) {
      const id = reqNumber(r.id);
      if (id <= lastId) continue;
      const connId = reqNumber(r.dock_server_connection_id);
      const ctx = this.resolveFromConnection(lookups, connId);
      const time = r.gps_date_time ?? r.creation_date_time;

      if (
        !matchesQueryOptions(
          {
            gliderName: ctx.gliderName,
            logFilePath: ctx.logFilePath,
            deploymentName: ctx.deploymentName,
            time,
          },
          opts,
        )
      ) {
        continue;
      }

      out.push({
        id,
        gps_date_time: utcIso(r.gps_date_time) ?? r.gps_date_time ?? "",
        gps_invalid_reason: normalizeNullableString(r.gps_invalid_reason),
        gps_lat: r.gps_lat ?? "",
        gps_lon: r.gps_lon ?? "",
        gps_valid: normalizeBool(r.gps_valid),
        creation_date_time:
          utcIso(r.creation_date_time) ?? r.creation_date_time ?? "",
        dock_server_connection_id: connId,
        glider_name: ctx.gliderName,
        deployment_name: ctx.deploymentName,
        log_file_path: ctx.logFilePath,
      });
    }

    out.sort((a, b) => a.id - b.id);
    return applyLimit(out, opts?.limit);
  }

  async fetchSurfaceEventsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<SurfaceEventRow[]> {
    const lookups = await this.loadLookups();
    const raw = await readOptionalTsv(this.tsvDir, "surface_events.tsv");
    const out: SurfaceEventRow[] = [];

    for (const r of raw) {
      const id = reqNumber(r.id);
      if (id <= lastId) continue;
      const connId = reqNumber(r.dock_server_connection_id);
      const ctx = this.resolveFromConnection(lookups, connId);
      const time =
        r.surface_date_time ?? r.time_of_last_update ?? r.gps_date_time;

      if (
        !matchesQueryOptions(
          {
            gliderName: ctx.gliderName,
            logFilePath: ctx.logFilePath,
            deploymentName: ctx.deploymentName,
            time,
          },
          opts,
        )
      ) {
        continue;
      }

      out.push({
        id,
        abort: normalizeBool(r.abort),
        abort_date_time: utcIso(r.abort_date_time),
        gps_date_time: utcIso(r.gps_date_time) ?? r.gps_date_time ?? "",
        gps_invalid_reason: normalizeNullableString(r.gps_invalid_reason),
        gps_lat: r.gps_lat ?? "",
        gps_lon: r.gps_lon ?? "",
        gps_valid: normalizeBool(r.gps_valid),
        mission_errors: normalizeNullableNumber(r.mission_errors),
        mission_oddities: normalizeNullableNumber(r.mission_oddities),
        mission_warnings: normalizeNullableNumber(r.mission_warnings),
        next_waypoint_bearing_in_deg: normalizeNullableNumber(
          r.next_waypoint_bearing_in_deg,
        ),
        next_waypoint_lat: normalizeNullableNumber(r.next_waypoint_lat),
        next_waypoint_lon: normalizeNullableNumber(r.next_waypoint_lon),
        next_waypoint_range_inm: normalizeNullableNumber(
          r.next_waypoint_range_inm,
        ),
        reason: r.reason ?? "",
        segment_errors: normalizeNullableNumber(r.segment_errors),
        segment_oddities: normalizeNullableNumber(r.segment_oddities),
        segment_warnings: normalizeNullableNumber(r.segment_warnings),
        more_details: normalizeNullableString(r.more_details),
        surface_date_time:
          utcIso(r.surface_date_time) ?? r.surface_date_time ?? "",
        time_of_last_update:
          utcIso(r.time_of_last_update) ?? r.time_of_last_update ?? "",
        total_errors: normalizeNullableNumber(r.total_errors),
        total_oddities: normalizeNullableNumber(r.total_oddities),
        total_warnings: normalizeNullableNumber(r.total_warnings),
        dock_server_connection_id: connId,
        mission_execution_segment_id: normalizeNullableNumber(
          r.mission_execution_segment_id,
        ),
        glider_name: ctx.gliderName,
        deployment_name: ctx.deploymentName,
        log_file_path: ctx.logFilePath,
      });
    }

    out.sort((a, b) => a.id - b.id);
    return applyLimit(out, opts?.limit);
  }

  async fetchCompletedZmodemTransfersAfter(
    lastTs: string,
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<ZmodemTransferRow[]> {
    const lookups = await this.loadLookups();
    const raw = await readOptionalTsv(this.tsvDir, "zmodem_transfers.tsv");
    const cursorTs = utcIso(lastTs) ?? "1970-01-01T00:00:00.000Z";
    const out: ZmodemTransferRow[] = [];

    for (const r of raw) {
      if (
        r.transfer_type !== "DOWNLOAD" ||
        r.transfer_status !== "COMPLETED"
      ) {
        continue;
      }

      const id = reqNumber(r.id);
      const updateTs =
        utcIso(r.last_status_update_date_time) ??
        utcIso(r.start_date_time) ??
        "1970-01-01T00:00:00.000Z";
      const cmp = compareUtcTimestamps(updateTs, cursorTs);
      if (cmp < 0 || (cmp === 0 && id <= lastId)) {
        continue;
      }

      const connId = reqNumber(r.dock_server_connection_id);
      const ctx = this.resolveFromConnection(lookups, connId);
      const time = r.last_status_update_date_time ?? r.start_date_time;

      if (
        !matchesQueryOptions(
          {
            gliderName: ctx.gliderName,
            logFilePath: ctx.logFilePath,
            deploymentName: ctx.deploymentName,
            time,
          },
          opts,
        )
      ) {
        continue;
      }

      out.push({
        id,
        transfer_type: r.transfer_type,
        transfer_status: r.transfer_status,
        dock_server_connection_id: connId,
        start_date_time: utcIso(r.start_date_time) ?? r.start_date_time ?? "",
        last_status_update_date_time: updateTs,
        file_name: r.file_name ?? "",
        num_bytes_transferred: reqNumber(r.num_bytes_transferred),
        glider_name: ctx.gliderName,
        deployment_name: ctx.deploymentName,
        log_file_path: ctx.logFilePath,
      });
    }

    out.sort((a, b) => {
      const cmp = compareUtcTimestamps(
        a.last_status_update_date_time,
        b.last_status_update_date_time,
      );
      return cmp !== 0 ? cmp : a.id - b.id;
    });

    return applyLimit(out, opts?.limit);
  }

  async fetchMissionExecutionAbortAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<MissionExecutionAbortAlertRow[]> {
    const lookups = await this.loadLookups();
    const raw = await readOptionalTsv(
      this.tsvDir,
      "mission_execution_abort_alerts.tsv",
    );
    const out: MissionExecutionAbortAlertRow[] = [];

    for (const r of raw) {
      const id = reqNumber(r.id);
      if (id <= lastId) continue;
      const segId = reqNumber(r.mission_execution_segment_id);
      const seg = lookups.segmentsById.get(segId);
      const mission =
        seg?.mission_execution_id !== null &&
          seg?.mission_execution_id !== undefined
          ? lookups.missionsById.get(seg.mission_execution_id)
          : undefined;
      const dep =
        mission?.deployment_id !== null && mission?.deployment_id !== undefined
          ? lookups.deploymentsById.get(mission.deployment_id)
          : undefined;
      const glider = dep?.glider_id !== null && dep?.glider_id !== undefined
        ? lookups.glidersById.get(dep.glider_id)
        : undefined;

      const gliderName = glider?.name ?? null;
      const deploymentName = dep?.name ?? null;
      const time = r.abort_date_time ?? r.creation_date_time;

      if (
        !matchesQueryOptions(
          { gliderName, deploymentName, time },
          opts,
        )
      ) {
        continue;
      }

      out.push({
        id,
        acknowledged: normalizeBool(r.acknowledged),
        acknowledgement_date_time: utcIso(r.acknowledgement_date_time),
        creation_date_time:
          utcIso(r.creation_date_time) ?? r.creation_date_time ?? "",
        type: r.type ?? "",
        acknowledged_by_username: normalizeNullableString(
          r.acknowledged_by_username,
        ),
        mission_execution_segment_id: segId,
        abort_cause: r.abort_cause ?? "",
        abort_details: r.abort_details ?? "",
        abort_date_time: utcIso(r.abort_date_time) ?? r.abort_date_time ?? "",
        segment: normalizeNullableString(seg?.mission_number_long_name),
        mission_name: normalizeNullableString(mission?.mission_name),
        deployment_name: deploymentName,
        glider_name: gliderName,
      });
    }

    out.sort((a, b) => a.id - b.id);
    return applyLimit(out, opts?.limit);
  }

  async fetchOutOfBandAbortAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<OutOfBandAbortAlertRow[]> {
    const lookups = await this.loadLookups();
    const raw = await readOptionalTsv(
      this.tsvDir,
      "out_of_band_abort_alerts.tsv",
    );
    const out: OutOfBandAbortAlertRow[] = [];

    for (const r of raw) {
      const id = reqNumber(r.id);
      if (id <= lastId) continue;
      const depId = reqNumber(r.glider_deployment_id);
      const dep = lookups.deploymentsById.get(depId);
      const glider = dep?.glider_id !== null && dep?.glider_id !== undefined
        ? lookups.glidersById.get(dep.glider_id)
        : undefined;

      const gliderName = glider?.name ?? null;
      const deploymentName = dep?.name ?? null;
      const time = r.abort_date_time ?? r.creation_date_time;

      if (
        !matchesQueryOptions(
          { gliderName, deploymentName, time },
          opts,
        )
      ) {
        continue;
      }

      out.push({
        id,
        acknowledged: normalizeBool(r.acknowledged),
        acknowledgement_date_time: utcIso(r.acknowledgement_date_time),
        creation_date_time:
          utcIso(r.creation_date_time) ?? r.creation_date_time ?? "",
        type: r.type ?? "",
        acknowledged_by_username: normalizeNullableString(
          r.acknowledged_by_username,
        ),
        glider_deployment_id: depId,
        abort_date_time: utcIso(r.abort_date_time) ?? r.abort_date_time ?? "",
        deployment_name: deploymentName,
        glider_name: gliderName,
      });
    }

    out.sort((a, b) => a.id - b.id);
    return applyLimit(out, opts?.limit);
  }

  async fetchGliderMissedConnectionAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<GliderMissedConnectionAlertRow[]> {
    const lookups = await this.loadLookups();
    const raw = await readOptionalTsv(
      this.tsvDir,
      "glider_missed_connection_alerts.tsv",
    );
    const out: GliderMissedConnectionAlertRow[] = [];

    for (const r of raw) {
      const id = reqNumber(r.id);
      if (id <= lastId) continue;
      const priorConnId = reqNumber(r.prior_dock_server_connection_id);
      const ctx = this.resolveFromConnection(lookups, priorConnId);
      const time = r.creation_date_time;

      if (
        !matchesQueryOptions(
          {
            gliderName: ctx.gliderName,
            logFilePath: ctx.logFilePath,
            deploymentName: ctx.deploymentName,
            time,
          },
          opts,
        )
      ) {
        continue;
      }

      out.push({
        id,
        acknowledged: normalizeBool(r.acknowledged),
        acknowledgement_date_time: utcIso(r.acknowledgement_date_time),
        creation_date_time:
          utcIso(r.creation_date_time) ?? r.creation_date_time ?? "",
        type: r.type ?? "",
        acknowledged_by_username: normalizeNullableString(
          r.acknowledged_by_username,
        ),
        prior_dock_server_connection_id: priorConnId,
        prior_connection_end: utcIso(ctx.conn?.end_date_time),
        deployment_name: ctx.deploymentName,
        glider_name: ctx.gliderName,
        log_file_path: ctx.logFilePath,
      });
    }

    out.sort((a, b) => a.id - b.id);
    return applyLimit(out, opts?.limit);
  }

  async close(): Promise<void> {
    // No external connection to close.
  }
}

export function createTsvSource(tsvDir: string): TsvSource {
  return new TsvSource(tsvDir);
}
