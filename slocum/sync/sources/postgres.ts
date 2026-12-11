import postgres from "postgres";
import { utcIso } from "../transforms.ts";
import type {
  DbValue,
  GliderMissedConnectionAlertRow,
  MissionExecutionAbortAlertRow,
  OutOfBandAbortAlertRow,
  SourceProvider,
  SourceQueryOptions,
  SurfaceEventRow,
  SurfaceMovementRow,
  ZmodemTransferRow,
} from "../types.ts";

export interface DeploymentWindow {
  id: number;
  name: string;
  glider: string | null;
  start_date_time: string;
  end_date_time: string | null;
}

const LOG_GLIDER_SQL_REGEX = "^([^/]+?)_[0-9]{8}T[0-9]{6}_";

function buildSqlClient(pgUrl: string) {
  return postgres(pgUrl, {
    max: 4,
    idle_timeout: 20,
    connect_timeout: 15,
    connection: {
      TimeZone: "UTC",
    },
    types: {
      // SFMC stores timestamp without time zone (OID 1114) in UTC.
      // Parse as UTC string directly to avoid local OS timezone shifts.
      timestampWithoutTz: {
        to: 1114,
        from: [1114],
        serialize: (value: unknown) => utcIso(value as DbValue) ?? String(value),
        parse: (raw: string) => utcIso(raw) ?? raw,
      },
      // Convert int8 / bigint (OID 20) to JS number when safely representable.
      int8: {
        to: 20,
        from: [20],
        serialize: (value: unknown) => String(value),
        parse: (raw: string) => {
          const num = Number(raw);
          return Number.isSafeInteger(num) ? num : raw;
        },
      },
    },
  });
}

function appendTimeAndScopeFilters(
  clauses: string[],
  params: postgres.SerializableParameter[],
  opts: SourceQueryOptions | undefined,
  cols: {
    gliderExpr: string;
    deploymentExpr: string;
    timeExpr: string;
  },
): void {
  if (opts?.glider) {
    params.push(opts.glider);
    clauses.push(`${cols.gliderExpr} = $${params.length}`);
  }
  if (opts?.deployment) {
    params.push(opts.deployment);
    clauses.push(`${cols.deploymentExpr} = $${params.length}`);
  }
  if (opts?.since) {
    params.push(opts.since);
    clauses.push(
      `${cols.timeExpr} >= ($${params.length}::timestamptz AT TIME ZONE 'UTC')`,
    );
  }
  if (opts?.until) {
    params.push(opts.until);
    clauses.push(
      `${cols.timeExpr} <= ($${params.length}::timestamptz AT TIME ZONE 'UTC')`,
    );
  }
}

function appendLimitClause(
  params: postgres.SerializableParameter[],
  limit: number | undefined,
): string {
  if (limit !== undefined && Number.isInteger(limit) && limit > 0) {
    params.push(limit);
    return ` LIMIT $${params.length}`;
  }
  return "";
}

export class PostgresSource implements SourceProvider {
  readonly name = "postgres";
  private readonly sql: ReturnType<typeof buildSqlClient>;

  constructor(pgUrl: string) {
    this.sql = buildSqlClient(pgUrl);
  }

  private async runReadOnly<T>(
    fn: (tx: postgres.TransactionSql<{
      timestampWithoutTz: string;
      int8: string | number;
    }>) => Promise<T>,
  ): Promise<T> {
    const res = await this.sql.begin("READ ONLY", async (tx) => {
      await tx.unsafe("SET LOCAL TIME ZONE 'UTC'");
      return await fn(tx);
    });
    return res as T;
  }

  async getDeploymentWindow(
    deploymentName: string,
  ): Promise<DeploymentWindow | null> {
    return await this.runReadOnly(async (tx) => {
      const rows = await tx.unsafe<
        {
          id: number;
          name: string;
          glider: string | null;
          start_date_time: DbValue;
          end_date_time: DbValue;
        }[]
      >(
        `SELECT
           gd.id,
           gd.name,
           g.name AS glider,
           gd.start_date_time,
           gd.end_date_time
         FROM public.glider_deployments gd
         LEFT JOIN public.gliders g ON g.id = gd.glider_id
         WHERE gd.name = $1
         LIMIT 1`,
        [deploymentName],
      );
      const row = rows[0];
      if (!row) return null;
      return {
        id: Number(row.id),
        name: row.name,
        glider: row.glider ?? null,
        start_date_time: utcIso(row.start_date_time) ?? "",
        end_date_time: utcIso(row.end_date_time),
      };
    });
  }

  async fetchSurfaceMovementsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<SurfaceMovementRow[]> {
    return await this.runReadOnly(async (tx) => {
      const params: postgres.SerializableParameter[] = [lastId];
      const clauses: string[] = ["sm.id > $1"];

      appendTimeAndScopeFilters(clauses, params, opts, {
        gliderExpr:
          `COALESCE(g.name, substring(regexp_replace(dsc.log_file_path, '^.*/', '') from '${LOG_GLIDER_SQL_REGEX}'))`,
        deploymentExpr: "gd.name",
        timeExpr: "COALESCE(sm.gps_date_time, sm.creation_date_time)",
      });

      const limitSql = appendLimitClause(params, opts?.limit);
      const query = `
        SELECT
          sm.id,
          sm.gps_date_time,
          sm.gps_invalid_reason,
          sm.gps_lat,
          sm.gps_lon,
          sm.gps_valid,
          sm.creation_date_time,
          sm.dock_server_connection_id,
          g.name AS glider_name,
          gd.name AS deployment_name,
          dsc.log_file_path AS log_file_path
        FROM public.surface_movements sm
        LEFT JOIN public.dock_server_connections dsc
          ON dsc.id = sm.dock_server_connection_id
        LEFT JOIN public.glider_deployments gd
          ON gd.id = dsc.deployment_id
        LEFT JOIN public.gliders g
          ON g.id = gd.glider_id
        WHERE ${clauses.join(" AND ")}
        ORDER BY sm.id ASC${limitSql}
      `;

      const rows = await tx.unsafe<SurfaceMovementRow[]>(query, params);
      return rows.map((r) => ({ ...r, id: Number(r.id) }));
    });
  }

  async fetchSurfaceEventsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<SurfaceEventRow[]> {
    return await this.runReadOnly(async (tx) => {
      const params: postgres.SerializableParameter[] = [lastId];
      const clauses: string[] = ["se.id > $1"];

      appendTimeAndScopeFilters(clauses, params, opts, {
        gliderExpr:
          `COALESCE(g.name, substring(regexp_replace(dsc.log_file_path, '^.*/', '') from '${LOG_GLIDER_SQL_REGEX}'))`,
        deploymentExpr: "gd.name",
        timeExpr:
          "COALESCE(se.surface_date_time, se.time_of_last_update, se.gps_date_time)",
      });

      const limitSql = appendLimitClause(params, opts?.limit);
      const query = `
        SELECT
          se.id,
          se.abort,
          se.abort_date_time,
          se.gps_date_time,
          se.gps_invalid_reason,
          se.gps_lat,
          se.gps_lon,
          se.gps_valid,
          se.mission_errors,
          se.mission_oddities,
          se.mission_warnings,
          se.next_waypoint_bearing_in_deg,
          se.next_waypoint_lat,
          se.next_waypoint_lon,
          se.next_waypoint_range_inm,
          se.reason,
          se.segment_errors,
          se.segment_oddities,
          se.segment_warnings,
          se.more_details,
          se.surface_date_time,
          se.time_of_last_update,
          se.total_errors,
          se.total_oddities,
          se.total_warnings,
          se.dock_server_connection_id,
          se.mission_execution_segment_id,
          g.name AS glider_name,
          gd.name AS deployment_name,
          dsc.log_file_path AS log_file_path
        FROM public.surface_events se
        LEFT JOIN public.dock_server_connections dsc
          ON dsc.id = se.dock_server_connection_id
        LEFT JOIN public.glider_deployments gd
          ON gd.id = dsc.deployment_id
        LEFT JOIN public.gliders g
          ON g.id = gd.glider_id
        LEFT JOIN public.mission_execution_segments mes
          ON mes.id = se.mission_execution_segment_id
        WHERE ${clauses.join(" AND ")}
        ORDER BY se.id ASC${limitSql}
      `;

      const rows = await tx.unsafe<SurfaceEventRow[]>(query, params);
      return rows.map((r) => ({ ...r, id: Number(r.id) }));
    });
  }

  async fetchCompletedZmodemTransfersAfter(
    lastTs: string,
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<ZmodemTransferRow[]> {
    return await this.runReadOnly(async (tx) => {
      const normalizedLastTs = utcIso(lastTs) ?? "1970-01-01T00:00:00.000Z";
      const params: postgres.SerializableParameter[] = [
        normalizedLastTs,
        lastId,
      ];
      const clauses: string[] = [
        "zt.transfer_type = 'DOWNLOAD'",
        "zt.transfer_status = 'COMPLETED'",
        "(zt.last_status_update_date_time, zt.id) > (($1::timestamptz AT TIME ZONE 'UTC'), $2::bigint)",
      ];

      appendTimeAndScopeFilters(clauses, params, opts, {
        gliderExpr:
          `COALESCE(g.name, substring(regexp_replace(dsc.log_file_path, '^.*/', '') from '${LOG_GLIDER_SQL_REGEX}'))`,
        deploymentExpr: "gd.name",
        timeExpr:
          "COALESCE(zt.last_status_update_date_time, zt.start_date_time)",
      });

      const limitSql = appendLimitClause(params, opts?.limit);
      const query = `
        SELECT
          zt.id,
          zt.transfer_type,
          zt.transfer_status,
          zt.dock_server_connection_id,
          zt.start_date_time,
          zt.last_status_update_date_time,
          zt.file_name,
          zt.num_bytes_transferred,
          g.name AS glider_name,
          gd.name AS deployment_name,
          dsc.log_file_path AS log_file_path
        FROM public.zmodem_transfers zt
        LEFT JOIN public.dock_server_connections dsc
          ON dsc.id = zt.dock_server_connection_id
        LEFT JOIN public.glider_deployments gd
          ON gd.id = dsc.deployment_id
        LEFT JOIN public.gliders g
          ON g.id = gd.glider_id
        WHERE ${clauses.join(" AND ")}
        ORDER BY zt.last_status_update_date_time ASC, zt.id ASC${limitSql}
      `;

      const rows = await tx.unsafe<ZmodemTransferRow[]>(query, params);
      return rows.map((r) => ({ ...r, id: Number(r.id) }));
    });
  }

  async fetchMissionExecutionAbortAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<MissionExecutionAbortAlertRow[]> {
    return await this.runReadOnly(async (tx) => {
      const params: postgres.SerializableParameter[] = [lastId];
      const clauses: string[] = ["meaa.id > $1"];

      appendTimeAndScopeFilters(clauses, params, opts, {
        gliderExpr: "g.name",
        deploymentExpr: "gd.name",
        timeExpr: "COALESCE(meaa.abort_date_time, meaa.creation_date_time)",
      });

      const limitSql = appendLimitClause(params, opts?.limit);
      const query = `
        SELECT
          meaa.id,
          meaa.acknowledged,
          meaa.acknowledgement_date_time,
          meaa.creation_date_time,
          meaa.type,
          meaa.acknowledged_by_username,
          meaa.mission_execution_segment_id,
          meaa.abort_cause,
          meaa.abort_details,
          meaa.abort_date_time,
          mes.mission_number_long_name AS segment,
          me.mission_name AS mission_name,
          gd.name AS deployment_name,
          g.name AS glider_name
        FROM public.mission_execution_abort_alerts meaa
        LEFT JOIN public.mission_execution_segments mes
          ON mes.id = meaa.mission_execution_segment_id
        LEFT JOIN public.mission_executions me
          ON me.id = mes.mission_execution_id
        LEFT JOIN public.glider_deployments gd
          ON gd.id = me.deployment_id
        LEFT JOIN public.gliders g
          ON g.id = gd.glider_id
        WHERE ${clauses.join(" AND ")}
        ORDER BY meaa.id ASC${limitSql}
      `;

      const rows = await tx.unsafe<MissionExecutionAbortAlertRow[]>(
        query,
        params,
      );
      return rows.map((r) => ({ ...r, id: Number(r.id) }));
    });
  }

  async fetchOutOfBandAbortAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<OutOfBandAbortAlertRow[]> {
    return await this.runReadOnly(async (tx) => {
      const params: postgres.SerializableParameter[] = [lastId];
      const clauses: string[] = ["oob.id > $1"];

      appendTimeAndScopeFilters(clauses, params, opts, {
        gliderExpr: "g.name",
        deploymentExpr: "gd.name",
        timeExpr: "COALESCE(oob.abort_date_time, oob.creation_date_time)",
      });

      const limitSql = appendLimitClause(params, opts?.limit);
      const query = `
        SELECT
          oob.id,
          oob.acknowledged,
          oob.acknowledgement_date_time,
          oob.creation_date_time,
          oob.type,
          oob.acknowledged_by_username,
          oob.glider_deployment_id,
          oob.abort_date_time,
          gd.name AS deployment_name,
          g.name AS glider_name
        FROM public.out_of_band_abort_alerts oob
        LEFT JOIN public.glider_deployments gd
          ON gd.id = oob.glider_deployment_id
        LEFT JOIN public.gliders g
          ON g.id = gd.glider_id
        WHERE ${clauses.join(" AND ")}
        ORDER BY oob.id ASC${limitSql}
      `;

      const rows = await tx.unsafe<OutOfBandAbortAlertRow[]>(query, params);
      return rows.map((r) => ({ ...r, id: Number(r.id) }));
    });
  }

  async fetchGliderMissedConnectionAlertsAfter(
    lastId: number,
    opts?: SourceQueryOptions,
  ): Promise<GliderMissedConnectionAlertRow[]> {
    return await this.runReadOnly(async (tx) => {
      const params: postgres.SerializableParameter[] = [lastId];
      const clauses: string[] = ["gmca.id > $1"];

      appendTimeAndScopeFilters(clauses, params, opts, {
        gliderExpr:
          `COALESCE(g.name, substring(regexp_replace(dsc.log_file_path, '^.*/', '') from '${LOG_GLIDER_SQL_REGEX}'))`,
        deploymentExpr: "gd.name",
        timeExpr: "gmca.creation_date_time",
      });

      const limitSql = appendLimitClause(params, opts?.limit);
      const query = `
        SELECT
          gmca.id,
          gmca.acknowledged,
          gmca.acknowledgement_date_time,
          gmca.creation_date_time,
          gmca.type,
          gmca.acknowledged_by_username,
          gmca.prior_dock_server_connection_id,
          dsc.end_date_time AS prior_connection_end,
          gd.name AS deployment_name,
          g.name AS glider_name,
          dsc.log_file_path AS log_file_path
        FROM public.glider_missed_connection_alerts gmca
        LEFT JOIN public.dock_server_connections dsc
          ON dsc.id = gmca.prior_dock_server_connection_id
        LEFT JOIN public.glider_deployments gd
          ON gd.id = dsc.deployment_id
        LEFT JOIN public.gliders g
          ON g.id = gd.glider_id
        WHERE ${clauses.join(" AND ")}
        ORDER BY gmca.id ASC${limitSql}
      `;

      const rows = await tx.unsafe<GliderMissedConnectionAlertRow[]>(
        query,
        params,
      );
      return rows.map((r) => ({ ...r, id: Number(r.id) }));
    });
  }

  async close(): Promise<void> {
    await this.sql.end({ timeout: 5 });
  }
}

export function createPostgresSource(pgUrl: string): PostgresSource {
  return new PostgresSource(pgUrl);
}
