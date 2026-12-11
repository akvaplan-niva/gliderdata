import { DatabaseSync } from "node:sqlite";
import { dirname } from "node:path";
import { ulid } from "@std/ulid";
import type {
  CursorRecord,
  FileFormat,
  FileRecord,
  FileStatus,
  LogOffsetRecord,
  OutboxContentType,
  OutboxEndpoint,
  OutboxRecord,
  StateStatusSummary,
  XbaRetryRecord,
} from "./types.ts";

export interface StateStoreOptions {
  dryRun?: boolean;
}

export interface UpsertFileInput {
  glider: string;
  filename: string;
  sha256: string;
  format: FileFormat;
  sourcePath: string;
  stagedPath?: string | null;
  xbaStagedPath?: string | null;
  fileMtime?: string | null;
  byteSize: number;
  zmodemTransferId?: number | null;
  status: FileStatus;
  lastError?: string | null;
}

export interface UpsertLogOffsetInput {
  glider: string;
  filename: string;
  inode: string | null;
  byteOffset: number;
  lastSha256: string | null;
  stagedPath: string | null;
}

export interface EnqueueOutboxInput {
  endpoint: OutboxEndpoint;
  contentType: OutboxContentType;
  dedupKey: string;
  payloadText?: string | null;
  payloadPath?: string | null;
  glider?: string | null;
  nextAttemptAt?: string;
}

export interface EnqueueOutboxResult {
  id: string;
  inserted: boolean;
}

export interface EnqueueXbaRetryInput {
  glider: string;
  filename: string;
  sha256: string;
  sourcePath: string;
  stagedBinaryPath: string;
  fileMtime: string;
  missingCac: string | null;
  lastError: string;
  nowIso?: string;
}

export const SCHEMA_VERSION = 1;

const SCHEMA_DDL = `
CREATE TABLE IF NOT EXISTS schema_migrations (
  version INTEGER PRIMARY KEY,
  applied_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS cursors (
  stream TEXT PRIMARY KEY,
  last_id INTEGER NOT NULL DEFAULT 0,
  last_ts TEXT,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS files (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  glider TEXT NOT NULL,
  filename TEXT NOT NULL,
  sha256 TEXT NOT NULL,
  format TEXT NOT NULL,
  source_path TEXT NOT NULL,
  staged_path TEXT,
  xba_staged_path TEXT,
  file_mtime TEXT,
  byte_size INTEGER NOT NULL,
  zmodem_transfer_id INTEGER,
  status TEXT NOT NULL,
  last_error TEXT,
  first_seen_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  UNIQUE (glider, filename, sha256)
);
CREATE INDEX IF NOT EXISTS idx_files_glider_filename ON files (glider, filename);

CREATE TABLE IF NOT EXISTS log_offsets (
  glider TEXT NOT NULL,
  filename TEXT NOT NULL,
  inode TEXT,
  byte_offset INTEGER NOT NULL DEFAULT 0,
  last_sha256 TEXT,
  staged_path TEXT,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (glider, filename)
);

CREATE TABLE IF NOT EXISTS outbox (
  id TEXT PRIMARY KEY,
  endpoint TEXT NOT NULL,
  content_type TEXT NOT NULL,
  dedup_key TEXT UNIQUE,
  payload_text TEXT,
  payload_path TEXT,
  glider TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  attempts INTEGER NOT NULL DEFAULT 0,
  next_attempt_at TEXT NOT NULL,
  last_http_status INTEGER,
  last_error TEXT,
  created_at TEXT NOT NULL,
  delivered_at TEXT
);
CREATE INDEX IF NOT EXISTS idx_outbox_ready ON outbox (status, next_attempt_at);

CREATE TABLE IF NOT EXISTS xba_retry (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  glider TEXT NOT NULL,
  filename TEXT NOT NULL,
  sha256 TEXT NOT NULL,
  source_path TEXT NOT NULL,
  staged_binary_path TEXT NOT NULL,
  file_mtime TEXT NOT NULL,
  missing_cac TEXT,
  attempts INTEGER NOT NULL DEFAULT 0,
  next_retry_at TEXT NOT NULL,
  last_error TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  UNIQUE (glider, filename, sha256)
);
CREATE INDEX IF NOT EXISTS idx_xba_retry_ready ON xba_retry (status, next_retry_at);
`;

export function computeBackoffIso(attempts: number, nowMs = Date.now()): string {
  const delaySec = Math.min(3600, 15 * Math.pow(2, Math.max(0, attempts)));
  return new Date(nowMs + delaySec * 1000).toISOString();
}

function fileExists(path: string): boolean {
  try {
    Deno.statSync(path);
    return true;
  } catch (err) {
    if (err instanceof Deno.errors.NotFound) {
      return false;
    }
    throw err;
  }
}

export class StateStore {
  readonly dbPath: string;
  readonly dryRun: boolean;
  private readonly db: DatabaseSync;
  private readonly hasSchemaOnDisk: boolean;
  private txDepth = 0;

  private constructor(
    dbPath: string,
    dryRun: boolean,
    db: DatabaseSync,
    hasSchemaOnDisk: boolean,
  ) {
    this.dbPath = dbPath;
    this.dryRun = dryRun;
    this.db = db;
    this.hasSchemaOnDisk = hasSchemaOnDisk;
  }

  static open(dbPath: string, opts: StateStoreOptions = {}): StateStore {
    const dryRun = opts.dryRun ?? false;

    if (dryRun) {
      if (dbPath !== ":memory:" && fileExists(dbPath)) {
        const db = new DatabaseSync(dbPath, { readOnly: true });
        const row = db
          .prepare(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'schema_migrations'",
          )
          .get() as { name?: string } | undefined;
        return new StateStore(dbPath, true, db, Boolean(row?.name));
      }
      // No persistent state.db exists yet (or :memory: requested); keep dry-run purely in-memory
      const mem = new DatabaseSync(":memory:");
      mem.exec(SCHEMA_DDL);
      mem
        .prepare(
          "INSERT OR IGNORE INTO schema_migrations (version, applied_at) VALUES (?, ?)",
        )
        .run(SCHEMA_VERSION, new Date().toISOString());
      return new StateStore(dbPath, true, mem, true);
    }

    if (dbPath !== ":memory:") {
      const parent = dirname(dbPath);
      if (parent && parent !== ".") {
        Deno.mkdirSync(parent, { recursive: true });
      }
    }

    const db = new DatabaseSync(dbPath);
    db.exec(`
      PRAGMA journal_mode = WAL;
      PRAGMA busy_timeout = 5000;
      PRAGMA foreign_keys = ON;
      PRAGMA synchronous = NORMAL;
    `);
    db.exec(SCHEMA_DDL);
    db
      .prepare(
        "INSERT OR IGNORE INTO schema_migrations (version, applied_at) VALUES (?, ?)",
      )
      .run(SCHEMA_VERSION, new Date().toISOString());

    return new StateStore(dbPath, false, db, true);
  }

  close(): void {
    this.db.close();
  }

  transaction<T>(fn: () => T): T {
    if (this.dryRun) {
      return fn();
    }
    if (this.txDepth > 0) {
      return fn();
    }
    this.db.exec("BEGIN IMMEDIATE");
    this.txDepth += 1;
    try {
      const result = fn();
      this.db.exec("COMMIT");
      return result;
    } catch (err) {
      try {
        this.db.exec("ROLLBACK");
      } catch {
        // Ignore rollback errors after failed statement
      }
      throw err;
    } finally {
      this.txDepth -= 1;
    }
  }

  getCursor(stream: string): CursorRecord | null {
    if (!this.hasSchemaOnDisk) return null;
    const row = this.db
      .prepare(
        "SELECT stream, last_id, last_ts, updated_at FROM cursors WHERE stream = ?",
      )
      .get(stream) as unknown as CursorRecord | undefined;
    return row ? { ...row } : null;
  }

  upsertCursor(
    stream: string,
    lastId: number,
    lastTs: string | null = null,
    updatedAt = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `INSERT INTO cursors (stream, last_id, last_ts, updated_at)
         VALUES (?, ?, ?, ?)
         ON CONFLICT(stream) DO UPDATE SET
           last_id = excluded.last_id,
           last_ts = COALESCE(excluded.last_ts, cursors.last_ts),
           updated_at = excluded.updated_at`,
      )
      .run(stream, lastId, lastTs, updatedAt);
  }

  getLatestFile(glider: string, filename: string): FileRecord | null {
    if (!this.hasSchemaOnDisk) return null;
    const row = this.db
      .prepare(
        `SELECT id, glider, filename, sha256, format, source_path, staged_path,
                xba_staged_path, file_mtime, byte_size, zmodem_transfer_id,
                status, last_error, first_seen_at, updated_at
         FROM files
         WHERE glider = ? AND filename = ?
         ORDER BY id DESC
         LIMIT 1`,
      )
      .get(glider, filename) as unknown as FileRecord | undefined;
    return row ? { ...row } : null;
  }

  getFileByHash(
    glider: string,
    filename: string,
    sha256: string,
  ): FileRecord | null {
    if (!this.hasSchemaOnDisk) return null;
    const row = this.db
      .prepare(
        `SELECT id, glider, filename, sha256, format, source_path, staged_path,
                xba_staged_path, file_mtime, byte_size, zmodem_transfer_id,
                status, last_error, first_seen_at, updated_at
         FROM files
         WHERE glider = ? AND filename = ? AND sha256 = ?
         LIMIT 1`,
      )
      .get(glider, filename, sha256) as unknown as FileRecord | undefined;
    return row ? { ...row } : null;
  }

  hasProcessedFileHash(
    glider: string,
    filename: string,
    sha256: string,
  ): boolean {
    const existing = this.getFileByHash(glider, filename, sha256);
    if (!existing) return false;
    return (
      existing.status === "staged" ||
      existing.status === "converted" ||
      existing.status === "xba_pending"
    );
  }

  upsertFile(
    input: UpsertFileInput,
    nowIso = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `INSERT INTO files (
           glider, filename, sha256, format, source_path, staged_path,
           xba_staged_path, file_mtime, byte_size, zmodem_transfer_id,
           status, last_error, first_seen_at, updated_at
         ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(glider, filename, sha256) DO UPDATE SET
           format = excluded.format,
           source_path = excluded.source_path,
           staged_path = COALESCE(excluded.staged_path, files.staged_path),
           xba_staged_path = COALESCE(excluded.xba_staged_path, files.xba_staged_path),
           file_mtime = COALESCE(excluded.file_mtime, files.file_mtime),
           byte_size = excluded.byte_size,
           zmodem_transfer_id = COALESCE(excluded.zmodem_transfer_id, files.zmodem_transfer_id),
           status = excluded.status,
           last_error = excluded.last_error,
           updated_at = excluded.updated_at`,
      )
      .run(
        input.glider,
        input.filename,
        input.sha256,
        input.format,
        input.sourcePath,
        input.stagedPath ?? null,
        input.xbaStagedPath ?? null,
        input.fileMtime ?? null,
        input.byteSize,
        input.zmodemTransferId ?? null,
        input.status,
        input.lastError ?? null,
        nowIso,
        nowIso,
      );
  }

  markFileConverted(
    glider: string,
    filename: string,
    sha256: string,
    xbaStagedPath: string,
    nowIso = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `UPDATE files
         SET status = 'converted',
             xba_staged_path = ?,
             last_error = NULL,
             updated_at = ?
         WHERE glider = ? AND filename = ? AND sha256 = ?`,
      )
      .run(xbaStagedPath, nowIso, glider, filename, sha256);
  }

  markFileXbaPending(
    glider: string,
    filename: string,
    sha256: string,
    error: string,
    nowIso = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `UPDATE files
         SET status = 'xba_pending',
             last_error = ?,
             updated_at = ?
         WHERE glider = ? AND filename = ? AND sha256 = ?`,
      )
      .run(error, nowIso, glider, filename, sha256);
  }

  markFileFailed(
    glider: string,
    filename: string,
    sha256: string,
    error: string,
    nowIso = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `UPDATE files
         SET status = 'failed',
             last_error = ?,
             updated_at = ?
         WHERE glider = ? AND filename = ? AND sha256 = ?`,
      )
      .run(error, nowIso, glider, filename, sha256);
  }

  getLogOffset(glider: string, filename: string): LogOffsetRecord | null {
    if (!this.hasSchemaOnDisk) return null;
    const row = this.db
      .prepare(
        `SELECT glider, filename, inode, byte_offset, last_sha256, staged_path, updated_at
         FROM log_offsets
         WHERE glider = ? AND filename = ?`,
      )
      .get(glider, filename) as unknown as LogOffsetRecord | undefined;
    return row ? { ...row } : null;
  }

  upsertLogOffset(
    input: UpsertLogOffsetInput,
    nowIso = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `INSERT INTO log_offsets (
           glider, filename, inode, byte_offset, last_sha256, staged_path, updated_at
         ) VALUES (?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(glider, filename) DO UPDATE SET
           inode = excluded.inode,
           byte_offset = excluded.byte_offset,
           last_sha256 = excluded.last_sha256,
           staged_path = excluded.staged_path,
           updated_at = excluded.updated_at`,
      )
      .run(
        input.glider,
        input.filename,
        input.inode,
        input.byteOffset,
        input.lastSha256,
        input.stagedPath,
        nowIso,
      );
  }

  enqueueOutbox(
    input: EnqueueOutboxInput,
    nowIso = new Date().toISOString(),
  ): EnqueueOutboxResult {
    const id = ulid();
    if (this.dryRun) {
      return { id, inserted: false };
    }
    const nextAttemptAt = input.nextAttemptAt ?? nowIso;
    const res = this.db
      .prepare(
        `INSERT OR IGNORE INTO outbox (
           id, endpoint, content_type, dedup_key, payload_text, payload_path,
           glider, status, attempts, next_attempt_at, created_at
         ) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', 0, ?, ?)`,
      )
      .run(
        id,
        input.endpoint,
        input.contentType,
        input.dedupKey,
        input.payloadText ?? null,
        input.payloadPath ?? null,
        input.glider ?? null,
        nextAttemptAt,
        nowIso,
      );
    if (res.changes > 0) {
      return { id, inserted: true };
    }
    const existing = this.db
      .prepare("SELECT id FROM outbox WHERE dedup_key = ?")
      .get(input.dedupKey) as { id?: string } | undefined;
    return { id: existing?.id ?? id, inserted: false };
  }

  getReadyOutbox(opts: {
    force?: boolean;
    glider?: string;
    limit?: number;
    nowIso?: string;
  } = {}): OutboxRecord[] {
    if (!this.hasSchemaOnDisk) return [];
    const nowIso = opts.nowIso ?? new Date().toISOString();
    const limit = opts.limit ?? 500;
    const clauses: string[] = [];
    const params: (string | number)[] = [];

    if (opts.force) {
      clauses.push("status IN ('pending', 'dead_letter')");
    } else {
      clauses.push("status = 'pending'");
      clauses.push("next_attempt_at <= ?");
      params.push(nowIso);
    }

    if (opts.glider) {
      clauses.push("(glider = ? OR glider IS NULL)");
      params.push(opts.glider);
    }

    params.push(limit);

    const rows = this.db
      .prepare(
        `SELECT id, endpoint, content_type, dedup_key, payload_text, payload_path,
                glider, status, attempts, next_attempt_at, last_http_status,
                last_error, created_at, delivered_at
         FROM outbox
         WHERE ${clauses.join(" AND ")}
         ORDER BY created_at ASC, id ASC
         LIMIT ?`,
      )
      .all(...params) as unknown as OutboxRecord[];

    return rows.map((r) => ({ ...r }));
  }

  markOutboxDelivered(
    id: string,
    httpStatus: number,
    deliveredAt = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `UPDATE outbox
         SET status = 'delivered',
             last_http_status = ?,
             last_error = NULL,
             delivered_at = ?
         WHERE id = ?`,
      )
      .run(httpStatus, deliveredAt, id);
  }

  markOutboxFailed(
    id: string,
    httpStatus: number | null,
    error: string,
    maxAttempts = 20,
    nowMs = Date.now(),
  ): void {
    if (this.dryRun) return;
    const row = this.db
      .prepare("SELECT attempts FROM outbox WHERE id = ?")
      .get(id) as { attempts?: number } | undefined;
    const priorAttempts = row?.attempts ?? 0;
    const nextAttempts = priorAttempts + 1;
    const status = nextAttempts >= maxAttempts ? "dead_letter" : "pending";
    const nextAttemptAt = computeBackoffIso(priorAttempts, nowMs);

    this.db
      .prepare(
        `UPDATE outbox
         SET status = ?,
             attempts = ?,
             next_attempt_at = ?,
             last_http_status = ?,
             last_error = ?
         WHERE id = ?`,
      )
      .run(status, nextAttempts, nextAttemptAt, httpStatus, error, id);
  }

  supersedeOlderXbaRetries(
    glider: string,
    filename: string,
    newSha256: string,
    nowIso = new Date().toISOString(),
  ): number {
    if (this.dryRun) return 0;
    const res = this.db
      .prepare(
        `UPDATE xba_retry
         SET status = 'superseded',
             updated_at = ?
         WHERE glider = ? AND filename = ? AND sha256 != ? AND status = 'pending'`,
      )
      .run(nowIso, glider, filename, newSha256);
    return Number(res.changes);
  }

  enqueueXbaRetry(input: EnqueueXbaRetryInput): void {
    if (this.dryRun) return;
    const nowIso = input.nowIso ?? new Date().toISOString();
    const nowMs = Date.parse(nowIso);

    this.transaction(() => {
      this.supersedeOlderXbaRetries(
        input.glider,
        input.filename,
        input.sha256,
        nowIso,
      );

      const existing = this.db
        .prepare(
          "SELECT id, attempts FROM xba_retry WHERE glider = ? AND filename = ? AND sha256 = ?",
        )
        .get(input.glider, input.filename, input.sha256) as
        | { id: number; attempts: number }
        | undefined;

      if (existing) {
        const nextRetryAt = computeBackoffIso(existing.attempts, nowMs);
        this.db
          .prepare(
            `UPDATE xba_retry
             SET source_path = ?,
                 staged_binary_path = ?,
                 file_mtime = ?,
                 missing_cac = ?,
                 attempts = attempts + 1,
                 next_retry_at = ?,
                 last_error = ?,
                 status = 'pending',
                 updated_at = ?
             WHERE id = ?`,
          )
          .run(
            input.sourcePath,
            input.stagedBinaryPath,
            input.fileMtime,
            input.missingCac,
            nextRetryAt,
            input.lastError,
            nowIso,
            existing.id,
          );
      } else {
        const nextRetryAt = computeBackoffIso(0, nowMs);
        this.db
          .prepare(
            `INSERT INTO xba_retry (
               glider, filename, sha256, source_path, staged_binary_path,
               file_mtime, missing_cac, attempts, next_retry_at, last_error,
               status, created_at, updated_at
             ) VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?, ?, 'pending', ?, ?)`,
          )
          .run(
            input.glider,
            input.filename,
            input.sha256,
            input.sourcePath,
            input.stagedBinaryPath,
            input.fileMtime,
            input.missingCac,
            nextRetryAt,
            input.lastError,
            nowIso,
            nowIso,
          );
      }
    });
  }

  getReadyXbaRetries(opts: {
    force?: boolean;
    glider?: string;
    limit?: number;
    nowIso?: string;
  } = {}): XbaRetryRecord[] {
    if (!this.hasSchemaOnDisk) return [];
    const nowIso = opts.nowIso ?? new Date().toISOString();
    const limit = opts.limit ?? 200;
    const clauses = ["status = 'pending'"];
    const params: (string | number)[] = [];

    if (!opts.force) {
      clauses.push("next_retry_at <= ?");
      params.push(nowIso);
    }
    if (opts.glider) {
      clauses.push("glider = ?");
      params.push(opts.glider);
    }
    params.push(limit);

    const rows = this.db
      .prepare(
        `SELECT id, glider, filename, sha256, source_path, staged_binary_path,
                file_mtime, missing_cac, attempts, next_retry_at, last_error,
                status, created_at, updated_at
         FROM xba_retry
         WHERE ${clauses.join(" AND ")}
         ORDER BY created_at ASC, id ASC
         LIMIT ?`,
      )
      .all(...params) as unknown as XbaRetryRecord[];

    return rows.map((r) => ({ ...r }));
  }

  markXbaRetryResolved(
    id: number,
    nowIso = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `UPDATE xba_retry
         SET status = 'resolved',
             updated_at = ?
         WHERE id = ?`,
      )
      .run(nowIso, id);
  }

  markXbaRetrySuperseded(
    id: number,
    reason?: string,
    nowIso = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    if (reason !== undefined) {
      this.db
        .prepare(
          `UPDATE xba_retry
           SET status = 'superseded',
               last_error = ?,
               updated_at = ?
           WHERE id = ?`,
        )
        .run(reason, nowIso, id);
    } else {
      this.db
        .prepare(
          `UPDATE xba_retry
           SET status = 'superseded',
               updated_at = ?
           WHERE id = ?`,
        )
        .run(nowIso, id);
    }
  }

  markXbaRetryPermanentError(
    id: number,
    error: string,
    nowIso = new Date().toISOString(),
  ): void {
    if (this.dryRun) return;
    this.db
      .prepare(
        `UPDATE xba_retry
         SET status = 'permanent_error',
             last_error = ?,
             updated_at = ?
         WHERE id = ?`,
      )
      .run(error, nowIso, id);
  }

  bumpXbaRetryFailure(
    id: number,
    missingCac: string | null,
    error: string,
    nowMs = Date.now(),
  ): void {
    if (this.dryRun) return;
    const row = this.db
      .prepare("SELECT attempts FROM xba_retry WHERE id = ?")
      .get(id) as { attempts?: number } | undefined;
    const priorAttempts = row?.attempts ?? 0;
    const nextRetryAt = computeBackoffIso(priorAttempts, nowMs);
    const nowIso = new Date(nowMs).toISOString();

    this.db
      .prepare(
        `UPDATE xba_retry
         SET missing_cac = ?,
             attempts = attempts + 1,
             next_retry_at = ?,
             last_error = ?,
             updated_at = ?
         WHERE id = ?`,
      )
      .run(missingCac, nextRetryAt, error, nowIso, id);
  }

  getStatusSummary(): StateStatusSummary {
    if (!this.hasSchemaOnDisk) {
      return {
        cursors: [],
        files_by_status: {},
        outbox_by_status: {},
        xba_retry_by_status: {},
      };
    }

    const cursors = (this.db
      .prepare(
        "SELECT stream, last_id, last_ts, updated_at FROM cursors ORDER BY stream ASC",
      )
      .all() as unknown as CursorRecord[]).map((r) => ({ ...r }));

    const countByStatus = (table: string): Record<string, number> => {
      const rows = this.db
        .prepare(`SELECT status, COUNT(*) AS cnt FROM ${table} GROUP BY status`)
        .all() as unknown as { status: string; cnt: number }[];
      const out: Record<string, number> = {};
      for (const row of rows) {
        out[row.status] = Number(row.cnt);
      }
      return out;
    };

    return {
      cursors,
      files_by_status: countByStatus("files"),
      outbox_by_status: countByStatus("outbox"),
      xba_retry_by_status: countByStatus("xba_retry"),
    };
  }
}
