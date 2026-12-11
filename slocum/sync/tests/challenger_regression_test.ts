import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { join, resolve } from "node:path";
import { parseConfig } from "../config.ts";
import { SyncEngine } from "../engine.ts";
import { nmeaToDecimal, parseNmeaCoords, toFiniteNumber } from "../nmea.ts";
import { flushOutbox, RtdSink } from "../sinks/rtd.ts";
import { computeFileSha256 } from "../sources/filesystem.ts";
import { createTsvSource } from "../sources/tsv.ts";
import { StateStore } from "../state.ts";
import { transformSurfaceEvent } from "../transforms.ts";
import type { SurfaceEventRow } from "../types.ts";

const REPO_ROOT = Deno.cwd();
const CLI_PATH = resolve(REPO_ROOT, "slocum/sync/cli.ts");
const WRAPPERS_DIR = resolve(REPO_ROOT, "slocum/sync/wrappers");
const JULY_TSV_DIR = resolve(
  REPO_ROOT,
  "slocum/realtime/database/sl_936_2026-07_v2",
);

async function withTempDir(fn: (dir: string) => Promise<void>): Promise<void> {
  const dir = await Deno.makeTempDir({ prefix: "slocum-challenger-test-" });
  try {
    await fn(dir);
  } finally {
    await Deno.remove(dir, { recursive: true });
  }
}

async function exists(path: string): Promise<boolean> {
  try {
    await Deno.stat(path);
    return true;
  } catch (err) {
    if (err instanceof Deno.errors.NotFound) return false;
    throw err;
  }
}

async function runCli(
  args: string[],
  envOverrides: Record<string, string> = {},
): Promise<{ code: number; stdout: string; stderr: string }> {
  const env = { ...Deno.env.toObject() };
  for (const k of [
    "SLOCUM_DRY_RUN",
    "SLOCUM_STATE_DB",
    "SLOCUM_STAGING_ROOT",
    "SFMC_DOCKSERVER_GLIDERS_DIR",
    "SLOCUM_CAC_CACHE",
    "SLOCUM_CAC_FALLBACK_CACHE",
    "AKVAPLAN_RTD",
    "RTD_API_USER",
    "RTD_API_KEY_CREATE",
    "DATABASE_URL",
    "PGHOST",
    "PGDATABASE",
    "SLOCUM_TSV_DIR",
  ]) {
    delete env[k];
  }
  Object.assign(env, envOverrides);

  const out = await new Deno.Command(Deno.execPath(), {
    args: ["run", "-A", CLI_PATH, ...args],
    cwd: REPO_ROOT,
    env,
    stdout: "piped",
    stderr: "piped",
  }).output();

  const dec = new TextDecoder();
  return {
    code: out.code,
    stdout: dec.decode(out.stdout),
    stderr: dec.decode(out.stderr),
  };
}

function startLocalMockRtd(): {
  baseUrl: string;
  requests: { pathname: string; contentType: string | null; bodyText: string }[];
  setStatus: (code: number | null) => void;
  shutdown: () => Promise<void>;
} {
  let overrideStatus: number | null = null;
  const requests: {
    pathname: string;
    contentType: string | null;
    bodyText: string;
  }[] = [];

  const server = Deno.serve(
    { hostname: "127.0.0.1", port: 0, onListen: () => {} },
    async (req) => {
      const url = new URL(req.url);
      const bodyText = await req.text();
      requests.push({
        pathname: url.pathname,
        contentType: req.headers.get("content-type"),
        bodyText,
      });

      if (overrideStatus !== null) {
        return new Response(`status ${overrideStatus}`, {
          status: overrideStatus,
        });
      }
      if (url.pathname === "/slocum/xba" || url.pathname === "/stream/slocum") {
        return new Response(JSON.stringify({ ok: true }), {
          status: 200,
          headers: { "content-type": "application/json" },
        });
      }
      return new Response("Not Found", { status: 404 });
    },
  );

  return {
    baseUrl: `http://${server.addr.hostname}:${server.addr.port}`,
    requests,
    setStatus: (code: number | null) => {
      overrideStatus = code;
    },
    shutdown: () => server.shutdown(),
  };
}

Deno.test("Probe 1: zmodem_transfers IN_PROGRESS -> COMPLETED transition is not dropped after higher-id transfer completes", async () => {
  const server = startLocalMockRtd();
  try {
    await withTempDir(async (dir) => {
      const tsvDir = join(dir, "tsv");
      const dockserver = join(dir, "dockserver");
      const fromGlider = join(dockserver, "sl_936", "from-glider");
      const primaryCache = join(dir, "cache_primary");
      const fallbackCache = join(dir, "cache_fallback");
      const staging = join(dir, "staging");
      const stateDb = join(dir, "state.db");

      await Deno.mkdir(tsvDir, { recursive: true });
      await Deno.mkdir(fromGlider, { recursive: true });
      await Deno.mkdir(primaryCache, { recursive: true });
      await Deno.mkdir(fallbackCache, { recursive: true });

      await Deno.writeTextFile(
        join(tsvDir, "glider.tsv"),
        "id\tname\tgroup_id\n7\tsl_936\t1\n",
      );
      await Deno.writeTextFile(
        join(tsvDir, "deployment.tsv"),
        "id\tname\tglider_id\tstate\tstart_date_time\tend_date_time\n13\tsl_936-2026-07-03T10:59\t7\tACTIVE\t2026-07-03 10:59:23\t\n",
      );
      await Deno.writeTextFile(
        join(tsvDir, "connections.tsv"),
        "id\tactive\tstart_date_time\tend_date_time\tlog_file_path\ttype\tdock_server_port_id\tdeployment_id\n2123\tf\t2026-07-06 09:59:00\t2026-07-06 10:10:00\tsl_936_20260706T095900_net.log\tSOCKET\t1\t13\n",
      );

      // Sync 1: id=10 is IN_PROGRESS at 10:00, id=11 is COMPLETED at 10:00
      await Deno.writeTextFile(
        join(tsvDir, "zmodem_transfers.tsv"),
        [
          "id\ttransfer_type\ttransfer_status\tdock_server_connection_id\tstart_date_time\tlast_status_update_date_time\tfile_name\tnum_bytes_transferred",
          "10\tDOWNLOAD\tIN_PROGRESS\t2123\t2026-07-06 09:59:10\t2026-07-06 10:00:00\t08000000.scd\t200",
          "11\tDOWNLOAD\tCOMPLETED\t2123\t2026-07-06 09:59:20\t2026-07-06 10:00:00\t08010000.scd\t700",
        ].join("\n") + "\n",
      );

      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08010000.scd"),
        join(fromGlider, "08010000.scd"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/d7589a31.cac"),
        join(fallbackCache, "d7589a31.cac"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
        join(fallbackCache, "6900778d.cac"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/d7589a31.cac"),
        join(fallbackCache, "d7589a31.cac"),
      );

      const commonArgs = [
        "sync",
        "--json",
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--dockserver-root",
        dockserver,
        "--cache-dir",
        primaryCache,
        "--fallback-cache-dir",
        fallbackCache,
        "--tsv-dir",
        tsvDir,
        "--rtd-url",
        server.baseUrl,
        "--rtd-user",
        "u",
        "--rtd-password",
        "p",
      ];

      const res1 = await runCli(commonArgs);
      assert.equal(res1.code, 0, res1.stderr);
      const s1 = JSON.parse(res1.stdout);
      assert.equal(s1.streams.zmodem_transfers.rowsRead, 1);
      assert.equal(
        server.requests.filter((r) => r.pathname === "/slocum/xba").length,
        1,
      );

      // Sync 2: id=10 completes at 10:05 and 08000000.scd appears on disk
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
        join(fromGlider, "08000000.scd"),
      );
      await Deno.writeTextFile(
        join(tsvDir, "zmodem_transfers.tsv"),
        [
          "id\ttransfer_type\ttransfer_status\tdock_server_connection_id\tstart_date_time\tlast_status_update_date_time\tfile_name\tnum_bytes_transferred",
          "10\tDOWNLOAD\tCOMPLETED\t2123\t2026-07-06 09:59:10\t2026-07-06 10:05:00\t08000000.scd\t703",
          "11\tDOWNLOAD\tCOMPLETED\t2123\t2026-07-06 09:59:20\t2026-07-06 10:00:00\t08010000.scd\t700",
        ].join("\n") + "\n",
      );

      const res2 = await runCli(commonArgs);
      assert.equal(res2.code, 0, res2.stderr);
      const s2 = JSON.parse(res2.stdout);
      assert.equal(s2.streams.zmodem_transfers.rowsRead, 1);
      assert.equal(s2.streams.zmodem_transfers.eventsEmitted, 1);
      assert.equal(
        server.requests.filter((r) => r.pathname === "/slocum/xba").length,
        2,
      );

      const db = new DatabaseSync(stateDb, { readOnly: true });
      try {
        const cur = db
          .prepare("SELECT last_id, last_ts FROM cursors WHERE stream = 'zmodem_transfers'")
          .get() as { last_id: number; last_ts: string };
        assert.equal(cur.last_id, 10);
        assert.equal(cur.last_ts, "2026-07-06T10:05:00.000Z");

        const files = db
          .prepare("SELECT filename, zmodem_transfer_id, status FROM files ORDER BY id ASC")
          .all() as { filename: string; zmodem_transfer_id: number; status: string }[];
        assert.deepEqual(
          files.map((f) => [f.filename, f.zmodem_transfer_id, f.status]),
          [
            ["08010000.scd", 11, "converted"],
            ["08000000.scd", 10, "converted"],
          ],
        );
      } finally {
        db.close();
      }
    });
  } finally {
    await server.shutdown();
  }
});

Deno.test("Probe 2: (glider, filename, sha256) overwrite on same UTC day supersedes xba_retry and guards retry-xba against stale hash conversion", async () => {
  const server = startLocalMockRtd();
  try {
    await withTempDir(async (dir) => {
      const dockserver = join(dir, "dockserver");
      const fromGlider = join(dockserver, "sl_936", "from-glider");
      const primaryCache = join(dir, "cache_primary");
      const fallbackCache = join(dir, "cache_fallback");
      const staging = join(dir, "staging");
      const stateDb = join(dir, "state.db");
      await Deno.mkdir(fromGlider, { recursive: true });
      await Deno.mkdir(primaryCache, { recursive: true });
      await Deno.mkdir(fallbackCache, { recursive: true });

      const targetScd = join(fromGlider, "08000000.scd");
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
        targetScd,
      );
      const t1 = new Date("2026-07-10T10:00:00.000Z");
      await Deno.utime(targetScd, t1, t1);
      const hashA = await computeFileSha256(targetScd);

      const commonFlags = [
        "--skip-postgres",
        "--json",
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--dockserver-root",
        dockserver,
        "--cache-dir",
        primaryCache,
        "--fallback-cache-dir",
        fallbackCache,
        "--rtd-url",
        server.baseUrl,
      ];

      // 1. Sync with missing 6900778d.cac -> hash A queued in xba_retry
      const r1 = await runCli(["sync", ...commonFlags]);
      assert.equal(r1.code, 0, r1.stderr);
      assert.equal(JSON.parse(r1.stdout).fromGlider.xbaPending, 1);

      // 2. Overwrite 08000000.scd on the SAME UTC day with 08010000.scd bytes (hash B, needs d7589a31.cac)
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08010000.scd"),
        targetScd,
      );
      const t2 = new Date("2026-07-10T10:05:00.000Z");
      await Deno.utime(targetScd, t2, t2);
      const hashB = await computeFileSha256(targetScd);
      assert.notEqual(hashA, hashB);

      // Provide BOTH caches now
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/d7589a31.cac"),
        join(fallbackCache, "d7589a31.cac"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
        join(fallbackCache, "6900778d.cac"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/d7589a31.cac"),
        join(fallbackCache, "d7589a31.cac"),
      );

      // 3. Sync processes hash B, marks hash A superseded, and retry-xba does NOT convert hash B under hash A
      const r2 = await runCli(["sync", ...commonFlags]);
      assert.equal(r2.code, 0, r2.stderr);
      const s2 = JSON.parse(r2.stdout);
      assert.equal(s2.fromGlider.xbaConverted, 1);
      assert.equal(s2.retryXba.retried, 0);

      const r3 = await runCli(["retry-xba", "--force", ...commonFlags]);
      assert.equal(r3.code, 0, r3.stderr);
      const s3 = JSON.parse(r3.stdout);
      assert.equal(s3.checked, 0);
      assert.equal(s3.resolved, 0);

      const db = new DatabaseSync(stateDb, { readOnly: true });
      try {
        const retryRows = db
          .prepare("SELECT sha256, status FROM xba_retry ORDER BY id ASC")
          .all() as { sha256: string; status: string }[];
        assert.deepEqual(
          retryRows.map((r) => ({ sha256: r.sha256, status: r.status })),
          [{ sha256: hashA, status: "superseded" }],
        );

        const xbaOutbox = db
          .prepare("SELECT dedup_key, status FROM outbox WHERE endpoint = '/slocum/xba'")
          .all() as { dedup_key: string; status: string }[];
        assert.equal(xbaOutbox.length, 1);
        assert.equal(xbaOutbox[0].status, "delivered");
        assert.ok(
          xbaOutbox[0].dedup_key.startsWith("xba:sl_936:"),
          `Expected XBA content dedup_key, got ${xbaOutbox[0].dedup_key}`,
        );
      } finally {
        db.close();
      }
    });

    // Race check: staged_binary_path overwritten on disk BEFORE sync updates files/xba_retry
    await withTempDir(async (dir) => {
      const dockserver = join(dir, "dockserver");
      const fromGlider = join(dockserver, "sl_936", "from-glider");
      const primaryCache = join(dir, "cache_primary");
      const fallbackCache = join(dir, "cache_fallback");
      const staging = join(dir, "staging");
      const stateDb = join(dir, "state.db");
      await Deno.mkdir(fromGlider, { recursive: true });
      await Deno.mkdir(primaryCache, { recursive: true });
      await Deno.mkdir(fallbackCache, { recursive: true });

      const targetScd = join(fromGlider, "08000000.scd");
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
        targetScd,
      );
      const t1 = new Date("2026-07-10T10:00:00.000Z");
      await Deno.utime(targetScd, t1, t1);

      const commonFlags = [
        "--skip-postgres",
        "--json",
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--dockserver-root",
        dockserver,
        "--cache-dir",
        primaryCache,
        "--fallback-cache-dir",
        fallbackCache,
        "--rtd-url",
        server.baseUrl,
      ];

      const r1 = await runCli(["sync", ...commonFlags]);
      assert.equal(r1.code, 0, r1.stderr);

      // Simulate staged binary overwritten on disk by hash B (e.g. concurrent backfill-xba --dry-run)
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08010000.scd"),
        join(staging, "sl_936/dinkum_cbinary/2026/07/10/08000000.scd"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
        join(fallbackCache, "6900778d.cac"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/d7589a31.cac"),
        join(fallbackCache, "d7589a31.cac"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/d7589a31.cac"),
        join(fallbackCache, "d7589a31.cac"),
      );

      const retryRes = await runCli(["retry-xba", ...commonFlags]);
      assert.equal(retryRes.code, 0, retryRes.stderr);
      const retrySummary = JSON.parse(retryRes.stdout);
      assert.equal(retrySummary.resolved, 0);
      assert.equal(retrySummary.permanentError, 1);
    });
  } finally {
    await server.shutdown();
  }
});

Deno.test("Probe 3: backfill-xba boundary filters (--deployment, --since, --until, --glider, --force, --dry-run) with 08000000.scd/.tcd", async () => {
  const server = startLocalMockRtd();
  try {
    await withTempDir(async (dir) => {
      const dockserver = join(dir, "dockserver");
      const sl936From = join(dockserver, "sl_936", "from-glider");
      const sl999From = join(dockserver, "sl_999", "from-glider");
      const primaryCache = join(dir, "cache_primary");
      const fallbackCache = join(dir, "cache_fallback");
      const staging = join(dir, "staging");
      const stateDb = join(dir, "state.db");
      const tsvDir = join(dir, "tsv");

      await Deno.mkdir(sl936From, { recursive: true });
      await Deno.mkdir(sl999From, { recursive: true });
      await Deno.mkdir(primaryCache, { recursive: true });
      await Deno.mkdir(fallbackCache, { recursive: true });
      await Deno.mkdir(tsvDir, { recursive: true });

      await Deno.writeTextFile(
        join(tsvDir, "glider.tsv"),
        "id\tname\tgroup_id\n7\tsl_936\t1\n8\tsl_999\t1\n",
      );
      await Deno.writeTextFile(
        join(tsvDir, "deployment.tsv"),
        [
          "id\tname\tglider_id\tstate\tstart_date_time\tend_date_time",
          "13\tsl_936-2026-07-03T10:59\t7\tACTIVE\t2026-07-03 10:59:23\t2026-07-20 00:00:00",
        ].join("\n") + "\n",
      );

      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
        join(fallbackCache, "6900778d.cac"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/d7589a31.cac"),
        join(fallbackCache, "d7589a31.cac"),
      );

      // Copy 08000000.scd (before window), 08000000.tcd (at window start), 08010000.scd (after window), plus sl_999 file
      const fBefore = join(sl936From, "07990000.scd");
      const fScdIn = join(sl936From, "08000000.scd");
      const fTcdIn = join(sl936From, "08000000.tcd");
      const fAfter = join(sl936From, "08020000.scd");
      const fOtherGlider = join(sl999From, "08000000.scd");

      await Deno.copyFile(resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"), fBefore);
      await Deno.copyFile(resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"), fScdIn);
      await Deno.copyFile(resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.tcd"), fTcdIn);
      await Deno.copyFile(resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"), fAfter);
      await Deno.copyFile(resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"), fOtherGlider);

      await Deno.utime(fBefore, new Date("2026-07-03T10:59:22.000Z"), new Date("2026-07-03T10:59:22.000Z"));
      await Deno.utime(fScdIn, new Date("2026-07-10T12:00:00.000Z"), new Date("2026-07-10T12:00:00.000Z"));
      await Deno.utime(fTcdIn, new Date("2026-07-15T12:00:00.000Z"), new Date("2026-07-15T12:00:00.000Z"));
      await Deno.utime(fAfter, new Date("2026-07-20T00:00:01.000Z"), new Date("2026-07-20T00:00:01.000Z"));
      await Deno.utime(fOtherGlider, new Date("2026-07-10T12:00:00.000Z"), new Date("2026-07-10T12:00:00.000Z"));

      const baseFlags = [
        "--json",
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--dockserver-root",
        dockserver,
        "--cache-dir",
        primaryCache,
        "--fallback-cache-dir",
        fallbackCache,
        "--tsv-dir",
        tsvDir,
        "--rtd-url",
        server.baseUrl,
      ];

      // 1. --deployment + --dry-run selects only sl_936 files within [2026-07-03T10:59:23, 2026-07-20T00:00:00]
      const dryDep = await runCli([
        "backfill-xba",
        "--dry-run",
        "--deployment",
        "sl_936-2026-07-03T10:59",
        ...baseFlags,
      ]);
      assert.equal(dryDep.code, 0, dryDep.stderr);
      const drySummary = JSON.parse(dryDep.stdout);
      assert.equal(drySummary.scanned, 2);
      assert.equal(drySummary.converted, 2);
      assert.deepEqual(drySummary.stagedXbas.sort(), [
        "sl_936/dinkum_ascii/2026/07/10/08000000.sba",
        "sl_936/dinkum_ascii/2026/07/15/08000000.tba",
      ]);
      assert.equal(server.requests.length, 0);
      assert.equal(await exists(stateDb), false);

      // 2. --since + --until exact inclusive boundary selects only 08000000.tcd
      const liveNarrow = await runCli([
        "backfill-xba",
        "--glider",
        "sl_936",
        "--since",
        "2026-07-15T12:00:00.000Z",
        "--until",
        "2026-07-15T12:00:00.000Z",
        ...baseFlags,
      ]);
      assert.equal(liveNarrow.code, 0, liveNarrow.stderr);
      const narrowSummary = JSON.parse(liveNarrow.stdout);
      assert.equal(narrowSummary.scanned, 1);
      assert.equal(narrowSummary.converted, 1);
      assert.equal(narrowSummary.outboxFlush.delivered, 1);

      // 3. Repeat without --force skips dedup; with --force reprocesses and posts again
      const repeatNoForce = await runCli([
        "backfill-xba",
        "--glider",
        "sl_936",
        "--since",
        "2026-07-15T12:00:00.000Z",
        "--until",
        "2026-07-15T12:00:00.000Z",
        ...baseFlags,
      ]);
      assert.equal(repeatNoForce.code, 0, repeatNoForce.stderr);
      assert.equal(JSON.parse(repeatNoForce.stdout).skippedDedup, 1);
      assert.equal(server.requests.length, 1);

      const repeatForce = await runCli([
        "backfill-xba",
        "--force",
        "--glider",
        "sl_936",
        "--since",
        "2026-07-15T12:00:00.000Z",
        "--until",
        "2026-07-15T12:00:00.000Z",
        ...baseFlags,
      ]);
      assert.equal(repeatForce.code, 0, repeatForce.stderr);
      assert.equal(JSON.parse(repeatForce.stdout).converted, 1);
      assert.equal(server.requests.length, 2);

      // 4. Mismatched --glider + --deployment warns and scans 0
      const mismatch = await runCli([
        "backfill-xba",
        "--glider",
        "sl_999",
        "--deployment",
        "sl_936-2026-07-03T10:59",
        ...baseFlags,
      ]);
      assert.equal(mismatch.code, 0, mismatch.stderr);
      const misSummary = JSON.parse(mismatch.stdout);
      assert.equal(misSummary.scanned, 0);
      assert.ok(misSummary.warnings.length > 0);
    });
  } finally {
    await server.shutdown();
  }
});

Deno.test("Probe 4a: logs/*.log truncation (including 0-byte copytruncate) and inode rotation across consecutive syncs", async () => {
  await withTempDir(async (dir) => {
    const dockserver = join(dir, "dockserver");
    const logsDir = join(dockserver, "sl_936", "logs");
    const staging = join(dir, "staging");
    const stateDb = join(dir, "state.db");
    await Deno.mkdir(logsDir, { recursive: true });

    const logPath = join(logsDir, "sl_936_20260710T100000_net.log");
    await Deno.writeTextFile(logPath, "line1_initial_29_bytes_long!\n");

    const runSync = async () => {
      const cfg = parseConfig([
        "sync",
        "--skip-postgres",
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--dockserver-root",
        dockserver,
        "--rtd-url",
        "http://127.0.0.1:9999",
      ]);
      const st = StateStore.open(stateDb);
      try {
        const eng = new SyncEngine({
          config: cfg,
          state: st,
          deps: {
            fetchImpl: () => Promise.resolve(new Response("ok", { status: 200 })),
          },
        });
        return await eng.runSync();
      } finally {
        st.close();
      }
    };

    // 1. Initial sync reads 29 bytes
    const s1 = await runSync();
    assert.equal(s1.logs.incrementsStaged, 1);

    // 2. Partial truncation (size < byte_offset) resets to 0 and captures new bytes
    await Deno.writeTextFile(logPath, "short_10b\n");
    const s2 = await runSync();
    assert.equal(s2.logs.incrementsStaged, 1);

    // 3. In-place 0-byte truncation (copytruncate, same inode) then regrowth > old offset (10B)
    await Deno.truncate(logPath, 0);
    await runSync();
    const afterTruncateMsg = "NEW_LINE_AFTER_0_BYTE_TRUNCATION\n";
    await Deno.writeTextFile(logPath, afterTruncateMsg);
    const s4 = await runSync();
    assert.equal(s4.logs.incrementsStaged, 1);

    const db = new DatabaseSync(stateDb, { readOnly: true });
    try {
      const outboxRows = db
        .prepare("SELECT payload_text FROM outbox WHERE endpoint = '/stream/slocum' ORDER BY created_at ASC, id ASC")
        .all() as { payload_text: string }[];
      const lastEvent = JSON.parse(outboxRows[outboxRows.length - 1].payload_text.trim());
      assert.equal(lastEvent.payload.byte_offset_start, 0);
      assert.equal(lastEvent.payload.byte_offset_end, afterTruncateMsg.length);
    } finally {
      db.close();
    }

    // 4. Recreation with new inode (unlink + rewrite larger size than prior offset) resets to 0
    await Deno.remove(logPath);
    const rotatedMsg = "ROTATED_NEW_INODE_LARGER_THAN_BEFORE_64_BYTES_0123456789abcdef\n";
    await Deno.writeTextFile(logPath, rotatedMsg);
    const s5 = await runSync();
    assert.equal(s5.logs.incrementsStaged, 1);
  });
});

Deno.test("Probe 4b & 4c: slocum_log_watcher.bash discovers brand new <glider>/logs/new.log and slocum_sync_locked.bash coalesces concurrent invocations", async () => {
  await withTempDir(async (dir) => {
    // 4b: Dynamic new glider directory discovery in slocum_log_watcher.bash
    const watchDir = join(dir, "gliders");
    const mockLocked = join(dir, "mock_sync_locked.bash");
    const watcherEvents = join(dir, "watcher_events.log");
    await Deno.mkdir(join(watchDir, "sl_936", "logs"), { recursive: true });
    await Deno.writeTextFile(
      mockLocked,
      `#!/usr/bin/env bash
printf '%s\n' "$*" >> "${watcherEvents}"
`,
    );
    await Deno.chmod(mockLocked, 0o755);

    const watcher = new Deno.Command("bash", {
      args: [join(WRAPPERS_DIR, "slocum_log_watcher.bash")],
      env: {
        ...Deno.env.toObject(),
        SFMC_DOCKSERVER_GLIDERS_DIR: watchDir,
        SLOCUM_SYNC_LOCKED: mockLocked,
        SLOCUM_ENV_FILE: join(dir, "missing.env"),
      },
      stdout: "piped",
      stderr: "piped",
    }).spawn();

    const stdoutPromise = new Response(watcher.stdout).text();
    const stderrPromise = new Response(watcher.stderr).text();

    try {
      await new Promise((r) => setTimeout(r, 500));
      const newLogs = join(watchDir, "sl_new_999", "logs");
      await Deno.mkdir(newLogs, { recursive: true });
      await new Promise((r) => setTimeout(r, 150));
      await Deno.writeTextFile(join(newLogs, "new.log"), "hello new glider\n");
      await new Promise((r) => setTimeout(r, 500));
    } finally {
      watcher.kill("SIGTERM");
      const status = await watcher.status;
      const [outText, errText] = await Promise.all([stdoutPromise, stderrPromise]);
      assert.equal(
        status.code,
        0,
        `Watcher failed (${status.code}): ${outText}\n${errText}`,
      );
    }

    const calls = (await Deno.readTextFile(watcherEvents)).trim().split("\n");
    assert.ok(
      calls.includes("sync --glider sl_new_999"),
      `Expected sync --glider sl_new_999, got: ${calls.join(", ")}`,
    );

    // 4c: Concurrent invocations of slocum_sync_locked.bash coalesce cleanly under flock
    const mockDeno = join(dir, "mock_deno.sh");
    const mockCli = join(dir, "mock_cli.ts");
    const lockFile = join(dir, "concurrent.lock");
    const concurrencyLog = join(dir, "concurrency.log");
    await Deno.writeTextFile(mockCli, "// dummy\n");
    await Deno.writeTextFile(
      mockDeno,
      `#!/usr/bin/env bash
set -euo pipefail
printf 'start\n' >> "${concurrencyLog}"
sleep 1.2
printf 'end\n' >> "${concurrencyLog}"
`,
    );
    await Deno.chmod(mockDeno, 0o755);

    const lockedEnv = {
      ...Deno.env.toObject(),
      SLOCUM_ENV_FILE: join(dir, "missing.env"),
      SLOCUM_DENO_BIN: mockDeno,
      SLOCUM_SYNC_CLI: mockCli,
      SLOCUM_LOCK_FILE: lockFile,
      SLOCUM_LOCK_WAIT: "1",
    };

    const procs = Array.from({ length: 4 }, () =>
      new Deno.Command(join(WRAPPERS_DIR, "slocum_sync_locked.bash"), {
        args: ["sync"],
        env: lockedEnv,
        stdout: "piped",
        stderr: "piped",
      }).output());
    const results = await Promise.all(procs);
    for (const r of results) {
      assert.equal(r.code, 0, new TextDecoder().decode(r.stderr));
    }
    const lines = (await Deno.readTextFile(concurrencyLog)).trim().split("\n");
    // Only 1 holder runs at a time, and timed-out waiters exit 0 cleanly without overlapping
    assert.equal(lines[0], "start");
    assert.equal(lines[1], "end");
  });
});

Deno.test("Probe 5: Adversarial NMEA boundaries, gps_valid=f, non-ASCII/large logs, HTTP 400/503/connrefused -> dead_letter@20 -> --force", async () => {
  // NMEA negative hemispheres, -0, 59.9999 vs 60.0, whitespace-only rejection
  assert.equal(nmeaToDecimal(-6938.581), -69.643017);
  assert.equal(nmeaToDecimal(-1856.816), -18.946933);
  assert.equal(Object.is(nmeaToDecimal(-0), 0), true);
  assert.equal(nmeaToDecimal(6959.9999), 69.999998);
  assert.equal(nmeaToDecimal(6960.0), null);
  assert.equal(nmeaToDecimal(-6960.0), null);
  assert.equal(toFiniteNumber("   "), null);
  assert.equal(parseNmeaCoords("   ", "   "), null);

  const seRow: SurfaceEventRow = {
    id: 42,
    abort: false,
    abort_date_time: null,
    gps_date_time: "2026-07-06 18:23:32.744",
    gps_invalid_reason: "no fix",
    gps_lat: "6938.581",
    gps_lon: "1856.816",
    gps_valid: "f",
    mission_errors: 0,
    mission_oddities: 0,
    mission_warnings: 0,
    next_waypoint_bearing_in_deg: "   ",
    next_waypoint_lat: "   ",
    next_waypoint_lon: "   ",
    next_waypoint_range_inm: null,
    reason: "test",
    segment_errors: 0,
    segment_oddities: 0,
    segment_warnings: 0,
    more_details: null,
    surface_date_time: "2026-07-06 18:27:03.611",
    time_of_last_update: "2026-07-06 18:27:03.611",
    total_errors: 0,
    total_oddities: 0,
    total_warnings: 0,
    dock_server_connection_id: 2122,
    mission_execution_segment_id: null,
    glider_name: "sl_936",
    deployment_name: null,
    log_file_path: null,
  };
  const { surface } = transformSurfaceEvent(seRow);
  assert.equal(surface.payload.gps_valid, false);
  assert.equal(surface.lon, undefined);
  assert.equal(surface.lat, undefined);
  assert.equal(surface.payload.next_waypoint, null);
  assert.equal(surface.payload.counts?.mission_errors, 0);

  await withTempDir(async (dir) => {
    // Non-ASCII & large (>1 MB) log + outbox HTTP 400 / 503 / connection refused -> dead_letter at 20 -> --force
    const dockserver = join(dir, "dockserver");
    const logsDir = join(dockserver, "sl_936", "logs");
    const staging = join(dir, "staging");
    const stateDb = join(dir, "state.db");
    await Deno.mkdir(logsDir, { recursive: true });

    const bigLine = "2026-07-10T10:00:00Z temp=4.5°C fjord=Tromsø æøå " + "x".repeat(1024) + "\n";
    await Deno.writeTextFile(
      join(logsDir, "sl_936_20260710T100000_big.log"),
      bigLine.repeat(1100),
    );

    const cfg = parseConfig([
      "sync",
      "--skip-postgres",
      "--state-db",
      stateDb,
      "--staging-root",
      staging,
      "--dockserver-root",
      dockserver,
      "--rtd-url",
      "http://127.0.0.1:9999",
    ]);

    const st = StateStore.open(stateDb);
    try {
      let mode: "400" | "503" | "connrefused" | "200" = "400";
      const fetchMock: typeof fetch = () => {
        if (mode === "400") return Promise.resolve(new Response("Bad Request", { status: 400 }));
        if (mode === "503") return Promise.resolve(new Response("Unavailable", { status: 503 }));
        if (mode === "connrefused") {
          return Promise.reject(new TypeError("error sending request: Connection refused"));
        }
        return Promise.resolve(new Response("ok", { status: 200 }));
      };

      const eng = new SyncEngine({
        config: cfg,
        state: st,
        deps: { fetchImpl: fetchMock },
      });
      const syncRes = await eng.runSync();
      assert.equal(syncRes.logs.incrementsStaged, 1);
      assert.equal(syncRes.outboxFlush.failed, 1);

      const sink = new RtdSink({ rtdUrl: "http://127.0.0.1:9999", fetchImpl: fetchMock });
      for (let attempt = 2; attempt <= 20; attempt++) {
        mode = attempt <= 7 ? "400" : attempt <= 14 ? "503" : "connrefused";
        const fRes = await flushOutbox(st, sink, { force: true, maxAttempts: 20 });
        if (attempt < 20) {
          assert.equal(fRes.deadLettered, 0);
        } else {
          assert.equal(fRes.deadLettered, 1);
        }
      }

      assert.equal(st.getStatusSummary().outbox_by_status.dead_letter, 1);
      assert.equal(
        st.getReadyOutbox({ nowIso: "2099-01-01T00:00:00.000Z" }).length,
        0,
      );

      mode = "200";
      const recover = await flushOutbox(st, sink, { force: true });
      assert.equal(recover.delivered, 1);
      assert.equal(st.getStatusSummary().outbox_by_status.delivered, 1);
    } finally {
      st.close();
    }
  });
});
