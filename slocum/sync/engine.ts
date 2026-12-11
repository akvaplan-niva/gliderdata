import { join } from "node:path";
import { ulid } from "@std/ulid";
import {
  compressedSiblingForUncompressedBinary,
  convertBinaryToXba,
} from "./converter.ts";
import { createDefaultSinkRouter, type SinkRouter } from "./sinks/router.ts";
import { flushOutbox, type FlushOutboxSummary, RtdSink } from "./sinks/rtd.ts";
import {
  computeFileSha256,
  discoverGliders,
  readLogIncrement,
  scanAllFromGlider,
  scanAllLogs,
  scanFromGliderDir,
  sha256Hex,
} from "./sources/filesystem.ts";
import type { DeploymentWindow } from "./sources/postgres.ts";
import {
  resolveLogPartitionIso,
  type StagedEventsBatch,
  stageBytes,
  stageEventsNdjson,
  stageFileCopy,
} from "./staging.ts";
import type { StateStore } from "./state.ts";
import {
  fileExtensionLower,
  formatFromFilename,
  isConvertibleBinary,
  resolveGliderName,
  transformFilesystemFileEvent,
  transformGliderMissedConnectionAlert,
  transformLogAppendFileEvent,
  transformMissionExecutionAbortAlert,
  transformOutOfBandAbortAlert,
  transformSurfaceEvent,
  transformSurfaceMovementToGpsEvent,
  transformZmodemTransferToFileEvent,
  utcIso,
  xbaFilenameForBinary,
} from "./transforms.ts";
import type {
  ConverterRunner,
  FileFormat,
  RtdEvent,
  SourceProvider,
  SourceQueryOptions,
  StateStatusSummary,
  StreamName,
  SyncConfig,
} from "./types.ts";

export interface EngineDeps {
  sourceProvider?: SourceProvider | null;
  converterRunner?: ConverterRunner;
  fetchImpl?: typeof fetch;
  rtdSink?: RtdSink;
  sinkRouter?: SinkRouter;
  now?: () => Date;
}

export interface StreamCounts {
  rowsRead: number;
  eventsEmitted: number;
  batchesStaged: number;
}

export interface SyncSummary {
  command: "sync";
  dryRun: boolean;
  postgresSkipped: boolean;
  streams: Record<StreamName, StreamCounts>;
  fromGlider: {
    cacStaged: number;
    binariesProcessed: number;
    binariesSkippedDedup: number;
    xbaConverted: number;
    xbaPending: number;
  };
  logs: {
    filesScanned: number;
    incrementsStaged: number;
  };
  retryXba: RetryXbaSummary;
  outboxFlush: FlushOutboxSummary;
}

export interface BootstrapSummary {
  command: "bootstrap";
  dryRun: boolean;
  updateCursors: boolean;
  counts: {
    surface_movements: number;
    surface_events: number;
    zmodem_transfers: number;
    mission_execution_abort_alerts: number;
    out_of_band_abort_alerts: number;
    glider_missed_connection_alerts: number;
    totalEvents: number;
    bySubstream: Record<string, number>;
  };
  stagedFiles: string[];
  outboxEnqueued: number;
  outboxFlush: FlushOutboxSummary;
}

export interface BackfillXbaSummary {
  command: "backfill-xba";
  dryRun: boolean;
  deploymentResolved: DeploymentWindow | null;
  scanned: number;
  processed: number;
  skippedDedup: number;
  converted: number;
  pendingRetry: number;
  stagedBinaries: string[];
  stagedXbas: string[];
  outboxEnqueued: number;
  outboxFlush: FlushOutboxSummary;
  warnings: string[];
}

export interface RetryXbaSummary {
  command: "retry-xba";
  dryRun: boolean;
  checked: number;
  retried: number;
  resolved: number;
  stillPending: number;
  superseded: number;
  permanentError: number;
  outboxEnqueued: number;
  outboxFlush?: FlushOutboxSummary;
}

interface DeploymentWindowProvider {
  getDeploymentWindow(deploymentName: string): Promise<DeploymentWindow | null>;
}

function hasDeploymentWindowProvider(
  source: SourceProvider | null | undefined,
): source is SourceProvider & DeploymentWindowProvider {
  return Boolean(
    source &&
      "getDeploymentWindow" in source &&
      typeof (source as unknown as DeploymentWindowProvider).getDeploymentWindow ===
        "function",
  );
}

function chunkArray<T>(items: T[], size: number): T[][] {
  if (items.length === 0) return [];
  const step = Math.max(1, size);
  const chunks: T[][] = [];
  for (let i = 0; i < items.length; i += step) {
    chunks.push(items.slice(i, i + step));
  }
  return chunks;
}

function makeDedupKey(base: string, force: boolean): string {
  return force ? `${base}:force:${ulid()}` : base;
}

async function statOrNull(path: string): Promise<Deno.FileInfo | null> {
  try {
    return await Deno.stat(path);
  } catch (err) {
    if (err instanceof Deno.errors.NotFound) {
      return null;
    }
    throw err;
  }
}

async function collectCacPathsInDir(dirPath: string): Promise<string[]> {
  const st = await statOrNull(dirPath);
  if (!st || !st.isDirectory) return [];
  const out: string[] = [];
  for await (const entry of Deno.readDir(dirPath)) {
    if (entry.name.startsWith(".")) continue;
    if (fileExtensionLower(entry.name) !== ".cac") continue;
    const full = join(dirPath, entry.name);
    const fst = await statOrNull(full);
    if (fst?.isFile) {
      out.push(full);
    }
  }
  out.sort();
  return out;
}

async function dirContainsCacCaseInsensitive(
  dirPath: string | undefined,
  cacFilename: string,
): Promise<boolean> {
  if (!dirPath) return false;
  const st = await statOrNull(dirPath);
  if (!st || !st.isDirectory) return false;
  const targetLower = cacFilename.toLowerCase();
  for await (const entry of Deno.readDir(dirPath)) {
    if (entry.name.toLowerCase() === targetLower) {
      const fst = await statOrNull(join(dirPath, entry.name));
      if (fst?.isFile) return true;
    }
  }
  return false;
}

async function cacExistsInAnyCache(
  cacFilename: string,
  cacheDir: string,
  fallbackCacheDir: string,
  fromGliderDir: string,
): Promise<boolean> {
  if (await dirContainsCacCaseInsensitive(cacheDir, cacFilename)) return true;
  if (await dirContainsCacCaseInsensitive(fallbackCacheDir, cacFilename)) {
    return true;
  }
  if (await dirContainsCacCaseInsensitive(fromGliderDir, cacFilename)) {
    return true;
  }
  return false;
}

function compareEvents(a: RtdEvent, b: RtdEvent): number {
  if (a.time !== b.time) return a.time < b.time ? -1 : 1;
  if (a.substream !== b.substream) return a.substream < b.substream ? -1 : 1;
  if (a.platform !== b.platform) return a.platform < b.platform ? -1 : 1;
  const sa = a.source ?? "";
  const sb = b.source ?? "";
  if (sa !== sb) return sa < sb ? -1 : 1;
  const pa = JSON.stringify(a.payload);
  const pb = JSON.stringify(b.payload);
  return pa < pb ? -1 : pa > pb ? 1 : 0;
}

function pickLaterIso(a?: string, b?: string | null): string | undefined {
  if (!a) return b ?? undefined;
  if (!b) return a;
  return Date.parse(a) >= Date.parse(b) ? a : b;
}

function pickEarlierIso(a?: string, b?: string | null): string | undefined {
  if (!a) return b ?? undefined;
  if (!b) return a;
  return Date.parse(a) <= Date.parse(b) ? a : b;
}

export class SyncEngine {
  readonly config: SyncConfig;
  readonly state: StateStore;
  readonly source: SourceProvider | null;
  readonly rtdSink: RtdSink;
  readonly sinkRouter: SinkRouter;
  private readonly converterRunner?: ConverterRunner;
  private readonly now: () => Date;

  constructor(opts: {
    config: SyncConfig;
    state: StateStore;
    deps?: EngineDeps;
  }) {
    this.config = opts.config;
    this.state = opts.state;
    this.source = opts.deps?.sourceProvider ?? null;
    this.converterRunner = opts.deps?.converterRunner;
    this.now = opts.deps?.now ?? (() => new Date());
    this.rtdSink = opts.deps?.rtdSink ??
      new RtdSink({
        rtdUrl: opts.config.rtdUrl,
        rtdUser: opts.config.rtdUser,
        rtdPassword: opts.config.rtdPassword,
        fetchImpl: opts.deps?.fetchImpl,
      });
    this.sinkRouter = opts.deps?.sinkRouter ??
      createDefaultSinkRouter({
        stagingRoot: opts.config.stagingRoot,
        rtdSink: this.rtdSink,
        includeRtdDirect: false,
      });
  }

  private async dispatchExtraSinks(events: RtdEvent[]): Promise<void> {
    if (this.config.dryRun || events.length === 0) return;
    const extraSinks = this.sinkRouter
      .getEventSinks()
      .filter((s) => s.name !== "staging" && s.name !== "rtd");
    for (const sink of extraSinks) {
      const matching = events.filter((ev) => sink.supports(ev.substream));
      if (matching.length > 0) {
        await sink.sendEvents(matching).catch(() => {});
      }
    }
  }

  private async getExtraCacsForGlider(
    glider: string,
    cacheMap: Map<string, string[]>,
  ): Promise<string[]> {
    const existing = cacheMap.get(glider);
    if (existing !== undefined) return existing;
    const dir = join(this.config.dockserverRoot, glider, "from-glider");
    const cacs = await collectCacPathsInDir(dir);
    cacheMap.set(glider, cacs);
    return cacs;
  }

  private async stageAndEnqueueStreamEvents(opts: {
    stream: StreamName;
    events: RtdEvent[];
    minId: number;
    maxId: number;
    lastId: number;
    lastTs: string | null;
  }): Promise<{ batchesStaged: number }> {
    const nowIso = this.now().toISOString();
    let batchesStaged = 0;

    if (opts.events.length === 0) {
      this.state.transaction(() => {
        this.state.upsertCursor(opts.stream, opts.lastId, opts.lastTs, nowIso);
      });
      return { batchesStaged: 0 };
    }

    const slices = chunkArray(opts.events, this.config.batchSize);
    const allBatches: StagedEventsBatch[] = [];
    for (const slice of slices) {
      const staged = await stageEventsNdjson({
        stagingRoot: this.config.stagingRoot,
        streamOrBatch: opts.stream,
        events: slice,
      });
      allBatches.push(...staged);
    }
    batchesStaged = allBatches.length;

    this.state.transaction(() => {
      for (const batch of allBatches) {
        this.state.enqueueOutbox(
          {
            endpoint: "/stream/slocum",
            contentType: "application/x-ndjson",
            dedupKey:
              `stream:${opts.stream}:${opts.minId}-${opts.maxId}:${batch.glider}:${batch.datePartition}:${batch.sha256}`,
            payloadText: batch.ndjsonText,
            glider: batch.glider,
          },
          nowIso,
        );
      }
      this.state.upsertCursor(opts.stream, opts.lastId, opts.lastTs, nowIso);
    });

    await this.dispatchExtraSinks(opts.events);
    return { batchesStaged };
  }

  async runSync(): Promise<SyncSummary> {
    const streams: Record<StreamName, StreamCounts> = {
      surface_movements: { rowsRead: 0, eventsEmitted: 0, batchesStaged: 0 },
      surface_events: { rowsRead: 0, eventsEmitted: 0, batchesStaged: 0 },
      zmodem_transfers: { rowsRead: 0, eventsEmitted: 0, batchesStaged: 0 },
      mission_execution_abort_alerts: {
        rowsRead: 0,
        eventsEmitted: 0,
        batchesStaged: 0,
      },
      out_of_band_abort_alerts: {
        rowsRead: 0,
        eventsEmitted: 0,
        batchesStaged: 0,
      },
      glider_missed_connection_alerts: {
        rowsRead: 0,
        eventsEmitted: 0,
        batchesStaged: 0,
      },
    };

    const processedInRun = new Set<string>();
    const gliderCacCache = new Map<string, string[]>();
    const postgresSkipped = this.config.skipPostgres || !this.source;
    const dbChunkLimit = Math.max(this.config.batchSize, 500);

    let cacStaged = 0;
    let binariesProcessed = 0;
    let binariesSkippedDedup = 0;
    let xbaConverted = 0;
    let xbaPending = 0;

    if (!postgresSkipped && this.source) {
      // 1. surface_movements (unscoped across all gliders)
      let smCursorId = this.state.getCursor("surface_movements")?.last_id ?? 0;
      while (true) {
        const rows = await this.source.fetchSurfaceMovementsAfter(smCursorId, {
          limit: dbChunkLimit,
        });
        if (rows.length === 0) break;
        streams.surface_movements.rowsRead += rows.length;

        const events: RtdEvent[] = [];
        for (const row of rows) {
          const ev = transformSurfaceMovementToGpsEvent(row);
          if (ev) events.push(ev);
        }

        const minId = rows[0].id;
        const maxId = rows[rows.length - 1].id;
        const lastRow = rows[rows.length - 1];
        const lastTs = utcIso(lastRow.gps_date_time) ??
          utcIso(lastRow.creation_date_time) ??
          this.now().toISOString();

        const res = await this.stageAndEnqueueStreamEvents({
          stream: "surface_movements",
          events,
          minId,
          maxId,
          lastId: maxId,
          lastTs,
        });
        streams.surface_movements.eventsEmitted += events.length;
        streams.surface_movements.batchesStaged += res.batchesStaged;
        smCursorId = maxId;

        if (rows.length < dbChunkLimit) break;
      }

      // 2. surface_events (unscoped across all gliders)
      let seCursorId = this.state.getCursor("surface_events")?.last_id ?? 0;
      while (true) {
        const rows = await this.source.fetchSurfaceEventsAfter(seCursorId, {
          limit: dbChunkLimit,
        });
        if (rows.length === 0) break;
        streams.surface_events.rowsRead += rows.length;

        const events: RtdEvent[] = [];
        let lastSurfaceTime: string | null = null;
        for (const row of rows) {
          const { surface, alert } = transformSurfaceEvent(row);
          events.push(surface);
          if (alert) events.push(alert);
          lastSurfaceTime = surface.time;
        }

        const minId = rows[0].id;
        const maxId = rows[rows.length - 1].id;
        const res = await this.stageAndEnqueueStreamEvents({
          stream: "surface_events",
          events,
          minId,
          maxId,
          lastId: maxId,
          lastTs: lastSurfaceTime ?? this.now().toISOString(),
        });
        streams.surface_events.eventsEmitted += events.length;
        streams.surface_events.batchesStaged += res.batchesStaged;
        seCursorId = maxId;

        if (rows.length < dbChunkLimit) break;
      }

      // 3. zmodem_transfers (unscoped, keyset cursor (last_ts, last_id))
      const zCur = this.state.getCursor("zmodem_transfers");
      let zLastTs = zCur?.last_ts ?? "1970-01-01T00:00:00.000Z";
      let zLastId = zCur?.last_id ?? 0;
      while (true) {
        const rows = await this.source.fetchCompletedZmodemTransfersAfter(
          zLastTs,
          zLastId,
          { limit: dbChunkLimit },
        );
        if (rows.length === 0) break;
        streams.zmodem_transfers.rowsRead += rows.length;

        const events: RtdEvent[] = [];
        const dbActions: (() => void)[] = [];
        const nowIso = this.now().toISOString();

        for (const row of rows) {
          const glider = resolveGliderName(row.glider_name, row.log_file_path);
          const filename = row.file_name;
          const zmodemTs = utcIso(row.last_status_update_date_time) ??
            utcIso(row.start_date_time) ??
            nowIso;
          const sourcePath = join(
            this.config.dockserverRoot,
            glider,
            "from-glider",
            filename,
          );
          const diskStat = await statOrNull(sourcePath);

          if (!diskStat || !diskStat.isFile) {
            events.push(transformZmodemTransferToFileEvent(row));
            continue;
          }

          const sha256 = await computeFileSha256(sourcePath);
          const dedupId = `${glider}\0${filename}\0${sha256}`;
          const existing = this.state.getFileByHash(glider, filename, sha256);
          const alreadyProcessed = processedInRun.has(dedupId) ||
            (!this.config.force &&
              this.state.hasProcessedFileHash(glider, filename, sha256));

          if (alreadyProcessed) {
            if (isConvertibleBinary(filename)) {
              binariesSkippedDedup += 1;
            }
            // Only emit metadata event if not previously correlated to a zmodem_transfer_id
            // (prevents duplicate staging/conversion/events on duplicate transfer rows like 00320000.scd)
            if (existing && existing.zmodem_transfer_id === null && !processedInRun.has(dedupId)) {
              const xbaName = isConvertibleBinary(filename)
                ? xbaFilenameForBinary(filename)
                : null;
              events.push(
                transformZmodemTransferToFileEvent(row, {
                  format: existing.format,
                  sha256,
                  byteSize: diskStat.size,
                  stagedPath: existing.staged_path,
                  xbaFilename: xbaName,
                  xbaStagedPath: existing.xba_staged_path,
                }),
              );
              dbActions.push(() => {
                this.state.upsertFile(
                  {
                    glider,
                    filename,
                    sha256,
                    format: existing.format,
                    sourcePath,
                    stagedPath: existing.staged_path,
                    xbaStagedPath: existing.xba_staged_path,
                    fileMtime: existing.file_mtime ?? zmodemTs,
                    byteSize: diskStat.size,
                    zmodemTransferId: row.id,
                    status: existing.status,
                    lastError: existing.last_error,
                  },
                  nowIso,
                );
              });
            }
            processedInRun.add(dedupId);
            continue;
          }

          if (isConvertibleBinary(filename)) {
            binariesProcessed += 1;
            const format = formatFromFilename(filename) as FileFormat;
            const stagedBin = await stageFileCopy({
              stagingRoot: this.config.stagingRoot,
              glider,
              format,
              timestampIso: zmodemTs,
              filename,
              sourcePath,
            });
            const extraCacFiles = await this.getExtraCacsForGlider(
              glider,
              gliderCacCache,
            );
            const conv = await convertBinaryToXba({
              inputPath: sourcePath,
              filename,
              cacheDir: this.config.cacheDir,
              fallbackCacheDir: this.config.fallbackCacheDir,
              extraCacFiles,
              runner: this.converterRunner,
            });

            if (conv.ok) {
              xbaConverted += 1;
              const stagedXba = await stageBytes({
                stagingRoot: this.config.stagingRoot,
                glider,
                format: "dinkum_ascii",
                timestampIso: zmodemTs,
                filename: conv.xbaFilename,
                content: conv.content,
              });
              events.push(
                transformZmodemTransferToFileEvent(row, {
                  format,
                  sha256,
                  byteSize: diskStat.size,
                  stagedPath: stagedBin.relativePath,
                  xbaFilename: conv.xbaFilename,
                  xbaStagedPath: stagedXba.relativePath,
                }),
              );
              dbActions.push(() => {
                this.state.supersedeOlderXbaRetries(
                  glider,
                  filename,
                  sha256,
                  nowIso,
                );
                this.state.upsertFile(
                  {
                    glider,
                    filename,
                    sha256,
                    format,
                    sourcePath,
                    stagedPath: stagedBin.relativePath,
                    xbaStagedPath: stagedXba.relativePath,
                    fileMtime: zmodemTs,
                    byteSize: diskStat.size,
                    zmodemTransferId: row.id,
                    status: "converted",
                  },
                  nowIso,
                );
                if (conv.hasData) {
                  this.state.enqueueOutbox(
                    {
                      endpoint: "/slocum/xba",
                      contentType: "text/plain",
                      dedupKey: makeDedupKey(
                        `xba:${glider}:${conv.sha256}`,
                        this.config.force,
                      ),
                      payloadPath: stagedXba.absolutePath,
                      glider,
                    },
                    nowIso,
                  );
                }
              });
            } else {
              xbaPending += 1;
              events.push(
                transformZmodemTransferToFileEvent(row, {
                  format,
                  sha256,
                  byteSize: diskStat.size,
                  stagedPath: stagedBin.relativePath,
                  xbaFilename: conv.xbaFilename,
                  xbaStagedPath: null,
                }),
              );
              dbActions.push(() => {
                this.state.supersedeOlderXbaRetries(
                  glider,
                  filename,
                  sha256,
                  nowIso,
                );
                this.state.upsertFile(
                  {
                    glider,
                    filename,
                    sha256,
                    format,
                    sourcePath,
                    stagedPath: stagedBin.relativePath,
                    fileMtime: zmodemTs,
                    byteSize: diskStat.size,
                    zmodemTransferId: row.id,
                    status: "xba_pending",
                    lastError: conv.error,
                  },
                  nowIso,
                );
                this.state.enqueueXbaRetry({
                  glider,
                  filename,
                  sha256,
                  sourcePath,
                  stagedBinaryPath: stagedBin.absolutePath,
                  fileMtime: zmodemTs,
                  missingCac: conv.missingCac,
                  lastError: conv.error,
                  nowIso,
                });
              });
            }
          } else if (fileExtensionLower(filename) === ".cac") {
            const stagedCac = await stageFileCopy({
              stagingRoot: this.config.stagingRoot,
              glider,
              format: "cache",
              timestampIso: zmodemTs,
              filename,
              sourcePath,
            });
            cacStaged += 1;
            events.push(
              transformZmodemTransferToFileEvent(row, {
                format: "cache",
                sha256,
                byteSize: diskStat.size,
                stagedPath: stagedCac.relativePath,
              }),
            );
            dbActions.push(() => {
              this.state.upsertFile(
                {
                  glider,
                  filename,
                  sha256,
                  format: "cache",
                  sourcePath,
                  stagedPath: stagedCac.relativePath,
                  fileMtime: zmodemTs,
                  byteSize: diskStat.size,
                  zmodemTransferId: row.id,
                  status: "staged",
                },
                nowIso,
              );
            });
          } else {
            events.push(
              transformZmodemTransferToFileEvent(row, {
                sha256,
                byteSize: diskStat.size,
              }),
            );
          }

          processedInRun.add(dedupId);
        }

        const minId = rows[0].id;
        const maxId = rows[rows.length - 1].id;
        const lastRow = rows[rows.length - 1];
        const nextTs = utcIso(lastRow.last_status_update_date_time) ??
          utcIso(lastRow.start_date_time) ??
          zLastTs;

        const allBatches: StagedEventsBatch[] = [];
        for (const slice of chunkArray(events, this.config.batchSize)) {
          const staged = await stageEventsNdjson({
            stagingRoot: this.config.stagingRoot,
            streamOrBatch: "zmodem_transfers",
            events: slice,
          });
          allBatches.push(...staged);
        }

        this.state.transaction(() => {
          for (const act of dbActions) {
            act();
          }
          for (const batch of allBatches) {
            this.state.enqueueOutbox(
              {
                endpoint: "/stream/slocum",
                contentType: "application/x-ndjson",
                dedupKey:
                  `stream:zmodem_transfers:${minId}-${maxId}:${batch.glider}:${batch.datePartition}:${batch.sha256}`,
                payloadText: batch.ndjsonText,
                glider: batch.glider,
              },
              nowIso,
            );
          }
          this.state.upsertCursor("zmodem_transfers", maxId, nextTs, nowIso);
        });

        await this.dispatchExtraSinks(events);
        streams.zmodem_transfers.eventsEmitted += events.length;
        streams.zmodem_transfers.batchesStaged += allBatches.length;
        zLastTs = nextTs;
        zLastId = maxId;

        if (rows.length < dbChunkLimit) break;
      }

      // 4a. mission_execution_abort_alerts
      let meaaCursorId =
        this.state.getCursor("mission_execution_abort_alerts")?.last_id ?? 0;
      while (true) {
        const rows = await this.source.fetchMissionExecutionAbortAlertsAfter(
          meaaCursorId,
          { limit: dbChunkLimit },
        );
        if (rows.length === 0) break;
        streams.mission_execution_abort_alerts.rowsRead += rows.length;
        const events = rows.map(transformMissionExecutionAbortAlert);
        const res = await this.stageAndEnqueueStreamEvents({
          stream: "mission_execution_abort_alerts",
          events,
          minId: rows[0].id,
          maxId: rows[rows.length - 1].id,
          lastId: rows[rows.length - 1].id,
          lastTs: events[events.length - 1]?.time ?? this.now().toISOString(),
        });
        streams.mission_execution_abort_alerts.eventsEmitted += events.length;
        streams.mission_execution_abort_alerts.batchesStaged +=
          res.batchesStaged;
        meaaCursorId = rows[rows.length - 1].id;
        if (rows.length < dbChunkLimit) break;
      }

      // 4b. out_of_band_abort_alerts
      let oobCursorId =
        this.state.getCursor("out_of_band_abort_alerts")?.last_id ?? 0;
      while (true) {
        const rows = await this.source.fetchOutOfBandAbortAlertsAfter(
          oobCursorId,
          { limit: dbChunkLimit },
        );
        if (rows.length === 0) break;
        streams.out_of_band_abort_alerts.rowsRead += rows.length;
        const events = rows.map(transformOutOfBandAbortAlert);
        const res = await this.stageAndEnqueueStreamEvents({
          stream: "out_of_band_abort_alerts",
          events,
          minId: rows[0].id,
          maxId: rows[rows.length - 1].id,
          lastId: rows[rows.length - 1].id,
          lastTs: events[events.length - 1]?.time ?? this.now().toISOString(),
        });
        streams.out_of_band_abort_alerts.eventsEmitted += events.length;
        streams.out_of_band_abort_alerts.batchesStaged += res.batchesStaged;
        oobCursorId = rows[rows.length - 1].id;
        if (rows.length < dbChunkLimit) break;
      }

      // 4c. glider_missed_connection_alerts
      let gmcaCursorId =
        this.state.getCursor("glider_missed_connection_alerts")?.last_id ?? 0;
      while (true) {
        const rows = await this.source.fetchGliderMissedConnectionAlertsAfter(
          gmcaCursorId,
          { limit: dbChunkLimit },
        );
        if (rows.length === 0) break;
        streams.glider_missed_connection_alerts.rowsRead += rows.length;
        const events = rows.map(transformGliderMissedConnectionAlert);
        const res = await this.stageAndEnqueueStreamEvents({
          stream: "glider_missed_connection_alerts",
          events,
          minId: rows[0].id,
          maxId: rows[rows.length - 1].id,
          lastId: rows[rows.length - 1].id,
          lastTs: events[events.length - 1]?.time ?? this.now().toISOString(),
        });
        streams.glider_missed_connection_alerts.eventsEmitted += events.length;
        streams.glider_missed_connection_alerts.batchesStaged +=
          res.batchesStaged;
        gmcaCursorId = rows[rows.length - 1].id;
        if (rows.length < dbChunkLimit) break;
      }
    }

    // 5. Filesystem from-glider/ scan (scoped by --glider if provided)
    const gliders = await discoverGliders(
      this.config.dockserverRoot,
      this.config.glider,
    );

    for (const glider of gliders) {
      const scanned = await scanFromGliderDir(this.config.dockserverRoot, glider);
      const cacFiles = scanned.filter((f) => f.isCac);
      const extraCacFiles = cacFiles.map((f) => f.sourcePath);
      gliderCacCache.set(glider, extraCacFiles);

      // First process .cac files so they are staged and available for binaries
      for (const cac of cacFiles) {
        const dedupId = `${glider}\0${cac.filename}\0${cac.sha256}`;
        if (processedInRun.has(dedupId)) continue;
        if (
          !this.config.force &&
          this.state.hasProcessedFileHash(glider, cac.filename, cac.sha256)
        ) {
          processedInRun.add(dedupId);
          continue;
        }

        const staged = await stageFileCopy({
          stagingRoot: this.config.stagingRoot,
          glider,
          format: "cache",
          timestampIso: cac.mtimeIso,
          filename: cac.filename,
          sourcePath: cac.sourcePath,
        });
        const nowIso = this.now().toISOString();
        this.state.transaction(() => {
          this.state.upsertFile(
            {
              glider,
              filename: cac.filename,
              sha256: cac.sha256,
              format: "cache",
              sourcePath: cac.sourcePath,
              stagedPath: staged.relativePath,
              fileMtime: cac.mtimeIso,
              byteSize: cac.byteSize,
              status: "staged",
            },
            nowIso,
          );
        });
        cacStaged += 1;
        processedInRun.add(dedupId);
      }

      // Then process convertible binaries
      const binaries = scanned.filter((f) => f.isBinary);
      for (const bin of binaries) {
        const dedupId = `${glider}\0${bin.filename}\0${bin.sha256}`;
        if (processedInRun.has(dedupId)) continue;

        if (
          !this.config.force &&
          this.state.hasProcessedFileHash(glider, bin.filename, bin.sha256)
        ) {
          binariesSkippedDedup += 1;
          processedInRun.add(dedupId);
          continue;
        }

        binariesProcessed += 1;
        const stagedBin = await stageFileCopy({
          stagingRoot: this.config.stagingRoot,
          glider,
          format: bin.format,
          timestampIso: bin.mtimeIso,
          filename: bin.filename,
          sourcePath: bin.sourcePath,
        });

        const compressedSibling = await compressedSiblingForUncompressedBinary(
          bin.sourcePath,
          bin.filename,
        );
        if (compressedSibling) {
          const nowIso = this.now().toISOString();
          this.state.upsertFile(
            {
              glider,
              filename: bin.filename,
              sha256: bin.sha256,
              format: bin.format,
              sourcePath: bin.sourcePath,
              stagedPath: stagedBin.relativePath,
              fileMtime: bin.mtimeIso,
              byteSize: bin.byteSize,
              status: "staged",
            },
            nowIso,
          );
          processedInRun.add(dedupId);
          continue;
        }

        const conv = await convertBinaryToXba({
          inputPath: bin.sourcePath,
          filename: bin.filename,
          cacheDir: this.config.cacheDir,
          fallbackCacheDir: this.config.fallbackCacheDir,
          extraCacFiles,
          runner: this.converterRunner,
        });

        const nowIso = this.now().toISOString();
        if (conv.ok) {
          xbaConverted += 1;
          const stagedXba = await stageBytes({
            stagingRoot: this.config.stagingRoot,
            glider,
            format: "dinkum_ascii",
            timestampIso: bin.mtimeIso,
            filename: conv.xbaFilename,
            content: conv.content,
          });
          const fileEvent = transformFilesystemFileEvent({
            platform: glider,
            time: bin.mtimeIso,
            filename: bin.filename,
            format: bin.format,
            sha256: bin.sha256,
            byteSize: bin.byteSize,
            stagedPath: stagedBin.relativePath,
            xbaFilename: conv.xbaFilename,
            xbaStagedPath: stagedXba.relativePath,
            source: "from-glider",
          });
          const eventBatches = await stageEventsNdjson({
            stagingRoot: this.config.stagingRoot,
            streamOrBatch: "from_glider",
            events: [fileEvent],
          });

          this.state.transaction(() => {
            this.state.supersedeOlderXbaRetries(
              glider,
              bin.filename,
              bin.sha256,
              nowIso,
            );
            this.state.upsertFile(
              {
                glider,
                filename: bin.filename,
                sha256: bin.sha256,
                format: bin.format,
                sourcePath: bin.sourcePath,
                stagedPath: stagedBin.relativePath,
                xbaStagedPath: stagedXba.relativePath,
                fileMtime: bin.mtimeIso,
                byteSize: bin.byteSize,
                status: "converted",
              },
              nowIso,
            );
            if (conv.hasData) {
              this.state.enqueueOutbox(
                {
                  endpoint: "/slocum/xba",
                  contentType: "text/plain",
                  dedupKey: makeDedupKey(
                    `xba:${glider}:${conv.sha256}`,
                    this.config.force,
                  ),
                  payloadPath: stagedXba.absolutePath,
                  glider,
                },
                nowIso,
              );
            }
            for (const batch of eventBatches) {
              this.state.enqueueOutbox(
                {
                  endpoint: "/stream/slocum",
                  contentType: "application/x-ndjson",
                  dedupKey: makeDedupKey(
                    `file:${glider}:${bin.filename}:${bin.sha256}:${batch.sha256}`,
                    this.config.force,
                  ),
                  payloadText: batch.ndjsonText,
                  glider,
                },
                nowIso,
              );
            }
          });
          await this.dispatchExtraSinks([fileEvent]);
        } else {
          xbaPending += 1;
          const fileEvent = transformFilesystemFileEvent({
            platform: glider,
            time: bin.mtimeIso,
            filename: bin.filename,
            format: bin.format,
            sha256: bin.sha256,
            byteSize: bin.byteSize,
            stagedPath: stagedBin.relativePath,
            xbaFilename: conv.xbaFilename,
            xbaStagedPath: null,
            source: "from-glider",
          });
          const eventBatches = await stageEventsNdjson({
            stagingRoot: this.config.stagingRoot,
            streamOrBatch: "from_glider",
            events: [fileEvent],
          });

          this.state.transaction(() => {
            this.state.supersedeOlderXbaRetries(
              glider,
              bin.filename,
              bin.sha256,
              nowIso,
            );
            this.state.upsertFile(
              {
                glider,
                filename: bin.filename,
                sha256: bin.sha256,
                format: bin.format,
                sourcePath: bin.sourcePath,
                stagedPath: stagedBin.relativePath,
                fileMtime: bin.mtimeIso,
                byteSize: bin.byteSize,
                status: "xba_pending",
                lastError: conv.error,
              },
              nowIso,
            );
            this.state.enqueueXbaRetry({
              glider,
              filename: bin.filename,
              sha256: bin.sha256,
              sourcePath: bin.sourcePath,
              stagedBinaryPath: stagedBin.absolutePath,
              fileMtime: bin.mtimeIso,
              missingCac: conv.missingCac,
              lastError: conv.error,
              nowIso,
            });
            for (const batch of eventBatches) {
              this.state.enqueueOutbox(
                {
                  endpoint: "/stream/slocum",
                  contentType: "application/x-ndjson",
                  dedupKey: makeDedupKey(
                    `file:${glider}:${bin.filename}:${bin.sha256}:${batch.sha256}`,
                    this.config.force,
                  ),
                  payloadText: batch.ndjsonText,
                  glider,
                },
                nowIso,
              );
            }
          });
          await this.dispatchExtraSinks([fileEvent]);
        }

        processedInRun.add(dedupId);
      }
    }

    // 6. Filesystem logs/*.log incremental scan (scoped by --glider if provided)
    const logEntries = await scanAllLogs(
      this.config.dockserverRoot,
      this.config.glider,
    );
    let incrementsStaged = 0;

    for (const entry of logEntries) {
      const prevOffset = this.state.getLogOffset(entry.glider, entry.filename);
      const inc = await readLogIncrement(entry, prevOffset);
      if (!inc) {
        const inodeChanged = Boolean(
          prevOffset &&
            entry.inode !== null &&
            prevOffset.inode !== null &&
            entry.inode !== prevOffset.inode,
        );
        const truncated = Boolean(
          prevOffset && entry.byteSize < prevOffset.byte_offset,
        );
        if (prevOffset && (inodeChanged || truncated)) {
          const resetNowIso = this.now().toISOString();
          this.state.transaction(() => {
            this.state.upsertLogOffset(
              {
                glider: entry.glider,
                filename: entry.filename,
                inode: entry.inode,
                byteOffset: 0,
                lastSha256: null,
                stagedPath: prevOffset.staged_path,
              },
              resetNowIso,
            );
          });
        }
        continue;
      }

      const partIso = resolveLogPartitionIso(entry.filename, entry.mtimeIso);
      const stagedLog = await stageFileCopy({
        stagingRoot: this.config.stagingRoot,
        glider: entry.glider,
        format: "logs",
        timestampIso: partIso,
        filename: entry.filename,
        sourcePath: entry.sourcePath,
      });

      const logEvent = transformLogAppendFileEvent({
        platform: entry.glider,
        time: entry.mtimeIso,
        filename: entry.filename,
        sha256: inc.sha256,
        byteSize: inc.byteSize,
        stagedPath: stagedLog.relativePath,
        byteOffsetStart: inc.byteOffsetStart,
        byteOffsetEnd: inc.byteOffsetEnd,
        lineCount: inc.lineCount,
      });
      const eventBatches = await stageEventsNdjson({
        stagingRoot: this.config.stagingRoot,
        streamOrBatch: "logs",
        events: [logEvent],
      });

      const nowIso = this.now().toISOString();
      this.state.transaction(() => {
        this.state.upsertLogOffset(
          {
            glider: entry.glider,
            filename: entry.filename,
            inode: entry.inode,
            byteOffset: inc.byteOffsetEnd,
            lastSha256: inc.sha256,
            stagedPath: stagedLog.relativePath,
          },
          nowIso,
        );
        for (const batch of eventBatches) {
          this.state.enqueueOutbox(
            {
              endpoint: "/stream/slocum",
              contentType: "application/x-ndjson",
              dedupKey:
                `log:${entry.glider}:${entry.filename}:${inc.sha256}:${inc.byteOffsetEnd}:${batch.sha256}`,
              payloadText: batch.ndjsonText,
              glider: entry.glider,
            },
            nowIso,
          );
        }
      });

      await this.dispatchExtraSinks([logEvent]);
      incrementsStaged += 1;
    }

    // 7. Sweep xba_retry
    const retryXba = await this.runRetryXba({ flushOutboxAfter: false });

    // 8. Flush outbox (unless --dry-run)
    const outboxFlush = await this.runFlushOutbox();

    return {
      command: "sync",
      dryRun: this.config.dryRun,
      postgresSkipped,
      streams,
      fromGlider: {
        cacStaged,
        binariesProcessed,
        binariesSkippedDedup,
        xbaConverted,
        xbaPending,
      },
      logs: {
        filesScanned: logEntries.length,
        incrementsStaged,
      },
      retryXba,
      outboxFlush,
    };
  }

  async runRetryXba(
    opts: { flushOutboxAfter?: boolean } = {},
  ): Promise<RetryXbaSummary> {
    const nowIso = this.now().toISOString();
    // Fetch pending rows; filter by readiness OR newly-available missing_cac
    const allPending = this.state.getReadyXbaRetries({
      force: true,
      glider: this.config.glider,
      limit: 500,
      nowIso,
    });

    const gliderCacCache = new Map<string, string[]>();
    let retried = 0;
    let resolved = 0;
    let stillPending = 0;
    let superseded = 0;
    let permanentError = 0;
    let outboxEnqueued = 0;

    for (const row of allPending) {
      const dueByTime = row.next_retry_at <= nowIso;
      const fromGliderDir = join(
        this.config.dockserverRoot,
        row.glider,
        "from-glider",
      );
      const cacNowPresent = row.missing_cac
        ? await cacExistsInAnyCache(
          row.missing_cac,
          this.config.cacheDir,
          this.config.fallbackCacheDir,
          fromGliderDir,
        )
        : false;

      if (!this.config.force && !dueByTime && !cacNowPresent) {
        continue;
      }

      retried += 1;
      const latestFile = this.state.getLatestFile(row.glider, row.filename);

      // Verify staged_binary_path exists and matches row.sha256 before conversion
      let actualSha: string | null = null;
      let readErr: string | null = null;
      try {
        actualSha = await computeFileSha256(row.staged_binary_path);
      } catch (err) {
        readErr = err instanceof Error ? err.message : String(err);
      }

      if (actualSha === null || actualSha !== row.sha256) {
        const reason = actualSha === null
          ? `staged_binary_path missing or unreadable (${row.staged_binary_path}): ${readErr ?? "unknown"}`
          : `staged_binary_path sha256 mismatch (expected ${row.sha256}, got ${actualSha})`;

        if (latestFile && latestFile.sha256 !== row.sha256) {
          this.state.markXbaRetrySuperseded(row.id, reason, nowIso);
          superseded += 1;
        } else {
          this.state.markXbaRetryPermanentError(row.id, reason, nowIso);
          permanentError += 1;
        }
        continue;
      }

      if (latestFile && latestFile.sha256 !== row.sha256) {
        this.state.markXbaRetrySuperseded(
          row.id,
          `Superseded by newer sha256 ${latestFile.sha256}`,
          nowIso,
        );
        superseded += 1;
        continue;
      }

      const extraCacFiles = await this.getExtraCacsForGlider(
        row.glider,
        gliderCacCache,
      );
      const conv = await convertBinaryToXba({
        inputPath: row.staged_binary_path,
        filename: row.filename,
        cacheDir: this.config.cacheDir,
        fallbackCacheDir: this.config.fallbackCacheDir,
        extraCacFiles,
        runner: this.converterRunner,
      });

      if (conv.ok) {
        const stagedXba = await stageBytes({
          stagingRoot: this.config.stagingRoot,
          glider: row.glider,
          format: "dinkum_ascii",
          timestampIso: row.file_mtime,
          filename: conv.xbaFilename,
          content: conv.content,
        });

        this.state.transaction(() => {
          this.state.markFileConverted(
            row.glider,
            row.filename,
            row.sha256,
            stagedXba.relativePath,
            nowIso,
          );
          this.state.markXbaRetryResolved(row.id, nowIso);
          if (conv.hasData) {
            const enq = this.state.enqueueOutbox(
              {
                endpoint: "/slocum/xba",
                contentType: "text/plain",
                dedupKey: makeDedupKey(
                  `xba:${row.glider}:${conv.sha256}`,
                  this.config.force,
                ),
                payloadPath: stagedXba.absolutePath,
                glider: row.glider,
              },
              nowIso,
            );
            if (enq.inserted) outboxEnqueued += 1;
          }
        });
        resolved += 1;
      } else {
        this.state.transaction(() => {
          this.state.bumpXbaRetryFailure(
            row.id,
            conv.missingCac,
            conv.error,
            Date.parse(nowIso),
          );
          this.state.markFileXbaPending(
            row.glider,
            row.filename,
            row.sha256,
            conv.error,
            nowIso,
          );
        });
        stillPending += 1;
      }
    }

    const flushOutboxAfter = opts.flushOutboxAfter ?? true;
    const outboxFlush = flushOutboxAfter
      ? await this.runFlushOutbox()
      : undefined;

    return {
      command: "retry-xba",
      dryRun: this.config.dryRun,
      checked: allPending.length,
      retried,
      resolved,
      stillPending,
      superseded,
      permanentError,
      outboxEnqueued,
      ...(outboxFlush ? { outboxFlush } : {}),
    };
  }

  async runFlushOutbox(): Promise<FlushOutboxSummary> {
    return await flushOutbox(this.state, this.rtdSink, {
      dryRun: this.config.dryRun,
      force: this.config.force,
      glider: this.config.glider,
      nowIso: this.now().toISOString(),
    });
  }

  async runBootstrap(): Promise<BootstrapSummary> {
    if (!this.source) {
      throw new Error(
        "bootstrap requires a source provider (--pg-url / DATABASE_URL or --tsv-dir)",
      );
    }

    const queryOpts: SourceQueryOptions = {
      glider: this.config.glider,
      deployment: this.config.deployment,
      since: this.config.since,
      until: this.config.until,
    };

    const [
      smRows,
      seRows,
      ztRows,
      meaaRows,
      oobRows,
      gmcaRows,
    ] = await Promise.all([
      this.source.fetchSurfaceMovementsAfter(0, queryOpts),
      this.source.fetchSurfaceEventsAfter(0, queryOpts),
      this.source.fetchCompletedZmodemTransfersAfter(
        "1970-01-01T00:00:00.000Z",
        0,
        queryOpts,
      ),
      this.source.fetchMissionExecutionAbortAlertsAfter(0, queryOpts),
      this.source.fetchOutOfBandAbortAlertsAfter(0, queryOpts),
      this.source.fetchGliderMissedConnectionAlertsAfter(0, queryOpts),
    ]);

    const events: RtdEvent[] = [];

    for (const row of smRows) {
      const ev = transformSurfaceMovementToGpsEvent(row);
      if (ev) events.push(ev);
    }

    for (const row of seRows) {
      const { surface, alert } = transformSurfaceEvent(row);
      events.push(surface);
      if (alert) events.push(alert);
    }

    for (const row of ztRows) {
      events.push(transformZmodemTransferToFileEvent(row));
    }

    for (const row of meaaRows) {
      events.push(transformMissionExecutionAbortAlert(row));
    }

    for (const row of oobRows) {
      events.push(transformOutOfBandAbortAlert(row));
    }

    for (const row of gmcaRows) {
      events.push(transformGliderMissedConnectionAlert(row));
    }

    events.sort(compareEvents);

    const bySubstream: Record<string, number> = {};
    for (const ev of events) {
      bySubstream[ev.substream] = (bySubstream[ev.substream] ?? 0) + 1;
    }

    const stagedBatches = await stageEventsNdjson({
      stagingRoot: this.config.stagingRoot,
      streamOrBatch: "bootstrap",
      events,
    });

    const nowIso = this.now().toISOString();
    let outboxEnqueued = 0;

    if (!this.config.dryRun) {
      this.state.transaction(() => {
        for (const batch of stagedBatches) {
          const lines = batch.ndjsonText
            .split("\n")
            .filter((line) => line.length > 0);
          const lineChunks = chunkArray(lines, this.config.batchSize);
          for (let idx = 0; idx < lineChunks.length; idx++) {
            const chunkText = lineChunks[idx].join("\n") + "\n";
            const chunkHash = sha256Hex(chunkText);
            const enq = this.state.enqueueOutbox(
              {
                endpoint: "/stream/slocum",
                contentType: "application/x-ndjson",
                dedupKey: makeDedupKey(
                  `bootstrap:${batch.glider}:${batch.datePartition}:${idx}:${chunkHash}`,
                  this.config.force,
                ),
                payloadText: chunkText,
                glider: batch.glider,
              },
              nowIso,
            );
            if (enq.inserted) outboxEnqueued += 1;
          }
        }

        if (this.config.updateCursors) {
          if (smRows.length > 0) {
            const last = smRows[smRows.length - 1];
            this.state.upsertCursor(
              "surface_movements",
              last.id,
              utcIso(last.gps_date_time) ?? utcIso(last.creation_date_time),
              nowIso,
            );
          }
          if (seRows.length > 0) {
            const last = seRows[seRows.length - 1];
            this.state.upsertCursor(
              "surface_events",
              last.id,
              utcIso(last.surface_date_time) ??
                utcIso(last.time_of_last_update),
              nowIso,
            );
          }
          if (ztRows.length > 0) {
            const last = ztRows[ztRows.length - 1];
            this.state.upsertCursor(
              "zmodem_transfers",
              last.id,
              utcIso(last.last_status_update_date_time) ??
                utcIso(last.start_date_time),
              nowIso,
            );
          }
          if (meaaRows.length > 0) {
            const last = meaaRows[meaaRows.length - 1];
            this.state.upsertCursor(
              "mission_execution_abort_alerts",
              last.id,
              utcIso(last.abort_date_time) ?? utcIso(last.creation_date_time),
              nowIso,
            );
          }
          if (oobRows.length > 0) {
            const last = oobRows[oobRows.length - 1];
            this.state.upsertCursor(
              "out_of_band_abort_alerts",
              last.id,
              utcIso(last.abort_date_time) ?? utcIso(last.creation_date_time),
              nowIso,
            );
          }
          if (gmcaRows.length > 0) {
            const last = gmcaRows[gmcaRows.length - 1];
            this.state.upsertCursor(
              "glider_missed_connection_alerts",
              last.id,
              utcIso(last.creation_date_time),
              nowIso,
            );
          }
        }
      });

      await this.dispatchExtraSinks(events);
    }

    const outboxFlush = await this.runFlushOutbox();

    return {
      command: "bootstrap",
      dryRun: this.config.dryRun,
      updateCursors: this.config.updateCursors,
      counts: {
        surface_movements: smRows.length,
        surface_events: seRows.length,
        zmodem_transfers: ztRows.length,
        mission_execution_abort_alerts: meaaRows.length,
        out_of_band_abort_alerts: oobRows.length,
        glider_missed_connection_alerts: gmcaRows.length,
        totalEvents: events.length,
        bySubstream,
      },
      stagedFiles: stagedBatches.map((b) => b.relativePath),
      outboxEnqueued,
      outboxFlush,
    };
  }

  async runBackfillXba(): Promise<BackfillXbaSummary> {
    const warnings: string[] = [];
    let effectiveGlider = this.config.glider;
    let effectiveSince = this.config.since;
    let effectiveUntil = this.config.until;
    let deploymentResolved: DeploymentWindow | null = null;

    if (this.config.deployment) {
      if (!hasDeploymentWindowProvider(this.source)) {
        warnings.push(
          `--deployment '${this.config.deployment}' specified without a source provider supporting getDeploymentWindow`,
        );
      } else {
        deploymentResolved = await this.source.getDeploymentWindow(
          this.config.deployment,
        );
        if (!deploymentResolved) {
          warnings.push(`Deployment not found: ${this.config.deployment}`);
          const outboxFlush = await this.runFlushOutbox();
          return {
            command: "backfill-xba",
            dryRun: this.config.dryRun,
            deploymentResolved: null,
            scanned: 0,
            processed: 0,
            skippedDedup: 0,
            converted: 0,
            pendingRetry: 0,
            stagedBinaries: [],
            stagedXbas: [],
            outboxEnqueued: 0,
            outboxFlush,
            warnings,
          };
        }

        if (
          effectiveGlider &&
          deploymentResolved.glider &&
          effectiveGlider !== deploymentResolved.glider
        ) {
          warnings.push(
            `--glider '${effectiveGlider}' does not match deployment '${this.config.deployment}' glider '${deploymentResolved.glider}'`,
          );
          const outboxFlush = await this.runFlushOutbox();
          return {
            command: "backfill-xba",
            dryRun: this.config.dryRun,
            deploymentResolved,
            scanned: 0,
            processed: 0,
            skippedDedup: 0,
            converted: 0,
            pendingRetry: 0,
            stagedBinaries: [],
            stagedXbas: [],
            outboxEnqueued: 0,
            outboxFlush,
            warnings,
          };
        }

        effectiveGlider = effectiveGlider ?? deploymentResolved.glider ??
          undefined;
        effectiveSince = pickLaterIso(
          effectiveSince,
          deploymentResolved.start_date_time,
        );
        effectiveUntil = pickEarlierIso(
          effectiveUntil,
          deploymentResolved.end_date_time,
        );
      }
    }

    const scannedFiles = await scanAllFromGlider(this.config.dockserverRoot, {
      glider: effectiveGlider,
      since: effectiveSince,
      until: effectiveUntil,
    });
    const binaries = scannedFiles.filter((f) => f.isBinary);

    const gliderCacCache = new Map<string, string[]>();
    let processed = 0;
    let skippedDedup = 0;
    let converted = 0;
    let pendingRetry = 0;
    let outboxEnqueued = 0;
    const stagedBinaries: string[] = [];
    const stagedXbas: string[] = [];

    for (const bin of binaries) {
      if (
        !this.config.force &&
        this.state.hasProcessedFileHash(bin.glider, bin.filename, bin.sha256)
      ) {
        skippedDedup += 1;
        continue;
      }

      processed += 1;
      const stagedBin = await stageFileCopy({
        stagingRoot: this.config.stagingRoot,
        glider: bin.glider,
        format: bin.format,
        timestampIso: bin.mtimeIso,
        filename: bin.filename,
        sourcePath: bin.sourcePath,
      });
      stagedBinaries.push(stagedBin.relativePath);

      const compressedSibling = await compressedSiblingForUncompressedBinary(
        bin.sourcePath,
        bin.filename,
      );
      if (compressedSibling) {
        if (!this.config.dryRun) {
          this.state.upsertFile(
            {
              glider: bin.glider,
              filename: bin.filename,
              sha256: bin.sha256,
              format: bin.format,
              sourcePath: bin.sourcePath,
              stagedPath: stagedBin.relativePath,
              fileMtime: bin.mtimeIso,
              byteSize: bin.byteSize,
              status: "staged",
            },
            this.now().toISOString(),
          );
        }
        continue;
      }

      const extraCacFiles = await this.getExtraCacsForGlider(
        bin.glider,
        gliderCacCache,
      );
      const conv = await convertBinaryToXba({
        inputPath: bin.sourcePath,
        filename: bin.filename,
        cacheDir: this.config.cacheDir,
        fallbackCacheDir: this.config.fallbackCacheDir,
        extraCacFiles,
        runner: this.converterRunner,
      });

      const nowIso = this.now().toISOString();
      if (conv.ok) {
        converted += 1;
        const stagedXba = await stageBytes({
          stagingRoot: this.config.stagingRoot,
          glider: bin.glider,
          format: "dinkum_ascii",
          timestampIso: bin.mtimeIso,
          filename: conv.xbaFilename,
          content: conv.content,
        });
        stagedXbas.push(stagedXba.relativePath);

        if (!this.config.dryRun) {
          this.state.transaction(() => {
            this.state.supersedeOlderXbaRetries(
              bin.glider,
              bin.filename,
              bin.sha256,
              nowIso,
            );
            this.state.upsertFile(
              {
                glider: bin.glider,
                filename: bin.filename,
                sha256: bin.sha256,
                format: bin.format,
                sourcePath: bin.sourcePath,
                stagedPath: stagedBin.relativePath,
                xbaStagedPath: stagedXba.relativePath,
                fileMtime: bin.mtimeIso,
                byteSize: bin.byteSize,
                status: "converted",
              },
              nowIso,
            );
            if (conv.hasData) {
              const enq = this.state.enqueueOutbox(
                {
                  endpoint: "/slocum/xba",
                  contentType: "text/plain",
                  dedupKey: makeDedupKey(
                    `xba:${bin.glider}:${conv.sha256}`,
                    this.config.force,
                  ),
                  payloadPath: stagedXba.absolutePath,
                  glider: bin.glider,
                },
                nowIso,
              );
              if (enq.inserted) outboxEnqueued += 1;
            }
          });
        }
      } else {
        pendingRetry += 1;
        if (!this.config.dryRun) {
          this.state.transaction(() => {
            this.state.supersedeOlderXbaRetries(
              bin.glider,
              bin.filename,
              bin.sha256,
              nowIso,
            );
            this.state.upsertFile(
              {
                glider: bin.glider,
                filename: bin.filename,
                sha256: bin.sha256,
                format: bin.format,
                sourcePath: bin.sourcePath,
                stagedPath: stagedBin.relativePath,
                fileMtime: bin.mtimeIso,
                byteSize: bin.byteSize,
                status: "xba_pending",
                lastError: conv.error,
              },
              nowIso,
            );
            this.state.enqueueXbaRetry({
              glider: bin.glider,
              filename: bin.filename,
              sha256: bin.sha256,
              sourcePath: bin.sourcePath,
              stagedBinaryPath: stagedBin.absolutePath,
              fileMtime: bin.mtimeIso,
              missingCac: conv.missingCac,
              lastError: conv.error,
              nowIso,
            });
          });
        }
      }
    }

    const outboxFlush = await flushOutbox(this.state, this.rtdSink, {
      dryRun: this.config.dryRun,
      force: this.config.force,
      glider: effectiveGlider,
      nowIso: this.now().toISOString(),
    });

    return {
      command: "backfill-xba",
      dryRun: this.config.dryRun,
      deploymentResolved,
      scanned: binaries.length,
      processed,
      skippedDedup,
      converted,
      pendingRetry,
      stagedBinaries,
      stagedXbas,
      outboxEnqueued,
      outboxFlush,
      warnings,
    };
  }

  runStatus(): StateStatusSummary {
    return this.state.getStatusSummary();
  }

  async run(): Promise<
    | SyncSummary
    | BootstrapSummary
    | BackfillXbaSummary
    | FlushOutboxSummary
    | RetryXbaSummary
    | StateStatusSummary
  > {
    switch (this.config.command) {
      case "sync":
        return await this.runSync();
      case "bootstrap":
        return await this.runBootstrap();
      case "backfill-xba":
        return await this.runBackfillXba();
      case "flush-outbox":
        return await this.runFlushOutbox();
      case "retry-xba":
        return await this.runRetryXba();
      case "status":
        return this.runStatus();
    }
  }
}

export async function runSync(
  config: SyncConfig,
  state: StateStore,
  deps?: EngineDeps,
): Promise<SyncSummary> {
  return await new SyncEngine({ config, state, deps }).runSync();
}

export async function runBootstrap(
  config: SyncConfig,
  state: StateStore,
  deps?: EngineDeps,
): Promise<BootstrapSummary> {
  return await new SyncEngine({ config, state, deps }).runBootstrap();
}

export async function runBackfillXba(
  config: SyncConfig,
  state: StateStore,
  deps?: EngineDeps,
): Promise<BackfillXbaSummary> {
  return await new SyncEngine({ config, state, deps }).runBackfillXba();
}

export async function runFlushOutbox(
  config: SyncConfig,
  state: StateStore,
  deps?: EngineDeps,
): Promise<FlushOutboxSummary> {
  return await new SyncEngine({ config, state, deps }).runFlushOutbox();
}

export async function runRetryXba(
  config: SyncConfig,
  state: StateStore,
  deps?: EngineDeps,
): Promise<RetryXbaSummary> {
  return await new SyncEngine({ config, state, deps }).runRetryXba();
}

export function runStatus(state: StateStore): StateStatusSummary {
  return state.getStatusSummary();
}
