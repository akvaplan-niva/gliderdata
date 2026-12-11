import assert from "node:assert/strict";
import { join, resolve } from "node:path";
import {
  buildMergedCacheDir,
  convertBinaryToXba,
  parseMissingCac,
} from "../converter.ts";
import {
  discoverGliders,
  readLogIncrement,
  scanAllFromGlider,
  scanLogsDir,
  sha256Hex,
} from "../sources/filesystem.ts";
import { parseTsvRecords, TsvSource } from "../sources/tsv.ts";
import {
  resolveLogPartitionIso,
  stageBytes,
  stageEventsNdjson,
  stageFileCopy,
} from "../staging.ts";
import type { ConverterRunner, GpsRtdEvent, LogOffsetRecord } from "../types.ts";

const REPO_ROOT = Deno.cwd();
const JULY_TSV_DIR = resolve(
  REPO_ROOT,
  "slocum/realtime/database/sl_936_2026-07_v2",
);

async function withTempDir(fn: (dir: string) => Promise<void>): Promise<void> {
  const dir = await Deno.makeTempDir({ prefix: "slocum-m2-test-" });
  try {
    await fn(dir);
  } finally {
    await Deno.remove(dir, { recursive: true });
  }
}

Deno.test("TsvSource queries July 2026 fixtures with joins, composite cursors, and absent/present alert TSVs", async () => {
  const src = new TsvSource(JULY_TSV_DIR);
  try {
    const depWin = await src.getDeploymentWindow("sl_936-2026-07-03T10:59");
    assert.ok(depWin);
    assert.equal(depWin.glider, "sl_936");
    assert.equal(depWin.start_date_time, "2026-07-03T10:59:23.716935Z");

    const smAll = await src.fetchSurfaceMovementsAfter(0);
    assert.equal(smAll.length, 290);
    assert.equal(smAll[0].id, 2700);
    assert.equal(smAll[0].glider_name, "sl_936");
    assert.equal(smAll[0].deployment_name, "sl_936-2026-07-03T10:59");

    const smAfter = await src.fetchSurfaceMovementsAfter(2985);
    assert.ok(smAfter.length > 0 && smAfter.every((r) => r.id > 2985));

    const seAll = await src.fetchSurfaceEventsAfter(0);
    assert.equal(seAll.length, 144);
    const se1388 = seAll.find((r) => r.id === 1388);
    assert.ok(se1388);
    assert.equal(se1388.abort, true);
    assert.equal(se1388.next_waypoint_lat, null);
    assert.equal(se1388.total_errors, null);

    // Composite cursor pagination for zmodem_transfers (287 DOWNLOAD+COMPLETED)
    const ztAll = await src.fetchCompletedZmodemTransfersAfter(
      "1970-01-01T00:00:00.000Z",
      0,
    );
    assert.equal(ztAll.length, 287);

    const mid = ztAll[100];
    const ztPage = await src.fetchCompletedZmodemTransfersAfter(
      String(mid.last_status_update_date_time),
      mid.id,
    );
    assert.equal(ztPage.length, 287 - 101);
    assert.equal(ztPage[0].id, ztAll[101].id);

    // Glider filter & missing alert TSVs return []
    const otherGlider = await src.fetchSurfaceMovementsAfter(0, {
      glider: "sl_999",
    });
    assert.equal(otherGlider.length, 0);
    assert.deepEqual(await src.fetchMissionExecutionAbortAlertsAfter(0), []);
    assert.deepEqual(await src.fetchOutOfBandAbortAlertsAfter(0), []);
    assert.deepEqual(await src.fetchGliderMissedConnectionAlertsAfter(0), []);
  } finally {
    await src.close();
  }

  // Test synthetic alert TSVs + quoted/escaped TSV parsing in temp dir
  await withTempDir(async (dir) => {
    await Deno.writeTextFile(
      join(dir, "glider.tsv"),
      "id\tname\tgroup_id\n7\tsl_936\t1\n",
    );
    await Deno.writeTextFile(
      join(dir, "deployment.tsv"),
      "id\tname\tglider_id\tstate\tstart_date_time\tend_date_time\n13\tsl_936-2026-07-03T10:59\t7\tACTIVE\t2026-07-03 10:59:23\t\n",
    );
    await Deno.writeTextFile(
      join(dir, "connections.tsv"),
      "id\tactive\tstart_date_time\tend_date_time\tlog_file_path\ttype\tdock_server_port_id\tdeployment_id\n2200\tf\t2026-07-20 07:50:00\t2026-07-20 08:00:00\tsl_936_20260720T075000_network_net_0.log\tnetwork\t2\t13\n",
    );
    await Deno.writeTextFile(
      join(dir, "missions.tsv"),
      "id\tcomplete\tend_date_time\tend_status\tlast_reported_date_time\tmission_name\tmission_time\tstart_date_time\tdeployment_id\n10\tf\t\t\t2026-07-14 14:10:00\tarctic26.mi\t100\t2026-07-14 12:00:00\t13\n",
    );
    await Deno.writeTextFile(
      join(dir, "mission_segments.tsv"),
      "id\tfirst\tlast_reported_date_time\tmission_number_long_name\tmission_number_short_name\tstart_date_time\tmission_execution_id\tabort\n1950\tf\t2026-07-14 14:10:00\tsl_936-2026-195-0-0\t01950000\t2026-07-14 13:00:00\t10\tt\n",
    );
    await Deno.writeTextFile(
      join(dir, "mission_execution_abort_alerts.tsv"),
      'id\tacknowledged\tacknowledgement_date_time\tcreation_date_time\ttype\tacknowledged_by_username\tmission_execution_segment_id\tabort_cause\tabort_details\tabort_date_time\n42\tf\t\\N\t2026-07-14 14:11:00\tMISSION_ABORT\t\t1950\tMS_ABORT_SAMEDEPTH_FOR\t"depth ""stuck""\tinfo"\t2026-07-14 14:10:47\n',
    );
    await Deno.writeTextFile(
      join(dir, "out_of_band_abort_alerts.tsv"),
      "id\tacknowledged\tacknowledgement_date_time\tcreation_date_time\ttype\tacknowledged_by_username\tglider_deployment_id\tabort_date_time\n7\tt\t2026-07-15 08:00:00\t2026-07-15 07:55:00\tDEVICE_ABORT\tadmin\t13\t2026-07-15 07:54:59\n",
    );
    await Deno.writeTextFile(
      join(dir, "glider_missed_connection_alerts.tsv"),
      "id\tacknowledged\tacknowledgement_date_time\tcreation_date_time\ttype\tacknowledged_by_username\tprior_dock_server_connection_id\n99\tf\t\t2026-07-20 12:00:00\tMISSED_CONNECTION\t\t2200\n",
    );

    const parsed = parseTsvRecords('col_a\tcol_b\n"a""b"\t\\N\n');
    assert.deepEqual(parsed, [{ col_a: 'a"b', col_b: null }]);

    const alertSrc = new TsvSource(dir);
    const meaa = await alertSrc.fetchMissionExecutionAbortAlertsAfter(0);
    assert.equal(meaa.length, 1);
    assert.equal(meaa[0].glider_name, "sl_936");
    assert.equal(meaa[0].mission_name, "arctic26.mi");
    assert.equal(meaa[0].abort_details, 'depth "stuck"\tinfo');

    const oob = await alertSrc.fetchOutOfBandAbortAlertsAfter(0);
    assert.equal(oob.length, 1);
    assert.equal(oob[0].deployment_name, "sl_936-2026-07-03T10:59");

    const gmca = await alertSrc.fetchGliderMissedConnectionAlertsAfter(0);
    assert.equal(gmca.length, 1);
    assert.equal(gmca[0].prior_connection_end, "2026-07-20T08:00:00.000Z");
  });
});

Deno.test("filesystem.ts discovers from-glider files and tails logs with offset, truncation, and inode reset", async () => {
  await withTempDir(async (dir) => {
    const fgDir = join(dir, "sl_936", "from-glider");
    const logsDir = join(dir, "sl_936", "logs");
    await Deno.mkdir(fgDir, { recursive: true });
    await Deno.mkdir(logsDir, { recursive: true });

    await Deno.copyFile(
      resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
      join(fgDir, "08000000.scd"),
    );
    await Deno.copyFile(
      resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
      join(fgDir, "6900778d.cac"),
    );
    await Deno.writeTextFile(join(fgDir, ".hidden.scd"), "ignored");
    await Deno.writeTextFile(join(fgDir, "notes.txt"), "ignored-unless-includeOther");

    const gliders = await discoverGliders(dir);
    assert.deepEqual(gliders, ["sl_936"]);

    const discovered = await scanAllFromGlider(dir);
    assert.equal(discovered.length, 2);
    const scd = discovered.find((f) => f.filename === "08000000.scd");
    const cac = discovered.find((f) => f.filename === "6900778d.cac");
    assert.ok(scd && scd.isBinary && !scd.isCac && scd.format === "dinkum_cbinary");
    assert.ok(cac && !cac.isBinary && cac.isCac && cac.format === "cache");
    assert.equal(scd.sha256.length, 64);

    // Log incremental tailing
    const logName = "sl_936_20260706T120000_network_net_0.log";
    const logPath = join(logsDir, logName);
    await Deno.writeTextFile(logPath, "line1\nline2\n");

    const entries1 = await scanLogsDir(dir, "sl_936");
    assert.equal(entries1.length, 1);

    const inc1 = await readLogIncrement(entries1[0], null);
    assert.ok(inc1);
    assert.equal(inc1.byteOffsetStart, 0);
    assert.equal(inc1.byteOffsetEnd, 12);
    assert.equal(inc1.lineCount, 2);
    assert.equal(inc1.resetDetected, false);

    const savedOffset: LogOffsetRecord = {
      glider: "sl_936",
      filename: logName,
      inode: inc1.inode,
      byte_offset: inc1.byteOffsetEnd,
      last_sha256: inc1.sha256,
      staged_path: null,
      updated_at: new Date().toISOString(),
    };

    // No new bytes -> null
    assert.equal(await readLogIncrement(entries1[0], savedOffset), null);

    // Append bytes -> only appended slice read
    await Deno.writeTextFile(logPath, "line3\n", { append: true });
    const entries2 = await scanLogsDir(dir, "sl_936");
    const inc2 = await readLogIncrement(entries2[0], savedOffset);
    assert.ok(inc2);
    assert.equal(inc2.byteOffsetStart, 12);
    assert.equal(inc2.byteOffsetEnd, 18);
    assert.equal(inc2.lineCount, 1);
    assert.equal(new TextDecoder().decode(inc2.appendedBytes), "line3\n");
    assert.equal(inc2.resetDetected, false);

    // Truncation -> resetDetected = true and reads from 0
    await Deno.writeTextFile(logPath, "new1\n");
    const entries3 = await scanLogsDir(dir, "sl_936");
    const inc3 = await readLogIncrement(entries3[0], {
      ...savedOffset,
      byte_offset: inc2.byteOffsetEnd,
    });
    assert.ok(inc3);
    assert.equal(inc3.resetDetected, true);
    assert.equal(inc3.byteOffsetStart, 0);
    assert.equal(inc3.byteOffsetEnd, 5);

    // Inode mismatch -> resetDetected = true even if size >= prevOffset
    const inc4 = await readLogIncrement(entries3[0], {
      ...savedOffset,
      inode: "999999:999999",
      byte_offset: 2,
    });
    assert.ok(inc4);
    assert.equal(inc4.resetDetected, true);
    assert.equal(inc4.byteOffsetStart, 0);
  });
});

Deno.test("converter.ts converts real 08000000.scd via fallback cache, detects missing .cac, and enforces primary cache override", async () => {
  await withTempDir(async (dir) => {
    const primaryCache = join(dir, "primary_cache");
    const fallbackCache = join(dir, "fallback_cache");
    const scdPath = join(dir, "08000000.scd");
    const extraCacPath = join(dir, "extra", "6900778d.cac");
    await Deno.mkdir(primaryCache, { recursive: true });
    await Deno.mkdir(fallbackCache, { recursive: true });
    await Deno.mkdir(join(dir, "extra"), { recursive: true });

    await Deno.copyFile(
      resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
      scdPath,
    );

    // 1. Missing .cac -> returns ok=false with parsed missingCac
    const missingRes = await convertBinaryToXba({
      inputPath: scdPath,
      cacheDir: primaryCache,
      fallbackCacheDir: fallbackCache,
      tempBaseDir: dir,
    });
    assert.equal(missingRes.ok, false);
    assert.equal(missingRes.xbaFilename, "08000000.sba");
    assert.equal(missingRes.missingCac, "6900778d.cac");

    // 2. Adding .cac via extraCacFiles succeeds
    await Deno.copyFile(
      resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
      extraCacPath,
    );
    const extraRes = await convertBinaryToXba({
      inputPath: scdPath,
      cacheDir: primaryCache,
      fallbackCacheDir: fallbackCache,
      extraCacFiles: [extraCacPath],
      tempBaseDir: dir,
    });
    assert.equal(extraRes.ok, true);
    assert.equal(extraRes.xbaFilename, "08000000.sba");
    assert.match(new TextDecoder().decode(extraRes.content), /^dbd_label:\s*DBD_ASC/m);

    // 3. Fallback cache alone succeeds
    await Deno.copyFile(
      resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
      join(fallbackCache, "6900778d.cac"),
    );
    const fbRes = await convertBinaryToXba({
      inputPath: scdPath,
      cacheDir: primaryCache,
      fallbackCacheDir: fallbackCache,
      tempBaseDir: dir,
    });
    assert.equal(fbRes.ok, true);
    assert.equal(fbRes.sha256, extraRes.sha256);

    // 4. Primary cache overrides fallback on filename collision
    await Deno.writeTextFile(join(fallbackCache, "collide.cac"), "FROM_FALLBACK");
    await Deno.writeTextFile(join(primaryCache, "collide.cac"), "FROM_PRIMARY");
    const mergedDir = join(dir, "merged_check");
    await buildMergedCacheDir({
      targetDir: mergedDir,
      cacheDir: primaryCache,
      fallbackCacheDir: fallbackCache,
    });
    assert.equal(
      await Deno.readTextFile(join(mergedDir, "collide.cac")),
      "FROM_PRIMARY",
    );

    // 5. Runner returning invalid/empty stdout fails cleanly
    const badRunner: ConverterRunner = {
      runCompexp: () =>
        Promise.resolve({ code: 0, stdout: new Uint8Array(), stderr: "" }),
      runDbd2asc: () =>
        Promise.resolve({
          code: 0,
          stdout: new TextEncoder().encode("not an xba header"),
          stderr: "",
        }),
    };
    const tbdPath = join(dir, "08000000.tbd");
    await Deno.writeTextFile(tbdPath, "dummy");
    const badHeaderRes = await convertBinaryToXba({
      inputPath: tbdPath,
      runner: badRunner,
      tempBaseDir: dir,
    });
    assert.equal(badHeaderRes.ok, false);
    assert.match(badHeaderRes.error, /missing 'dbd_label: DBD_ASC' header/);

    assert.equal(
      parseMissingCac("Can't open cache file /tmp/6900778D.CAC"),
      "6900778d.cac",
    );
  });
});

Deno.test("staging.ts writes atomic layout under <stagingRoot>/<glider>/<format>/<YYYY>/<MM>/<DD>/ and deterministic events NDJSON", async () => {
  await withTempDir(async (dir) => {
    const stagingRoot = join(dir, "staging");
    const srcBinary = resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd");

    const copied = await stageFileCopy({
      stagingRoot,
      glider: "sl_936",
      format: "dinkum_cbinary",
      timestampIso: "2026-07-06T20:10:44.000Z",
      filename: "08000000.scd",
      sourcePath: srcBinary,
    });
    assert.equal(
      copied.relativePath,
      "sl_936/dinkum_cbinary/2026/07/06/08000000.scd",
    );
    assert.equal(
      (await Deno.readFile(copied.absolutePath)).byteLength,
      (await Deno.readFile(srcBinary)).byteLength,
    );

    const stagedXba = await stageBytes({
      stagingRoot,
      glider: "sl_936",
      format: "dinkum_ascii",
      timestampIso: "2026-07-06T20:10:44.000Z",
      filename: "08000000.sba",
      content: new TextEncoder().encode("dbd_label: DBD_ASC\n"),
    });
    assert.equal(
      stagedXba.relativePath,
      "sl_936/dinkum_ascii/2026/07/06/08000000.sba",
    );

    const stagedCac = await stageBytes({
      stagingRoot,
      glider: "sl_936",
      format: "cache",
      timestampIso: "2026-07-06T20:10:44.000Z",
      filename: "6900778d.cac",
      content: new TextEncoder().encode("s: t\n"),
    });
    assert.equal(stagedCac.relativePath, "cac/6900778d.cac");

    // Log partition uses filename timestamp over fallback mtime
    assert.equal(
      resolveLogPartitionIso(
        "sl_936_20260705T105821_network_net_0.log",
        "2026-08-01T00:00:00.000Z",
      ),
      "2026-07-05T00:00:00.000Z",
    );

    // Deterministic events NDJSON staging (overwrites idempotently on repeat)
    const ev1: GpsRtdEvent = {
      time: "2026-07-03T10:54:44.266Z",
      platform: "sl_936",
      substream: "gps",
      source: "sl_936_20260705T105821_network_net_0.log",
      lon: 18.946933,
      lat: 69.643017,
      payload: {
        deployment: "sl_936-2026-07-03T10:59",
        source: "surface_movements",
        source_id: 2700,
        dock_server_connection_id: 2114,
        log_file_path: "sl_936_20260705T105821_network_net_0.log",
        gps_valid: true,
        gps_lat_nmea: 6938.581,
        gps_lon_nmea: 1856.816,
      },
    };
    const ev2: GpsRtdEvent = {
      ...ev1,
      time: "2026-07-05T10:55:39.903Z",
      payload: { ...ev1.payload, source_id: 2701 },
    };

    const run1 = await stageEventsNdjson({
      stagingRoot,
      streamOrBatch: "bootstrap",
      events: [ev2, ev1],
    });
    const run2 = await stageEventsNdjson({
      stagingRoot,
      streamOrBatch: "bootstrap",
      events: [ev1, ev2],
    });

    assert.equal(run1.length, 2);
    assert.equal(run1[0].relativePath, run2[0].relativePath);
    assert.equal(run1[1].relativePath, run2[1].relativePath);
    assert.match(
      run1[0].relativePath,
      new RegExp(
        `^sl_936/events/2026/07/03/sl_936_bootstrap_2026-07-03_${sha256Hex(run1[0].ndjsonText).slice(0, 12)}\\.ndjson$`,
      ),
    );

    // Verify no leftover .tmp files exist in staged directory
    const evDirEntries: string[] = [];
    for await (const e of Deno.readDir(join(stagingRoot, "sl_936/events/2026/07/03"))) {
      evDirEntries.push(e.name);
    }
    assert.equal(evDirEntries.length, 1);
    assert.equal(evDirEntries[0].startsWith(".tmp."), false);
  });
});
