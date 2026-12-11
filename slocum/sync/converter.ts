import { basename, join, resolve } from "node:path";
import { sha256Hex } from "./sources/filesystem.ts";
import {
  fileExtensionLower,
  isCompressedBinary,
  isUncompressedBinary,
  uncompressedFilenameForCompressed,
  xbaFilenameForBinary,
} from "./transforms.ts";
import type { CmdResult, ConverterRunner } from "./types.ts";

const MISSING_CAC_REGEX = /([0-9a-fA-F]+\.cac)/i;
const DBD_ASC_HEADER_PREFIX = "dbd_label: DBD_ASC";

export class DefaultConverterRunner implements ConverterRunner {
  async runCompexp(inPath: string, outPath: string): Promise<CmdResult> {
    const out = await new Deno.Command("compexp", {
      args: ["x", inPath, outPath],
      stdout: "piped",
      stderr: "piped",
    }).output();
    return {
      code: out.code,
      stdout: out.stdout,
      stderr: new TextDecoder().decode(out.stderr),
    };
  }

  async runDbd2asc(cacheDir: string, inPath: string): Promise<CmdResult> {
    const out = await new Deno.Command("dbd2asc", {
      args: ["-c", cacheDir, inPath],
      stdout: "piped",
      stderr: "piped",
    }).output();
    return {
      code: out.code,
      stdout: out.stdout,
      stderr: new TextDecoder().decode(out.stderr),
    };
  }
}

export function parseMissingCac(stderr: string): string | null {
  const match = stderr.match(MISSING_CAC_REGEX);
  return match?.[1] ? match[1].toLowerCase() : null;
}

export function hasValidDbdAscHeader(stdout: Uint8Array): boolean {
  if (stdout.byteLength === 0) {
    return false;
  }
  const head = new TextDecoder().decode(
    stdout.subarray(0, Math.min(stdout.byteLength, 512)),
  );
  return head.includes(DBD_ASC_HEADER_PREFIX);
}

async function linkOrCopyFile(srcPath: string, destPath: string): Promise<void> {
  const absSrc = resolve(srcPath);
  try {
    await Deno.remove(destPath);
  } catch (err) {
    if (!(err instanceof Deno.errors.NotFound)) {
      throw err;
    }
  }
  try {
    await Deno.symlink(absSrc, destPath);
  } catch {
    await Deno.copyFile(absSrc, destPath);
  }
}

async function collectCacDir(
  sourceDir: string | undefined,
  targetDir: string,
): Promise<number> {
  if (!sourceDir) return 0;
  let stat: Deno.FileInfo;
  try {
    stat = await Deno.stat(sourceDir);
  } catch (err) {
    if (err instanceof Deno.errors.NotFound) {
      return 0;
    }
    throw err;
  }
  if (!stat.isDirectory) return 0;

  let linked = 0;
  for await (const entry of Deno.readDir(sourceDir)) {
    if (entry.name.startsWith(".")) continue;
    if (fileExtensionLower(entry.name) !== ".cac") continue;
    const srcPath = join(sourceDir, entry.name);
    const fileStat = await Deno.stat(srcPath).catch(() => null);
    if (!fileStat || !fileStat.isFile) continue;

    const destPath = join(targetDir, entry.name.toLowerCase());
    await linkOrCopyFile(srcPath, destPath);
    linked += 1;
  }
  return linked;
}

export interface BuildMergedCacheOptions {
  targetDir: string;
  cacheDir?: string;
  fallbackCacheDir?: string;
  extraCacFiles?: string[];
}

export async function buildMergedCacheDir(
  opts: BuildMergedCacheOptions,
): Promise<{ cacheDir: string; count: number }> {
  await Deno.mkdir(opts.targetDir, { recursive: true });
  let count = 0;

  // Precedence: fallbackCacheDir first, then primary cacheDir overrides,
  // then any extra .cac files discovered in from-glider/.
  count += await collectCacDir(opts.fallbackCacheDir, opts.targetDir);
  count += await collectCacDir(opts.cacheDir, opts.targetDir);

  if (opts.extraCacFiles) {
    for (const extraPath of opts.extraCacFiles) {
      const name = basename(extraPath);
      if (fileExtensionLower(name) !== ".cac") continue;
      const st = await Deno.stat(extraPath).catch(() => null);
      if (!st || !st.isFile) continue;
      await linkOrCopyFile(extraPath, join(opts.targetDir, name.toLowerCase()));
      count += 1;
    }
  }

  return { cacheDir: opts.targetDir, count };
}

export interface ConvertBinaryOptions {
  inputPath: string;
  filename?: string;
  cacheDir?: string;
  fallbackCacheDir?: string;
  extraCacFiles?: string[];
  runner?: ConverterRunner;
  tempBaseDir?: string;
}

export type ConvertBinaryResult =
  | {
    ok: true;
    xbaFilename: string;
    content: Uint8Array;
    sha256: string;
    byteSize: number;
  }
  | {
    ok: false;
    xbaFilename: string | null;
    error: string;
    stderr: string;
    missingCac: string | null;
  };

export async function convertBinaryToXba(
  opts: ConvertBinaryOptions,
): Promise<ConvertBinaryResult> {
  const filename = opts.filename ?? basename(opts.inputPath);
  const xbaFilename = xbaFilenameForBinary(filename);
  if (!xbaFilename) {
    return {
      ok: false,
      xbaFilename: null,
      error: `Unsupported binary extension for XBA conversion: ${filename}`,
      stderr: "",
      missingCac: null,
    };
  }

  const runner = opts.runner ?? new DefaultConverterRunner();
  const tmpDir = await Deno.makeTempDir({
    dir: opts.tempBaseDir,
    prefix: "slocum-xba-",
  });

  try {
    let uncompressedPath = opts.inputPath;

    if (isCompressedBinary(filename)) {
      const uncompressedName = uncompressedFilenameForCompressed(filename);
      if (!uncompressedName) {
        return {
          ok: false,
          xbaFilename,
          error: `Unable to determine uncompressed filename for ${filename}`,
          stderr: "",
          missingCac: null,
        };
      }
      uncompressedPath = join(tmpDir, uncompressedName);
      const compRes = await runner.runCompexp(opts.inputPath, uncompressedPath);
      if (compRes.code !== 0) {
        return {
          ok: false,
          xbaFilename,
          error:
            `compexp failed with exit code ${compRes.code}: ${compRes.stderr.trim() || "unknown error"}`,
          stderr: compRes.stderr,
          missingCac: null,
        };
      }
      const stat = await Deno.stat(uncompressedPath).catch(() => null);
      if (!stat || !stat.isFile || stat.size === 0) {
        return {
          ok: false,
          xbaFilename,
          error:
            `compexp produced missing or empty uncompressed output for ${filename}`,
          stderr: compRes.stderr,
          missingCac: null,
        };
      }
    } else if (!isUncompressedBinary(filename)) {
      return {
        ok: false,
        xbaFilename,
        error: `Unsupported binary format: ${filename}`,
        stderr: "",
        missingCac: null,
      };
    }

    const mergedCacheDir = join(tmpDir, "cache");
    await buildMergedCacheDir({
      targetDir: mergedCacheDir,
      cacheDir: opts.cacheDir,
      fallbackCacheDir: opts.fallbackCacheDir,
      extraCacFiles: opts.extraCacFiles,
    });

    const dbdRes = await runner.runDbd2asc(mergedCacheDir, uncompressedPath);
    if (dbdRes.code !== 0) {
      const missingCac = parseMissingCac(dbdRes.stderr);
      return {
        ok: false,
        xbaFilename,
        error:
          `dbd2asc failed with exit code ${dbdRes.code}: ${dbdRes.stderr.trim() || "unknown error"}`,
        stderr: dbdRes.stderr,
        missingCac,
      };
    }

    if (!hasValidDbdAscHeader(dbdRes.stdout)) {
      const missingCac = parseMissingCac(dbdRes.stderr);
      return {
        ok: false,
        xbaFilename,
        error: dbdRes.stdout.byteLength === 0
          ? `dbd2asc produced empty output for ${filename}`
          : `dbd2asc output missing '${DBD_ASC_HEADER_PREFIX}' header for ${filename}`,
        stderr: dbdRes.stderr,
        missingCac,
      };
    }

    return {
      ok: true,
      xbaFilename,
      content: dbdRes.stdout,
      sha256: sha256Hex(dbdRes.stdout),
      byteSize: dbdRes.stdout.byteLength,
    };
  } finally {
    await Deno.remove(tmpDir, { recursive: true }).catch(() => {});
  }
}
