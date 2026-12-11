#!/usr/bin/env -S deno run -A
import {
  ConfigError,
  formatCliHelp,
  parseConfig,
  redactUrlCredentials,
} from "./config.ts";
import {
  type BackfillXbaSummary,
  type BootstrapSummary,
  type RetryXbaSummary,
  SyncEngine,
  type SyncSummary,
} from "./engine.ts";
import { type FlushOutboxSummary, sanitizeRtdError } from "./sinks/rtd.ts";
import { createPostgresSource } from "./sources/postgres.ts";
import { createTsvSource } from "./sources/tsv.ts";
import { StateStore } from "./state.ts";
import type { SourceProvider, StateStatusSummary, SyncConfig } from "./types.ts";

function buildSourceProvider(config: SyncConfig): SourceProvider | null {
  if (config.skipPostgres) {
    return null;
  }
  if (config.tsvDir) {
    return createTsvSource(config.tsvDir);
  }
  if (config.pgUrl) {
    return createPostgresSource(config.pgUrl);
  }
  return null;
}

function formatHumanSummary(
  result:
    | SyncSummary
    | BootstrapSummary
    | BackfillXbaSummary
    | FlushOutboxSummary
    | RetryXbaSummary
    | StateStatusSummary,
): string {
  if ("cursors" in result) {
    return JSON.stringify(result, null, 2);
  }

  if (!("command" in result)) {
    return [
      `flush-outbox: attempted=${result.attempted} delivered=${result.delivered} failed=${result.failed} dead_letter=${result.deadLettered}`,
      result.skippedDryRun
        ? `dry-run: pending_ready=${result.pendingReady}`
        : "",
    ]
      .filter(Boolean)
      .join(" | ");
  }

  switch (result.command) {
    case "sync": {
      const totalStreamEvents = Object.values(result.streams).reduce(
        (acc, s) => acc + s.eventsEmitted,
        0,
      );
      return [
        `sync (dryRun=${result.dryRun}, postgresSkipped=${result.postgresSkipped})`,
        `streamEvents=${totalStreamEvents}`,
        `fromGlider(bin=${result.fromGlider.binariesProcessed}, dedupSkipped=${result.fromGlider.binariesSkippedDedup}, xbaOk=${result.fromGlider.xbaConverted}, xbaPending=${result.fromGlider.xbaPending}, cac=${result.fromGlider.cacStaged})`,
        `logs(scanned=${result.logs.filesScanned}, increments=${result.logs.incrementsStaged})`,
        `retryXba(retried=${result.retryXba.retried}, resolved=${result.retryXba.resolved})`,
        `outbox(delivered=${result.outboxFlush.delivered}, failed=${result.outboxFlush.failed})`,
      ].join(" | ");
    }
    case "bootstrap":
      return [
        `bootstrap (dryRun=${result.dryRun}, updateCursors=${result.updateCursors})`,
        `events=${result.counts.totalEvents}`,
        `stagedFiles=${result.stagedFiles.length}`,
        `outboxEnqueued=${result.outboxEnqueued}`,
        `outboxDelivered=${result.outboxFlush.delivered}`,
        `outboxFailed=${result.outboxFlush.failed}`,
      ].join(" | ");
    case "backfill-xba":
      return [
        `backfill-xba (dryRun=${result.dryRun})`,
        `scanned=${result.scanned}`,
        `processed=${result.processed}`,
        `skippedDedup=${result.skippedDedup}`,
        `converted=${result.converted}`,
        `pendingRetry=${result.pendingRetry}`,
        `outboxDelivered=${result.outboxFlush.delivered}`,
        `outboxFailed=${result.outboxFlush.failed}`,
      ].join(" | ");
    case "retry-xba":
      return [
        `retry-xba (dryRun=${result.dryRun})`,
        `checked=${result.checked}`,
        `retried=${result.retried}`,
        `resolved=${result.resolved}`,
        `stillPending=${result.stillPending}`,
        `superseded=${result.superseded}`,
        `permanentError=${result.permanentError}`,
      ].join(" | ");
  }
}

function redactErrorText(
  err: unknown,
  config?: SyncConfig,
): string {
  let msg = err instanceof Error ? err.message : String(err);
  msg = redactUrlCredentials(msg);
  if (config) {
    msg = sanitizeRtdError(msg, config.rtdPassword, config.rtdUser);
    if (config.pgUrl) {
      msg = msg.split(config.pgUrl).join(redactUrlCredentials(config.pgUrl));
    }
  }
  return msg;
}

async function main(): Promise<void> {
  let config: SyncConfig | undefined;
  try {
    config = parseConfig(Deno.args, Deno.env.toObject());
  } catch (err) {
    const label = err instanceof ConfigError ? "Configuration error" : "Error";
    console.error(`${label}: ${redactErrorText(err)}`);
    Deno.exit(2);
  }

  if (config.help) {
    console.log(formatCliHelp());
    return;
  }

  const readOnlyState = config.dryRun || config.command === "status";
  let state: StateStore | null = null;
  let source: SourceProvider | null = null;

  try {
    state = StateStore.open(config.stateDbPath, { dryRun: readOnlyState });
    source = buildSourceProvider(config);

    if (config.command === "bootstrap" && !source) {
      throw new ConfigError(
        "bootstrap requires --pg-url (or DATABASE_URL / PGHOST) or --tsv-dir",
      );
    }

    const engine = new SyncEngine({
      config,
      state,
      deps: { sourceProvider: source },
    });
    const result = await engine.run();

    if (config.json || config.command === "status") {
      console.log(JSON.stringify(result, null, 2));
    } else {
      console.log(formatHumanSummary(result));
    }
  } catch (err) {
    console.error(`Error: ${redactErrorText(err, config)}`);
    Deno.exit(1);
  } finally {
    if (source?.close) {
      await source.close().catch(() => {});
    }
    if (state) {
      try {
        state.close();
      } catch {
        // Ignore close failure during teardown
      }
    }
  }
}

if (import.meta.main) {
  await main();
}
