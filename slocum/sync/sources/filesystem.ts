import { createHash } from "node:crypto";
import { join } from "node:path";
import {
  fileExtensionLower,
  formatFromFilename,
  isConvertibleBinary,
} from "../transforms.ts";
import type { FileFormat, LogOffsetRecord } from "../types.ts";

export interface FromGliderFile {
  glider: string;
  filename: string;
  sourcePath: string;
  format: FileFormat;
  sha256: string;
  byteSize: number;
  mtimeIso: string;
  isBinary: boolean;
  isCac: boolean;
}

export interface ScanFromGliderOptions {
  since?: string;
  until?: string;
  includeOther?: boolean;
}

export interface ScanAllFromGliderOptions extends ScanFromGliderOptions {
  glider?: string;
}

export interface LogFileEntry {
  glider: string;
  filename: string;
  sourcePath: string;
  inode: string | null;
  byteSize: number;
  mtimeIso: string;
}

export interface LogIncrement {
  glider: string;
  filename: string;
  sourcePath: string;
  inode: string | null;
  mtimeIso: string;
  byteSize: number;
  byteOffsetStart: number;
  byteOffsetEnd: number;
  lineCount: number;
  sha256: string;
  appendedBytes: Uint8Array;
  resetDetected: boolean;
}

const KNOWN_FROM_GLIDER_EXTS = new Set([
  ".sbd",
  ".tbd",
  ".dbd",
  ".ebd",
  ".scd",
  ".tcd",
  ".dcd",
  ".ecd",
  ".cac",
]);

export function sha256Hex(data: Uint8Array | string): string {
  const hash = createHash("sha256");
  hash.update(data);
  return hash.digest("hex");
}

export async function computeFileSha256(filePath: string): Promise<string> {
  const file = await Deno.open(filePath, { read: true });
  const hash = createHash("sha256");
  try {
    const buf = new Uint8Array(64 * 1024);
    while (true) {
      const n = await file.read(buf);
      if (n === null) break;
      if (n > 0) {
        hash.update(buf.subarray(0, n));
      }
    }
    return hash.digest("hex");
  } finally {
    file.close();
  }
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

export function formatInode(stat: Deno.FileInfo): string | null {
  if (stat.dev !== null && stat.ino !== null) {
    return `${stat.dev}:${stat.ino}`;
  }
  return null;
}

export async function discoverGliders(
  dockserverRoot: string,
  gliderFilter?: string,
): Promise<string[]> {
  const rootStat = await statOrNull(dockserverRoot);
  if (!rootStat || !rootStat.isDirectory) {
    return [];
  }

  if (gliderFilter) {
    const targetStat = await statOrNull(join(dockserverRoot, gliderFilter));
    return targetStat && targetStat.isDirectory ? [gliderFilter] : [];
  }

  const gliders: string[] = [];
  for await (const entry of Deno.readDir(dockserverRoot)) {
    if (entry.name.startsWith(".")) continue;
    const entryStat = await statOrNull(join(dockserverRoot, entry.name));
    if (entryStat?.isDirectory) {
      gliders.push(entry.name);
    }
  }

  gliders.sort();
  return gliders;
}

export async function scanFromGliderDir(
  dockserverRoot: string,
  glider: string,
  opts: ScanFromGliderOptions = {},
): Promise<FromGliderFile[]> {
  const fromGliderDir = join(dockserverRoot, glider, "from-glider");
  const dirStat = await statOrNull(fromGliderDir);
  if (!dirStat || !dirStat.isDirectory) {
    return [];
  }

  const sinceMs = opts.since ? Date.parse(opts.since) : null;
  const untilMs = opts.until ? Date.parse(opts.until) : null;

  const files: FromGliderFile[] = [];
  for await (const entry of Deno.readDir(fromGliderDir)) {
    if (entry.name.startsWith(".")) continue;
    const ext = fileExtensionLower(entry.name);
    if (!opts.includeOther && !KNOWN_FROM_GLIDER_EXTS.has(ext)) {
      continue;
    }

    const fullPath = join(fromGliderDir, entry.name);
    const stat = await statOrNull(fullPath);
    if (!stat || !stat.isFile) continue;

    const mtimeMs = stat.mtime ? stat.mtime.getTime() : Date.now();
    if (sinceMs !== null && mtimeMs < sinceMs) continue;
    if (untilMs !== null && mtimeMs > untilMs) continue;

    const mtimeIso = new Date(mtimeMs).toISOString();
    const sha256 = await computeFileSha256(fullPath);
    const format = formatFromFilename(entry.name);

    files.push({
      glider,
      filename: entry.name,
      sourcePath: fullPath,
      format: (format === "other" ? "dinkum_binary" : format) as FileFormat,
      sha256,
      byteSize: stat.size,
      mtimeIso,
      isBinary: isConvertibleBinary(entry.name),
      isCac: ext === ".cac",
    });
  }

  files.sort((a, b) => {
    if (a.mtimeIso !== b.mtimeIso) {
      return a.mtimeIso < b.mtimeIso ? -1 : 1;
    }
    return a.filename < b.filename ? -1 : a.filename > b.filename ? 1 : 0;
  });

  return files;
}

export async function scanAllFromGlider(
  dockserverRoot: string,
  opts: ScanAllFromGliderOptions = {},
): Promise<FromGliderFile[]> {
  const gliders = await discoverGliders(dockserverRoot, opts.glider);
  const all: FromGliderFile[] = [];
  for (const glider of gliders) {
    const items = await scanFromGliderDir(dockserverRoot, glider, opts);
    all.push(...items);
  }
  return all;
}

export async function scanLogsDir(
  dockserverRoot: string,
  glider: string,
): Promise<LogFileEntry[]> {
  const logsDir = join(dockserverRoot, glider, "logs");
  const dirStat = await statOrNull(logsDir);
  if (!dirStat || !dirStat.isDirectory) {
    return [];
  }

  const entries: LogFileEntry[] = [];
  for await (const entry of Deno.readDir(logsDir)) {
    if (entry.name.startsWith(".")) continue;
    if (fileExtensionLower(entry.name) !== ".log") continue;

    const fullPath = join(logsDir, entry.name);
    const stat = await statOrNull(fullPath);
    if (!stat || !stat.isFile) continue;

    const mtimeIso = (stat.mtime ?? new Date()).toISOString();
    entries.push({
      glider,
      filename: entry.name,
      sourcePath: fullPath,
      inode: formatInode(stat),
      byteSize: stat.size,
      mtimeIso,
    });
  }

  entries.sort((a, b) => {
    if (a.mtimeIso !== b.mtimeIso) {
      return a.mtimeIso < b.mtimeIso ? -1 : 1;
    }
    return a.filename < b.filename ? -1 : a.filename > b.filename ? 1 : 0;
  });

  return entries;
}

export async function scanAllLogs(
  dockserverRoot: string,
  gliderFilter?: string,
): Promise<LogFileEntry[]> {
  const gliders = await discoverGliders(dockserverRoot, gliderFilter);
  const all: LogFileEntry[] = [];
  for (const glider of gliders) {
    const entries = await scanLogsDir(dockserverRoot, glider);
    all.push(...entries);
  }
  return all;
}

function countLines(bytes: Uint8Array): number {
  if (bytes.byteLength === 0) return 0;
  let count = 0;
  for (let i = 0; i < bytes.byteLength; i++) {
    if (bytes[i] === 10) {
      count += 1;
    }
  }
  if (bytes[bytes.byteLength - 1] !== 10) {
    count += 1;
  }
  return count;
}

export async function readLogIncrement(
  entry: LogFileEntry,
  prevOffset: LogOffsetRecord | null,
): Promise<LogIncrement | null> {
  let byteOffsetStart = 0;
  let resetDetected = false;

  if (prevOffset) {
    const inodeChanged =
      prevOffset.inode !== null &&
      entry.inode !== null &&
      prevOffset.inode !== entry.inode;
    const truncated = entry.byteSize < prevOffset.byte_offset;

    if (inodeChanged || truncated) {
      byteOffsetStart = 0;
      resetDetected = true;
    } else {
      byteOffsetStart = prevOffset.byte_offset;
    }
  }

  if (entry.byteSize <= byteOffsetStart) {
    return null;
  }

  const expectedLen = entry.byteSize - byteOffsetStart;
  const appendedBytes = new Uint8Array(expectedLen);
  const file = await Deno.open(entry.sourcePath, { read: true });
  let totalRead = 0;
  try {
    if (byteOffsetStart > 0) {
      await file.seek(byteOffsetStart, Deno.SeekMode.Start);
    }
    while (totalRead < expectedLen) {
      const n = await file.read(appendedBytes.subarray(totalRead));
      if (n === null) break;
      totalRead += n;
    }
  } finally {
    file.close();
  }

  if (totalRead === 0) {
    return null;
  }

  const slice = totalRead === expectedLen
    ? appendedBytes
    : appendedBytes.subarray(0, totalRead);
  const sha256 = await computeFileSha256(entry.sourcePath);

  return {
    glider: entry.glider,
    filename: entry.filename,
    sourcePath: entry.sourcePath,
    inode: entry.inode,
    mtimeIso: entry.mtimeIso,
    byteSize: entry.byteSize,
    byteOffsetStart,
    byteOffsetEnd: byteOffsetStart + slice.byteLength,
    lineCount: countLines(slice),
    sha256,
    appendedBytes: slice,
    resetDetected,
  };
}
