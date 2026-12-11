import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { join } from "node:path";
import { computeBackoffIso, SCHEMA_VERSION, StateStore } from "../state.ts";

async function withTempDir(fn: (dir: string) => Promise<void> | void): Promise<void> {
  const dir = await Deno.makeTempDir({ prefix: "slocum-state-test-" });
  try {
    await fn(dir);
  } finally {
    await Deno.remove(dir, { recursive: true });
  }
}

Deno.test("StateStore creates schema, WAL mode, and handles cursors & rollback", async () => {
  await withTempDir((dir) => {
    const dbPath = join(dir, "nested", "state.db");
    const store = StateStore.open(dbPath);
    try {
      const summary = store.getStatusSummary();
      assert.deepEqual(summary.cursors, []);
      assert.deepEqual(summary.files_by_status, {});

      // Upsert cursor and verify COALESCE(last_ts) behavior
      store.upsertCursor("surface_movements", 2700, "2026-07-03T10:54:44.266Z");
      const c1 = store.getCursor("surface_movements");
      assert.ok(c1);
      assert.equal(c1.last_id, 2700);
      assert.equal(c1.last_ts, "2026-07-03T10:54:44.266Z");

      store.upsertCursor("surface_movements", 2705, null);
      const c2 = store.getCursor("surface_movements");
      assert.equal(c2?.last_id, 2705);
      assert.equal(c2?.last_ts, "2026-07-03T10:54:44.266Z");

      // Transaction rollback keeps cursor unchanged on failure
      assert.throws(() => {
        store.transaction(() => {
          store.upsertCursor("surface_movements", 9999, "2026-07-30T00:00:00.000Z");
          store.enqueueOutbox({
            endpoint: "/stream/slocum",
            contentType: "application/x-ndjson",
            dedupKey: "tx-rollback-test",
            payloadText: "{}\n",
          });
          throw new Error("simulated staging failure");
        });
      }, /simulated staging failure/);

      assert.equal(store.getCursor("surface_movements")?.last_id, 2705);
      assert.equal(store.getReadyOutbox({ force: true }).length, 0);
    } finally {
      store.close();
    }

    // Verify schema_migrations & journal_mode directly via node:sqlite
    const raw = new DatabaseSync(dbPath);
    try {
      const mig = raw
        .prepare("SELECT version FROM schema_migrations")
        .get() as { version: number };
      assert.equal(mig.version, SCHEMA_VERSION);
      const jm = raw.prepare("PRAGMA journal_mode").get() as {
        journal_mode: string;
      };
      assert.equal(jm.journal_mode.toLowerCase(), "wal");
    } finally {
      raw.close();
    }
  });
});

Deno.test("StateStore enforces (glider, filename, sha256) dedup and supersedes pending xba_retry on hash change", async () => {
  await withTempDir((dir) => {
    const dbPath = join(dir, "state.db");
    const store = StateStore.open(dbPath);
    try {
      // Initial failed xba conversion recorded as xba_pending + xba_retry
      store.upsertFile({
        glider: "sl_936",
        filename: "00320000.scd",
        sha256: "hash_v1",
        format: "dinkum_cbinary",
        sourcePath: "/dock/sl_936/from-glider/00320000.scd",
        stagedPath: "sl_936/dinkum_cbinary/2026/07/06/00320000.scd",
        fileMtime: "2026-07-06T20:00:00.000Z",
        byteSize: 1000,
        zmodemTransferId: 4800,
        status: "xba_pending",
        lastError: "missing 6900778d.cac",
      });

      assert.equal(store.hasProcessedFileHash("sl_936", "00320000.scd", "hash_v1"), true);
      assert.equal(store.hasProcessedFileHash("sl_936", "00320000.scd", "hash_v2"), false);

      store.enqueueXbaRetry({
        glider: "sl_936",
        filename: "00320000.scd",
        sha256: "hash_v1",
        sourcePath: "/dock/sl_936/from-glider/00320000.scd",
        stagedBinaryPath: "/stage/sl_936/dinkum_cbinary/2026/07/06/00320000.scd",
        fileMtime: "2026-07-06T20:00:00.000Z",
        missingCac: "6900778d.cac",
        lastError: "Can't open cache file 6900778d.cac",
        nowIso: "2026-07-06T20:00:00.000Z",
      });

      const retriesBefore = store.getReadyXbaRetries({ force: true });
      assert.equal(retriesBefore.length, 1);
      assert.equal(retriesBefore[0].sha256, "hash_v1");
      assert.equal(retriesBefore[0].missing_cac, "6900778d.cac");
      assert.equal(retriesBefore[0].attempts, 1);

      // Changed sha256 for same (glider, filename) creates new version & supersedes older pending xba_retry
      store.upsertFile({
        glider: "sl_936",
        filename: "00320000.scd",
        sha256: "hash_v2",
        format: "dinkum_cbinary",
        sourcePath: "/dock/sl_936/from-glider/00320000.scd",
        stagedPath: "sl_936/dinkum_cbinary/2026/07/06/00320000.scd",
        fileMtime: "2026-07-06T20:05:00.000Z",
        byteSize: 1024,
        status: "xba_pending",
        lastError: "missing aabbccdd.cac",
      });
      store.enqueueXbaRetry({
        glider: "sl_936",
        filename: "00320000.scd",
        sha256: "hash_v2",
        sourcePath: "/dock/sl_936/from-glider/00320000.scd",
        stagedBinaryPath: "/stage/sl_936/dinkum_cbinary/2026/07/06/00320000.scd",
        fileMtime: "2026-07-06T20:05:00.000Z",
        missingCac: "aabbccdd.cac",
        lastError: "Can't open cache file aabbccdd.cac",
        nowIso: "2026-07-06T20:05:00.000Z",
      });

      const latest = store.getLatestFile("sl_936", "00320000.scd");
      assert.equal(latest?.sha256, "hash_v2");

      const pendingRetries = store.getReadyXbaRetries({ force: true });
      assert.equal(pendingRetries.length, 1);
      assert.equal(pendingRetries[0].sha256, "hash_v2");

      const summary = store.getStatusSummary();
      assert.equal(summary.xba_retry_by_status.superseded, 1);
      assert.equal(summary.xba_retry_by_status.pending, 1);

      // Resolving v2 updates both xba_retry and files
      store.markXbaRetryResolved(pendingRetries[0].id);
      store.markFileConverted(
        "sl_936",
        "00320000.scd",
        "hash_v2",
        "sl_936/dinkum_ascii/2026/07/06/00320000.sca",
      );
      assert.equal(
        store.getFileByHash("sl_936", "00320000.scd", "hash_v2")?.status,
        "converted",
      );
      assert.equal(store.getReadyXbaRetries({ force: true }).length, 0);

      // Failed status is eligible for re-processing (hasProcessedFileHash returns false)
      store.upsertFile({
        glider: "sl_936",
        filename: "broken.sbd",
        sha256: "hash_err",
        format: "dinkum_binary",
        sourcePath: "/dock/sl_936/from-glider/broken.sbd",
        byteSize: 10,
        status: "failed",
        lastError: "corrupt",
      });
      assert.equal(store.hasProcessedFileHash("sl_936", "broken.sbd", "hash_err"), false);
    } finally {
      store.close();
    }
  });
});

Deno.test("StateStore tracks log_offsets and outbox ULID + dedup_key + exponential backoff", async () => {
  await withTempDir((dir) => {
    const dbPath = join(dir, "state.db");
    const store = StateStore.open(dbPath);
    try {
      // log_offsets upsert & update
      assert.equal(store.getLogOffset("sl_936", "net_0.log"), null);
      store.upsertLogOffset({
        glider: "sl_936",
        filename: "net_0.log",
        inode: "10:1234",
        byteOffset: 512,
        lastSha256: "sha_1",
        stagedPath: "sl_936/logs/2026/07/06/net_0.log",
      });
      const lo = store.getLogOffset("sl_936", "net_0.log");
      assert.equal(lo?.byte_offset, 512);
      assert.equal(lo?.inode, "10:1234");

      store.upsertLogOffset({
        glider: "sl_936",
        filename: "net_0.log",
        inode: "10:1234",
        byteOffset: 1024,
        lastSha256: "sha_2",
        stagedPath: "sl_936/logs/2026/07/06/net_0.log",
      });
      assert.equal(store.getLogOffset("sl_936", "net_0.log")?.byte_offset, 1024);

      // Backoff formula: min(3600, 15 * 2^attempts)
      const t0 = Date.UTC(2026, 6, 6, 12, 0, 0);
      assert.equal(computeBackoffIso(0, t0), new Date(t0 + 15_000).toISOString());
      assert.equal(computeBackoffIso(1, t0), new Date(t0 + 30_000).toISOString());
      assert.equal(computeBackoffIso(2, t0), new Date(t0 + 60_000).toISOString());
      assert.equal(computeBackoffIso(10, t0), new Date(t0 + 3600_000).toISOString());

      // Outbox ULID + dedup_key idempotency
      const first = store.enqueueOutbox(
        {
          endpoint: "/stream/slocum",
          contentType: "application/x-ndjson",
          dedupKey: "stream:surface_movements:2700-2710:abc",
          payloadText: '{"id":"sl_936:surface_movements:2700"}\n',
          glider: "sl_936",
        },
        "2026-07-06T12:00:00.000Z",
      );
      assert.equal(first.inserted, true);
      assert.match(first.id, /^[0-9A-HJKMNP-TV-Z]{26}$/);

      const dup = store.enqueueOutbox(
        {
          endpoint: "/stream/slocum",
          contentType: "application/x-ndjson",
          dedupKey: "stream:surface_movements:2700-2710:abc",
          payloadText: '{"id":"different"}\n',
          glider: "sl_936",
        },
        "2026-07-06T12:00:01.000Z",
      );
      assert.equal(dup.inserted, false);
      assert.equal(dup.id, first.id);

      // Failure schedules backoff into future; force=true still finds it
      store.markOutboxFailed(first.id, 503, "Service Unavailable", 3, t0);
      assert.equal(
        store.getReadyOutbox({ nowIso: new Date(t0 + 5_000).toISOString() }).length,
        0,
      );
      const readyAfterBackoff = store.getReadyOutbox({
        nowIso: new Date(t0 + 16_000).toISOString(),
      });
      assert.equal(readyAfterBackoff.length, 1);
      assert.equal(readyAfterBackoff[0].attempts, 1);
      assert.equal(readyAfterBackoff[0].last_http_status, 503);

      // Reaching maxAttempts moves item to dead_letter (only visible with force=true)
      store.markOutboxFailed(first.id, 500, "err2", 3, t0);
      store.markOutboxFailed(first.id, 500, "err3", 3, t0);
      assert.equal(store.getStatusSummary().outbox_by_status.dead_letter, 1);
      assert.equal(
        store.getReadyOutbox({ nowIso: "2099-01-01T00:00:00.000Z" }).length,
        0,
      );
      assert.equal(store.getReadyOutbox({ force: true }).length, 1);

      store.markOutboxDelivered(first.id, 200, "2026-07-06T12:05:00.000Z");
      assert.equal(store.getStatusSummary().outbox_by_status.delivered, 1);
    } finally {
      store.close();
    }
  });
});

Deno.test("StateStore dryRun=true never creates or mutates persistent state.db", async () => {
  await withTempDir((dir) => {
    const missingDb = join(dir, "nonexistent", "state.db");
    const dryNew = StateStore.open(missingDb, { dryRun: true });
    try {
      dryNew.upsertCursor("surface_movements", 100, "2026-07-01T00:00:00.000Z");
      const out = dryNew.enqueueOutbox({
        endpoint: "/stream/slocum",
        contentType: "application/x-ndjson",
        dedupKey: "k1",
        payloadText: "{}\n",
      });
      assert.equal(out.inserted, false);
      assert.equal(dryNew.getCursor("surface_movements"), null);
    } finally {
      dryNew.close();
    }
    assert.throws(() => Deno.statSync(missingDb), Deno.errors.NotFound);

    // Existing DB opened with dryRun=true allows reads but performs zero persistent writes
    const existingDb = join(dir, "existing.db");
    const seed = StateStore.open(existingDb);
    let seededOutboxId = "";
    try {
      seed.upsertCursor("surface_movements", 2700, "2026-07-03T10:54:44.266Z");
      seed.upsertFile({
        glider: "sl_936",
        filename: "08000000.scd",
        sha256: "abc",
        format: "dinkum_cbinary",
        sourcePath: "/src/08000000.scd",
        byteSize: 703,
        status: "converted",
      });
      seededOutboxId = seed.enqueueOutbox({
        endpoint: "/stream/slocum",
        contentType: "application/x-ndjson",
        dedupKey: "seeded-item",
        payloadText: "{}\n",
        glider: "sl_936",
      }).id;
    } finally {
      seed.close();
    }

    const dryExisting = StateStore.open(existingDb, { dryRun: true });
    try {
      assert.equal(dryExisting.getCursor("surface_movements")?.last_id, 2700);
      assert.equal(
        dryExisting.hasProcessedFileHash("sl_936", "08000000.scd", "abc"),
        true,
      );
      assert.equal(dryExisting.getReadyOutbox({ force: true }).length, 1);

      // Attempt mutations in dryRun mode
      dryExisting.transaction(() => {
        dryExisting.upsertCursor("surface_movements", 9999, "2026-07-31T00:00:00.000Z");
        dryExisting.upsertFile({
          glider: "sl_936",
          filename: "new.scd",
          sha256: "xyz",
          format: "dinkum_cbinary",
          sourcePath: "/src/new.scd",
          byteSize: 10,
          status: "staged",
        });
        dryExisting.upsertLogOffset({
          glider: "sl_936",
          filename: "x.log",
          inode: "1:1",
          byteOffset: 50,
          lastSha256: "l",
          stagedPath: "p",
        });
        dryExisting.markOutboxDelivered(seededOutboxId, 200);
        dryExisting.enqueueXbaRetry({
          glider: "sl_936",
          filename: "new.scd",
          sha256: "xyz",
          sourcePath: "/src/new.scd",
          stagedBinaryPath: "/stage/new.scd",
          fileMtime: "2026-07-31T00:00:00.000Z",
          missingCac: "11111111.cac",
          lastError: "missing",
        });
      });
    } finally {
      dryExisting.close();
    }

    // Re-open writable and verify nothing changed
    const verify = StateStore.open(existingDb);
    try {
      assert.equal(verify.getCursor("surface_movements")?.last_id, 2700);
      assert.equal(verify.getLatestFile("sl_936", "new.scd"), null);
      assert.equal(verify.getLogOffset("sl_936", "x.log"), null);
      assert.equal(verify.getReadyXbaRetries({ force: true }).length, 0);
      const summary = verify.getStatusSummary();
      assert.equal(summary.outbox_by_status.pending, 1);
      assert.equal(summary.outbox_by_status.delivered ?? 0, 0);
    } finally {
      verify.close();
    }
  });
});
