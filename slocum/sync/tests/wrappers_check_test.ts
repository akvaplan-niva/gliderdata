import assert from "node:assert/strict";
import { basename, join, resolve } from "node:path";

const REPO_ROOT = Deno.cwd();
const SYNC_DIR = resolve(REPO_ROOT, "slocum/sync");
const WRAPPERS_DIR = resolve(SYNC_DIR, "wrappers");
const SYSTEMD_DIR = resolve(SYNC_DIR, "systemd");

async function runCmd(
  cmd: string,
  args: string[],
  opts: { env?: Record<string, string>; cwd?: string } = {},
): Promise<{ code: number; stdout: string; stderr: string }> {
  const command = new Deno.Command(cmd, {
    args,
    cwd: opts.cwd ?? REPO_ROOT,
    env: opts.env,
    stdout: "piped",
    stderr: "piped",
  });
  const out = await command.output();
  const dec = new TextDecoder();
  return {
    code: out.code,
    stdout: dec.decode(out.stdout),
    stderr: dec.decode(out.stderr),
  };
}

async function withTempDir(fn: (dir: string) => Promise<void>): Promise<void> {
  const dir = await Deno.makeTempDir({ prefix: "slocum-wrappers-test-" });
  try {
    await fn(dir);
  } finally {
    await Deno.remove(dir, { recursive: true });
  }
}

Deno.test("Bash wrappers pass bash -n and use set -euo pipefail", async () => {
  const scripts: string[] = [];
  for await (const entry of Deno.readDir(WRAPPERS_DIR)) {
    if (entry.isFile && entry.name.endsWith(".bash")) {
      scripts.push(join(WRAPPERS_DIR, entry.name));
    }
  }
  scripts.sort();
  assert.equal(scripts.length, 4);

  for (const script of scripts) {
    const res = await runCmd("bash", ["-n", script]);
    assert.equal(
      res.code,
      0,
      `bash -n failed for ${basename(script)}: ${res.stderr}`,
    );
    const content = await Deno.readTextFile(script);
    assert.match(content, /^#!\/usr\/bin\/env bash/m);
    assert.match(content, /^set -euo pipefail/m);
  }
});

Deno.test("Systemd units pass systemd-analyze verify and structural checks", async () => {
  const unitFiles: string[] = [];
  for await (const entry of Deno.readDir(SYSTEMD_DIR)) {
    if (
      entry.isFile &&
      (entry.name.endsWith(".service") || entry.name.endsWith(".timer"))
    ) {
      unitFiles.push(join(SYSTEMD_DIR, entry.name));
    }
  }
  unitFiles.sort();
  assert.equal(unitFiles.length, 5);

  const verify = await runCmd("systemd-analyze", ["verify", ...unitFiles]);
  const combined = `${verify.stdout}\n${verify.stderr}`
    .split("\n")
    .map((l) => l.trim())
    .filter(Boolean);

  // Filter host-system unrelated unit notices and expected non-installed /home/ubuntu/gliderdata/... path notices
  const unexpectedErrors = combined.filter((line) => {
    if (line.startsWith("/lib/systemd/system/") || line.startsWith("/usr/lib/systemd/system/")) {
      return false;
    }
    if (
      /^slocum-[a-z0-9-]+\.service: Command \/home\/ubuntu\/gliderdata\/slocum\/sync\/wrappers\/[a-z0-9_]+\.bash is not executable: No such file or directory$/.test(
        line,
      )
    ) {
      return false;
    }
    return true;
  });

  assert.deepEqual(
    unexpectedErrors,
    [],
    `Unexpected systemd-analyze verify diagnostics:\n${unexpectedErrors.join("\n")}`,
  );

  // Structural checks on slocum-sync.timer
  const syncTimer = await Deno.readTextFile(join(SYSTEMD_DIR, "slocum-sync.timer"));
  assert.equal(
    /OnCalendar\s*=\s*hourly/i.test(syncTimer),
    false,
    "slocum-sync.timer must not have duplicate OnCalendar=hourly",
  );
  assert.match(syncTimer, /^OnBootSec=/m);
  assert.match(syncTimer, /^OnUnitActiveSec=/m);
  assert.match(syncTimer, /^Persistent=true/m);
  assert.match(syncTimer, /^Unit=slocum-sync\.service/m);

  // Structural checks on services
  const syncService = await Deno.readTextFile(join(SYSTEMD_DIR, "slocum-sync.service"));
  assert.match(syncService, /^Type=oneshot/m);
  assert.match(syncService, /slocum_sync_locked\.bash sync/);

  const watcherService = await Deno.readTextFile(
    join(SYSTEMD_DIR, "slocum-log-watcher.service"),
  );
  assert.match(watcherService, /^Type=simple/m);
  assert.match(watcherService, /^Restart=always/m);
  assert.match(watcherService, /slocum_log_watcher\.bash/);

  const r2Service = await Deno.readTextFile(join(SYSTEMD_DIR, "slocum-r2-sync.service"));
  assert.match(r2Service, /^Type=oneshot/m);
  assert.match(r2Service, /slocum_r2_sync\.bash/);

  const r2Timer = await Deno.readTextFile(join(SYSTEMD_DIR, "slocum-r2-sync.timer"));
  assert.match(r2Timer, /^OnBootSec=/m);
  assert.match(r2Timer, /^OnUnitActiveSec=/m);
  assert.match(r2Timer, /^Unit=slocum-r2-sync\.service/m);
});

Deno.test("slocum_xbd2xba.bash converts 08000000.scd with fallback 6900778d.cac in temp dir", async () => {
  await withTempDir(async (dir) => {
    const primaryCache = join(dir, "primary_cache");
    const fallbackCache = join(dir, "fallback_cache");
    await Deno.mkdir(primaryCache, { recursive: true });
    await Deno.mkdir(fallbackCache, { recursive: true });

    const scdCopy = join(dir, "08000000.scd");
    const cacCopy = join(fallbackCache, "6900778d.cac");
    const outXba = join(dir, "out", "08000000.sba");

    await Deno.copyFile(
      resolve(REPO_ROOT, "slocum/realtime/_testdata/08000000.scd"),
      scdCopy,
    );
    await Deno.copyFile(
      resolve(REPO_ROOT, "slocum/scripts/cache/6900778d.cac"),
      cacCopy,
    );

    const res = await runCmd(join(WRAPPERS_DIR, "slocum_xbd2xba.bash"), [
      "-c",
      primaryCache,
      "-f",
      fallbackCache,
      scdCopy,
      outXba,
    ]);
    assert.equal(res.code, 0, `slocum_xbd2xba.bash failed: ${res.stderr}`);
    const xbaText = await Deno.readTextFile(outXba);
    assert.match(xbaText, /^dbd_label:\s*DBD_ASC/m);
    assert.ok(xbaText.length > 500, "Converted XBA should contain ASCII rows");
  });
});

Deno.test("slocum_sync_locked.bash forwards args to mock SLOCUM_DENO_BIN and handles flock contention", async () => {
  await withTempDir(async (dir) => {
    const mockDeno = join(dir, "mock_deno.sh");
    const callLog = join(dir, "deno_calls.log");
    const mockCli = join(dir, "mock_cli.ts");
    const lockFile = join(dir, "slocum-sync.lock");
    const missingEnv = join(dir, "no-such.env");

    await Deno.writeTextFile(mockCli, "// dummy cli\n");
    await Deno.writeTextFile(
      mockDeno,
      `#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "${callLog}"
`,
    );
    await Deno.chmod(mockDeno, 0o755);

    const env = {
      ...Deno.env.toObject(),
      SLOCUM_ENV_FILE: missingEnv,
      SLOCUM_DENO_BIN: mockDeno,
      SLOCUM_SYNC_CLI: mockCli,
      SLOCUM_LOCK_FILE: lockFile,
      SLOCUM_LOCK_WAIT: "1",
    };

    const res = await runCmd(
      join(WRAPPERS_DIR, "slocum_sync_locked.bash"),
      ["sync", "--glider", "sl_936"],
      { env },
    );
    assert.equal(res.code, 0, `slocum_sync_locked.bash failed: ${res.stderr}`);
    const logged = (await Deno.readTextFile(callLog)).trim();
    assert.equal(logged, `run -A ${mockCli} sync --glider sl_936`);

    // Contention test: hold exclusive flock in background, verify wrapper exits 0 cleanly without invoking deno
    const holder = new Deno.Command("flock", {
      args: ["-x", lockFile, "bash", "-c", "sleep 3"],
      stdout: "null",
      stderr: "null",
    }).spawn();

    try {
      // Give flock holder a moment to acquire the lock
      await new Promise((r) => setTimeout(r, 200));
      const contended = await runCmd(
        join(WRAPPERS_DIR, "slocum_sync_locked.bash"),
        ["sync"],
        { env },
      );
      assert.equal(
        contended.code,
        0,
        `Contended run should exit 0 cleanly, got ${contended.code}: ${contended.stderr}`,
      );
      assert.match(contended.stderr, /Timed out waiting 1s for lock/);
      // mock_deno should still have only the single initial call
      const callsAfter = (await Deno.readTextFile(callLog)).trim().split("\n");
      assert.equal(callsAfter.length, 1);
    } finally {
      try {
        holder.kill("SIGTERM");
      } catch {
        // already exited
      }
      await holder.status;
    }
  });
});

Deno.test("slocum_r2_sync.bash --dry-run invokes mock rclone with --dry-run", async () => {
  await withTempDir(async (dir) => {
    const binDir = join(dir, "bin");
    const stagingDir = join(dir, "staging");
    const rcloneLog = join(dir, "rclone.log");
    await Deno.mkdir(binDir, { recursive: true });
    await Deno.mkdir(stagingDir, { recursive: true });

    const mockRclone = join(binDir, "rclone");
    await Deno.writeTextFile(
      mockRclone,
      `#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" > "${rcloneLog}"
`,
    );
    await Deno.chmod(mockRclone, 0o755);

    const env = {
      ...Deno.env.toObject(),
      PATH: `${binDir}:${Deno.env.get("PATH") ?? ""}`,
      SLOCUM_ENV_FILE: join(dir, "no-such.env"),
      SLOCUM_STAGING_ROOT: stagingDir,
      SLOCUM_R2_REMOTE: "r2:test-bucket/slocum",
      SLOCUM_R2_LOCK_FILE: join(dir, "r2.lock"),
      SLOCUM_R2_LOCK_WAIT: "1",
    };

    const res = await runCmd(
      join(WRAPPERS_DIR, "slocum_r2_sync.bash"),
      ["--dry-run"],
      { env },
    );
    assert.equal(res.code, 0, `slocum_r2_sync.bash failed: ${res.stderr}`);
    const rcloneArgs = (await Deno.readTextFile(rcloneLog)).trim();
    assert.equal(
      rcloneArgs,
      `copy ${stagingDir} r2:test-bucket/slocum --dry-run`,
    );
  });
});

Deno.test("Repository hygiene: no files under slocum/sync/ import slocum-ts", async () => {
  const files: string[] = [];
  async function walk(dir: string): Promise<void> {
    for await (const entry of Deno.readDir(dir)) {
      const full = join(dir, entry.name);
      if (entry.isDirectory) {
        await walk(full);
      } else if (
        entry.isFile &&
        (entry.name.endsWith(".ts") ||
          entry.name.endsWith(".js") ||
          entry.name.endsWith(".bash"))
      ) {
        files.push(full);
      }
    }
  }
  await walk(SYNC_DIR);
  assert.ok(files.length > 0);

  const forbidden = /(?:from\s+["'][^"']*slocum-ts|import\s*\(\s*["'][^"']*slocum-ts|slocum\/slocum-ts)/;
  for (const file of files) {
    if (file.endsWith("wrappers_check_test.ts")) continue;
    const text = await Deno.readTextFile(file);
    assert.equal(
      forbidden.test(text),
      false,
      `Forbidden slocum-ts reference found in ${file}`,
    );
  }
});
