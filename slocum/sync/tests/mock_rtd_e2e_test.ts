import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { join, resolve } from "node:path";
import { createDefaultSinkRouter } from "../sinks/router.ts";
import type { EventSink, GpsRtdEvent, RtdEvent, Substream } from "../types.ts";

const REPO_ROOT = Deno.cwd();
const CLI_PATH = resolve(REPO_ROOT, "slocum/sync/cli.ts");
const JULY_TSV_DIR = resolve(
  REPO_ROOT,
  "slocum/realtime/database/sl_936_2026-07_v2",
);
const TEST_USER = "glider_test_user";
const TEST_PASS = "super_secret_rtd_pass_999";
const EXPECTED_AUTH = `Basic ${btoa(`${TEST_USER}:${TEST_PASS}`)}`;

interface RecordedRequest {
  method: string;
  pathname: string;
  contentType: string | null;
  authorization: string | null;
  bodyText: string;
}

class MockRtdServer {
  readonly requests: RecordedRequest[] = [];
  nextStatus: number | null = null;
  private server: Deno.HttpServer<Deno.NetAddr>;
  readonly baseUrl: string;

  private constructor(
    server: Deno.HttpServer<Deno.NetAddr>,
    baseUrl: string,
  ) {
    this.server = server;
    this.baseUrl = baseUrl;
  }

  static start(): MockRtdServer {
    let instance!: MockRtdServer;
    const server = Deno.serve(
      { hostname: "127.0.0.1", port: 0, onListen: () => {} },
      async (req) => {
        const url = new URL(req.url);
        const bodyText = await req.text();
        const auth = req.headers.get("authorization");
        const contentType = req.headers.get("content-type");

        instance.requests.push({
          method: req.method,
          pathname: url.pathname,
          contentType,
          authorization: auth,
          bodyText,
        });

        if (auth !== EXPECTED_AUTH) {
          return new Response("Unauthorized", { status: 401 });
        }

        if (instance.nextStatus !== null) {
          return new Response(
            `Simulated outage containing secret=${TEST_PASS}`,
            { status: instance.nextStatus },
          );
        }

        if (url.pathname === "/slocum/xba") {
          return new Response(JSON.stringify({ ok: true }), {
            status: 200,
            headers: { "content-type": "application/json" },
          });
        }

        if (url.pathname === "/stream/slocum") {
          const lines = bodyText.trim().split("\n").filter((l) => l.length > 0);
          if (lines.length === 0 || lines.length > 2000) {
            return new Response("Invalid record count", { status: 400 });
          }
          for (const line of lines) {
            let rec: Record<string, unknown>;
            try {
              rec = JSON.parse(line);
            } catch {
              return new Response("Invalid JSON", { status: 400 });
            }
            if (
              typeof rec.platform !== "string" ||
              !rec.platform ||
              typeof rec.time !== "string" ||
              !rec.time ||
              typeof rec.payload !== "object" ||
              rec.payload === null ||
              Array.isArray(rec.payload) ||
              "id" in rec ||
              "geometry" in rec ||
              (rec.lon !== undefined &&
                (typeof rec.lon !== "number" || !Number.isFinite(rec.lon))) ||
              (rec.lat !== undefined &&
                (typeof rec.lat !== "number" || !Number.isFinite(rec.lat)))
            ) {
              return new Response(`Invalid RTD message envelope: ${line}`, {
                status: 400,
              });
            }
          }
          return new Response(
            JSON.stringify({
              stream: "slocum",
              inserted: lines.length,
              duplicates: 0,
              total: lines.length,
            }),
            {
              status: 201,
              headers: { "content-type": "application/json" },
            },
          );
        }

        return new Response("Not Found", { status: 404 });
      },
    );

    const addr = server.addr;
    const baseUrl = `http://${addr.hostname}:${addr.port}`;
    instance = new MockRtdServer(server, baseUrl);
    return instance;
  }

  clear(): void {
    this.requests.length = 0;
  }

  async shutdown(): Promise<void> {
    await this.server.shutdown();
  }
}

async function withTempDir(fn: (dir: string) => Promise<void>): Promise<void> {
  const dir = await Deno.makeTempDir({ prefix: "slocum-e2e-test-" });
  try {
    await fn(dir);
  } finally {
    await Deno.remove(dir, { recursive: true });
  }
}

async function runCli(
  args: string[],
  envOverrides: Record<string, string> = {},
): Promise<{ code: number; stdout: string; stderr: string }> {
  const env = { ...Deno.env.toObject() };
  // Isolate from any ambient host env vars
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

async function decompressScdToSbd(srcScd: string, destSbd: string): Promise<void> {
  const res = await new Deno.Command("compexp", {
    args: ["x", srcScd, destSbd],
    stdout: "piped",
    stderr: "piped",
  }).output();
  assert.equal(
    res.code,
    0,
    `compexp failed: ${new TextDecoder().decode(res.stderr)}`,
  );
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

Deno.test("E2E sync via CLI subprocess: TSV + binaries + logs + mock RTD + sha256 dedup", async () => {
  const server = MockRtdServer.start();
  try {
    await withTempDir(async (dir) => {
      const tsvDir = join(dir, "tsv");
      const dockserver = join(dir, "dockserver");
      const fromGlider = join(dockserver, "sl_936", "from-glider");
      const logsDir = join(dockserver, "sl_936", "logs");
      const primaryCache = join(dir, "cache_primary");
      const fallbackCache = join(dir, "cache_fallback");
      const staging = join(dir, "staging");
      const stateDb = join(dir, "state.db");

      await Deno.mkdir(tsvDir, { recursive: true });
      await Deno.mkdir(fromGlider, { recursive: true });
      await Deno.mkdir(logsDir, { recursive: true });
      await Deno.mkdir(primaryCache, { recursive: true });
      await Deno.mkdir(fallbackCache, { recursive: true });
      await Deno.mkdir(staging, { recursive: true });

      // Copy lookup + subset/full TSVs plus synthetic alert TSVs
      for (const name of [
        "glider.tsv",
        "deployment.tsv",
        "connections.tsv",
        "missions.tsv",
        "mission_segments.tsv",
        "surface_movements.tsv",
        "surface_events.tsv",
        "zmodem_transfers.tsv",
      ]) {
        await Deno.copyFile(join(JULY_TSV_DIR, name), join(tsvDir, name));
      }
      await Deno.writeTextFile(
        join(tsvDir, "glider_missed_connection_alerts.tsv"),
        "id\tacknowledged\tacknowledgement_date_time\tcreation_date_time\ttype\tacknowledged_by_username\tprior_dock_server_connection_id\n501\tf\t\t2026-07-20 12:00:00\tMISSED_CONNECTION\t\t2114\n",
      );

      // Copy real compressed (.scd, .tcd), uncompressed (.sbd), and .cac fixtures
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
        join(fromGlider, "08000000.scd"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.tcd"),
        join(fromGlider, "08000000.tcd"),
      );
      await decompressScdToSbd(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08010000.scd"),
        join(fromGlider, "08010000.sbd"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
        join(fallbackCache, "6900778d.cac"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/d7589a31.cac"),
        join(fallbackCache, "d7589a31.cac"),
      );

      // Create a dockserver session log
      const logName = "sl_936_20260706T120000_network_net_0.log";
      const logPath = join(logsDir, logName);
      await Deno.writeTextFile(logPath, "2026-07-06T12:00:00Z connect ok\n");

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
        TEST_USER,
        "--rtd-password",
        TEST_PASS,
      ];

      // 1. First sync
      const res1 = await runCli(commonArgs);
      assert.equal(res1.code, 0, `CLI sync 1 failed: ${res1.stderr}`);
      assert.equal(res1.stdout.includes(TEST_PASS), false);
      assert.equal(res1.stderr.includes(TEST_PASS), false);

      const summary1 = JSON.parse(res1.stdout);
      assert.equal(summary1.streams.surface_movements.rowsRead, 290);
      assert.equal(summary1.streams.surface_movements.eventsEmitted, 287);
      assert.equal(summary1.streams.surface_events.rowsRead, 144);
      assert.equal(summary1.streams.surface_events.eventsEmitted, 147); // 144 surface + 3 aborts
      assert.equal(summary1.streams.zmodem_transfers.rowsRead, 371 - 84); // 287 DOWNLOAD+COMPLETED
      assert.equal(summary1.streams.glider_missed_connection_alerts.eventsEmitted, 1);
      assert.equal(summary1.fromGlider.binariesProcessed, 3);
      assert.equal(summary1.fromGlider.xbaConverted, 3);
      assert.equal(summary1.logs.incrementsStaged, 1);
      assert.equal(summary1.outboxFlush.failed, 0);
      assert.ok(summary1.outboxFlush.delivered > 0);

      // Verify RTD requests: Auth header, Content-Type, XBA headers, NDJSON lines
      const xbaReqs = server.requests.filter((r) => r.pathname === "/slocum/xba");
      const streamReqs = server.requests.filter((r) => r.pathname === "/stream/slocum");
      assert.equal(xbaReqs.length, 3);
      assert.ok(streamReqs.length >= 4);

      for (const req of xbaReqs) {
        assert.equal(req.method, "POST");
        assert.equal(req.authorization, EXPECTED_AUTH);
        assert.equal(req.contentType, "text/plain");
        assert.match(req.bodyText, /^dbd_label:\s*DBD_ASC/m);
      }

      const receivedSubstreams = new Set<string>();
      for (const req of streamReqs) {
        assert.equal(req.method, "POST");
        assert.equal(req.authorization, EXPECTED_AUTH);
        assert.equal(req.contentType, "application/x-ndjson");
        assert.ok(req.bodyText.endsWith("\n"));
        for (const line of req.bodyText.trim().split("\n")) {
          const parsed = JSON.parse(line);
          assert.ok(
            !("id" in parsed) &&
              parsed.time &&
              parsed.platform &&
              parsed.substream &&
              typeof parsed.payload === "object" &&
              parsed.payload !== null,
          );
          receivedSubstreams.add(parsed.substream);
        }
      }
      assert.deepEqual(
        [...receivedSubstreams].sort(),
        ["alert", "file", "gps", "surface"],
      );

      // Verify log staged under filename UTC date 2026/07/06
      assert.equal(
        await exists(join(staging, "sl_936/logs/2026/07/06", logName)),
        true,
      );

      // 2. Second sync with unchanged bytes -> dedup skips binaries & logs & cursors
      server.clear();
      const res2 = await runCli(commonArgs);
      assert.equal(res2.code, 0, `CLI sync 2 failed: ${res2.stderr}`);
      const summary2 = JSON.parse(res2.stdout);
      assert.equal(summary2.fromGlider.binariesProcessed, 0);
      assert.equal(summary2.fromGlider.binariesSkippedDedup, 3);
      assert.equal(summary2.logs.incrementsStaged, 0);
      assert.equal(summary2.outboxFlush.attempted, 0);
      assert.equal(server.requests.length, 0);

      // 3. Modify 08010000.sbd to uncompressed copy of 08000000.scd (new sha256,
      //    same 8x3 sibling as 08000000.scd) and append to log -> stages raw .sbd
      //    without duplicate XBA conversion/POST, while log increment is sent.
      await decompressScdToSbd(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
        join(fromGlider, "08010000.sbd"),
      );
      await Deno.writeTextFile(logPath, "2026-07-06T12:05:00Z disconnect ok\n", {
        append: true,
      });

      const res3 = await runCli(commonArgs);
      assert.equal(res3.code, 0, `CLI sync 3 failed: ${res3.stderr}`);
      const summary3 = JSON.parse(res3.stdout);
      assert.equal(summary3.fromGlider.binariesProcessed, 1);
      assert.equal(summary3.fromGlider.binariesSkippedDedup, 2);
      assert.equal(summary3.fromGlider.xbaConverted, 0);
      assert.equal(summary3.logs.incrementsStaged, 1);
      assert.equal(
        server.requests.filter((r) => r.pathname === "/slocum/xba").length,
        0,
      );
    });
  } finally {
    await server.shutdown();
  }
});

Deno.test("E2E outbox persistence on RTD 503 + flush-outbox recovery + password redaction", async () => {
  const server = MockRtdServer.start();
  try {
    await withTempDir(async (dir) => {
      const dockserver = join(dir, "dockserver");
      const fromGlider = join(dockserver, "sl_936", "from-glider");
      const fallbackCache = join(dir, "cache_fallback");
      const staging = join(dir, "staging");
      const stateDb = join(dir, "state.db");
      await Deno.mkdir(fromGlider, { recursive: true });
      await Deno.mkdir(fallbackCache, { recursive: true });
      await Deno.mkdir(staging, { recursive: true });

      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
        join(fromGlider, "08000000.scd"),
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
        join(fallbackCache, "6900778d.cac"),
      );

      // Simulate RTD 503 outage (response includes TEST_PASS to verify redaction)
      server.nextStatus = 503;

      const syncFail = await runCli([
        "sync",
        "--skip-postgres",
        "--json",
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--dockserver-root",
        dockserver,
        "--cache-dir",
        join(dir, "empty_cache"),
        "--fallback-cache-dir",
        fallbackCache,
        "--rtd-url",
        server.baseUrl,
        "--rtd-user",
        TEST_USER,
        "--rtd-password",
        TEST_PASS,
      ]);
      assert.equal(syncFail.code, 0);
      const failSummary = JSON.parse(syncFail.stdout);
      assert.equal(failSummary.fromGlider.xbaConverted, 1);
      assert.equal(failSummary.outboxFlush.delivered, 0);
      assert.equal(failSummary.outboxFlush.failed, 2); // 1 XBA + 1 file event

      // Verify password is redacted in SQLite outbox.last_error
      const db = new DatabaseSync(stateDb, { readOnly: true });
      try {
        const rows = db
          .prepare("SELECT status, last_http_status, last_error FROM outbox")
          .all() as { status: string; last_http_status: number; last_error: string }[];
        assert.equal(rows.length, 2);
        for (const r of rows) {
          assert.equal(r.status, "pending");
          assert.equal(r.last_http_status, 503);
          assert.equal(r.last_error.includes(TEST_PASS), false);
          assert.match(r.last_error, /\*\*\*/);
        }
      } finally {
        db.close();
      }

      // Recover RTD and flush-outbox --force
      server.nextStatus = null;
      server.clear();

      const flushRes = await runCli([
        "flush-outbox",
        "--force",
        "--json",
        "--state-db",
        stateDb,
        "--rtd-url",
        server.baseUrl,
        "--rtd-user",
        TEST_USER,
        "--rtd-password",
        TEST_PASS,
      ]);
      assert.equal(flushRes.code, 0, flushRes.stderr);
      const flushSummary = JSON.parse(flushRes.stdout);
      assert.equal(flushSummary.delivered, 2);
      assert.equal(flushSummary.failed, 0);

      const statusRes = await runCli(["status", "--state-db", stateDb]);
      assert.equal(statusRes.code, 0);
      const statusJson = JSON.parse(statusRes.stdout);
      assert.equal(statusJson.files_by_status.converted, 1);
      assert.equal(statusJson.outbox_by_status.delivered, 2);
      assert.equal(statusJson.outbox_by_status.pending ?? 0, 0);
    });
  } finally {
    await server.shutdown();
  }
});

Deno.test("E2E missing .cac -> xba_retry queue -> fallback cache recovery via retry-xba", async () => {
  const server = MockRtdServer.start();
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
      await Deno.mkdir(staging, { recursive: true });

      const scdPath = join(fromGlider, "08000000.scd");
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
        scdPath,
      );
      const fixedTime = new Date("2026-07-10T14:00:00.000Z");
      await Deno.utime(scdPath, fixedTime, fixedTime);

      // 1. Run sync without .cac -> recorded in xba_retry
      const res1 = await runCli([
        "sync",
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
        "--rtd-user",
        TEST_USER,
        "--rtd-password",
        TEST_PASS,
      ]);
      assert.equal(res1.code, 0, res1.stderr);
      const s1 = JSON.parse(res1.stdout);
      assert.equal(s1.fromGlider.xbaPending, 1);
      assert.equal(
        server.requests.filter((r) => r.pathname === "/slocum/xba").length,
        0,
      );

      const db = new DatabaseSync(stateDb, { readOnly: true });
      try {
        const retryRow = db
          .prepare("SELECT missing_cac, status FROM xba_retry")
          .get() as { missing_cac: string; status: string };
        assert.equal(retryRow.missing_cac, "6900778d.cac");
        assert.equal(retryRow.status, "pending");
      } finally {
        db.close();
      }

      // 2. Add 6900778d.cac to fallbackCache and run retry-xba (without --force!)
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
        join(fallbackCache, "6900778d.cac"),
      );
      server.clear();

      const res2 = await runCli([
        "retry-xba",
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
        "--rtd-user",
        TEST_USER,
        "--rtd-password",
        TEST_PASS,
      ]);
      assert.equal(res2.code, 0, res2.stderr);
      const s2 = JSON.parse(res2.stdout);
      assert.equal(s2.resolved, 1);
      assert.equal(s2.outboxFlush.delivered, 1);

      assert.equal(
        await exists(join(staging, "sl_936/dinkum_ascii/2026/07/10/08000000.sba")),
        true,
      );
      assert.equal(
        server.requests.filter((r) => r.pathname === "/slocum/xba").length,
        1,
      );

      const statusRes = await runCli(["status", "--state-db", stateDb]);
      assert.equal(statusRes.code, 0, statusRes.stderr);
      const status = JSON.parse(statusRes.stdout);
      assert.equal(status.files_by_status.converted, 1);
      assert.equal(status.xba_retry_by_status.resolved, 1);
    });
  } finally {
    await server.shutdown();
  }
});

Deno.test("E2E bootstrap --dry-run and backfill-xba (--dry-run & live mock RTD) + SinkRouter extensibility", async () => {
  const server = MockRtdServer.start();
  try {
    await withTempDir(async (dir) => {
      const staging = join(dir, "staging");
      const stateDb = join(dir, "state.db");
      const dockserver = join(dir, "dockserver");
      const fromGlider = join(dockserver, "sl_936", "from-glider");
      const fallbackCache = join(dir, "cache_fallback");
      await Deno.mkdir(staging, { recursive: true });
      await Deno.mkdir(fromGlider, { recursive: true });
      await Deno.mkdir(fallbackCache, { recursive: true });

      // Pre-seed state.db with a cursor to verify --dry-run never mutates it
      const seed = new DatabaseSync(stateDb);
      seed.exec(`
        CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY, applied_at TEXT NOT NULL);
        INSERT INTO schema_migrations VALUES (1, '2026-07-01T00:00:00.000Z');
        CREATE TABLE cursors (stream TEXT PRIMARY KEY, last_id INTEGER NOT NULL DEFAULT 0, last_ts TEXT, updated_at TEXT NOT NULL);
        INSERT INTO cursors VALUES ('surface_movements', 100, '2026-07-01T00:00:00.000Z', '2026-07-01T00:00:00.000Z');
        CREATE TABLE files (id INTEGER PRIMARY KEY AUTOINCREMENT, glider TEXT NOT NULL, filename TEXT NOT NULL, sha256 TEXT NOT NULL, format TEXT NOT NULL, source_path TEXT NOT NULL, staged_path TEXT, xba_staged_path TEXT, file_mtime TEXT, byte_size INTEGER NOT NULL, zmodem_transfer_id INTEGER, status TEXT NOT NULL, last_error TEXT, first_seen_at TEXT NOT NULL, updated_at TEXT NOT NULL, UNIQUE (glider, filename, sha256));
        CREATE TABLE log_offsets (glider TEXT NOT NULL, filename TEXT NOT NULL, inode TEXT, byte_offset INTEGER NOT NULL DEFAULT 0, last_sha256 TEXT, staged_path TEXT, updated_at TEXT NOT NULL, PRIMARY KEY (glider, filename));
        CREATE TABLE outbox (id TEXT PRIMARY KEY, endpoint TEXT NOT NULL, content_type TEXT NOT NULL, dedup_key TEXT UNIQUE, payload_text TEXT, payload_path TEXT, glider TEXT, status TEXT NOT NULL DEFAULT 'pending', attempts INTEGER NOT NULL DEFAULT 0, next_attempt_at TEXT NOT NULL, last_http_status INTEGER, last_error TEXT, created_at TEXT NOT NULL, delivered_at TEXT);
        CREATE TABLE xba_retry (id INTEGER PRIMARY KEY AUTOINCREMENT, glider TEXT NOT NULL, filename TEXT NOT NULL, sha256 TEXT NOT NULL, source_path TEXT NOT NULL, staged_binary_path TEXT NOT NULL, file_mtime TEXT NOT NULL, missing_cac TEXT, attempts INTEGER NOT NULL DEFAULT 0, next_retry_at TEXT NOT NULL, last_error TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending', created_at TEXT NOT NULL, updated_at TEXT NOT NULL, UNIQUE (glider, filename, sha256));
      `);
      seed.close();

      // 1. bootstrap --dry-run against July 2026 TSVs
      const bootRes = await runCli([
        "bootstrap",
        "--dry-run",
        "--json",
        "--tsv-dir",
        JULY_TSV_DIR,
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--rtd-url",
        server.baseUrl,
        "--rtd-user",
        TEST_USER,
        "--rtd-password",
        TEST_PASS,
      ]);
      assert.equal(bootRes.code, 0, bootRes.stderr);
      const boot = JSON.parse(bootRes.stdout);
      assert.equal(boot.dryRun, true);
      assert.equal(boot.counts.surface_movements, 290);
      assert.equal(boot.counts.surface_events, 144);
      assert.equal(boot.counts.zmodem_transfers, 287);
      assert.equal(boot.counts.totalEvents, 721);
      assert.deepEqual(boot.counts.bySubstream, {
        gps: 287,
        surface: 144,
        alert: 3,
        file: 287,
      });
      assert.equal(boot.outboxEnqueued, 0);
      assert.equal(boot.outboxFlush.skippedDryRun, true);
      assert.equal(server.requests.length, 0);
      assert.ok(
        boot.stagedFiles.some((p: string) => p.startsWith("sl_936/events/2026/07/03/")),
      );

      // Verify state.db was NOT mutated
      const statusBootRes = await runCli(["status", "--state-db", stateDb]);
      assert.equal(statusBootRes.code, 0, statusBootRes.stderr);
      const statusAfterBoot = JSON.parse(statusBootRes.stdout);
      assert.equal(statusAfterBoot.cursors.length, 1);
      assert.equal(statusAfterBoot.cursors[0].last_id, 100);

      // 2. backfill-xba --dry-run with --since filter
      const oldScd = join(fromGlider, "07990000.scd");
      const newScd = join(fromGlider, "08000000.scd");
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08010000.scd"),
        oldScd,
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
        newScd,
      );
      await Deno.copyFile(
        resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
        join(fallbackCache, "6900778d.cac"),
      );
      const tOld = new Date("2026-07-01T00:00:00.000Z");
      const tNew = new Date("2026-07-15T12:00:00.000Z");
      await Deno.utime(oldScd, tOld, tOld);
      await Deno.utime(newScd, tNew, tNew);

      const backfillDry = await runCli([
        "backfill-xba",
        "--dry-run",
        "--json",
        "--since",
        "2026-07-10T00:00:00Z",
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--dockserver-root",
        dockserver,
        "--cache-dir",
        join(dir, "empty_cache"),
        "--fallback-cache-dir",
        fallbackCache,
        "--rtd-url",
        server.baseUrl,
        "--rtd-user",
        TEST_USER,
        "--rtd-password",
        TEST_PASS,
      ]);
      assert.equal(backfillDry.code, 0, backfillDry.stderr);
      const bDry = JSON.parse(backfillDry.stdout);
      assert.equal(bDry.dryRun, true);
      assert.equal(bDry.scanned, 1);
      assert.equal(bDry.converted, 1);
      assert.deepEqual(bDry.stagedBinaries, [
        "sl_936/dinkum_cbinary/2026/07/15/08000000.scd",
      ]);
      assert.deepEqual(bDry.stagedXbas, [
        "sl_936/dinkum_ascii/2026/07/15/08000000.sba",
      ]);
      assert.equal(server.requests.length, 0);
      const statusDryRes = await runCli(["status", "--state-db", stateDb]);
      assert.equal(statusDryRes.code, 0, statusDryRes.stderr);
      const statusAfterDryBackfill = JSON.parse(statusDryRes.stdout);
      assert.deepEqual(statusAfterDryBackfill.files_by_status, {});

      // 3. Live backfill-xba against mock RTD
      const backfillLive = await runCli([
        "backfill-xba",
        "--json",
        "--since",
        "2026-07-10T00:00:00Z",
        "--state-db",
        stateDb,
        "--staging-root",
        staging,
        "--dockserver-root",
        dockserver,
        "--cache-dir",
        join(dir, "empty_cache"),
        "--fallback-cache-dir",
        fallbackCache,
        "--rtd-url",
        server.baseUrl,
        "--rtd-user",
        TEST_USER,
        "--rtd-password",
        TEST_PASS,
      ]);
      assert.equal(backfillLive.code, 0, backfillLive.stderr);
      const bLive = JSON.parse(backfillLive.stdout);
      assert.equal(bLive.converted, 1);
      assert.equal(bLive.outboxFlush.delivered, 1);
      assert.equal(
        server.requests.filter((r) => r.pathname === "/slocum/xba").length,
        1,
      );

      // 4. SinkRouter pluggability: custom GPS-only sink receives only gps substream
      const bwReceived: RtdEvent[] = [];
      const bwMockSink: EventSink = {
        name: "barentswatch-mock",
        supports: (sub: Substream) => sub === "gps",
        sendEvents: (evs: RtdEvent[]) => {
          bwReceived.push(...evs);
          return Promise.resolve({
            sink: "barentswatch-mock",
            ok: true,
            count: evs.length,
          });
        },
      };
      const router = createDefaultSinkRouter({
        stagingRoot: staging,
        extraEventSinks: [bwMockSink],
      });
      const gpsEv: GpsRtdEvent = {
        time: "2026-07-15T12:00:00.000Z",
        platform: "sl_936",
        substream: "gps",
        source: "surface_movements",
        lon: 18.9,
        lat: 69.6,
        payload: {
          source: "surface_movements",
          source_id: 1,
          dock_server_connection_id: 1,
          log_file_path: null,
          gps_valid: true,
          gps_lat_nmea: 6936,
          gps_lon_nmea: 1854,
        },
      };
      const alertEv: RtdEvent = {
        time: "2026-07-15T12:00:00.000Z",
        platform: "sl_936",
        substream: "alert",
        source: "out_of_band_abort_alerts",
        payload: {
          alert_source: "out_of_band_abort_alerts",
          alert_type: "TEST",
          severity: "error",
          source_id: 1,
          acknowledged: false,
        },
      };
      await router.dispatchEvents([gpsEv, alertEv]);
      assert.equal(bwReceived.length, 1);
      assert.equal(bwReceived[0].substream, "gps");
    });
  } finally {
    await server.shutdown();
  }
});
