import { basename, dirname, join } from "node:path";
import { ulid } from "@std/ulid";
import { sha256Hex } from "./sources/filesystem.ts";
import { utcDateParts, utcIso } from "./transforms.ts";
import type { FileFormat, RtdEvent, StagingFormat } from "./types.ts";

export interface StagedArtifact {
  glider: string;
  format: StagingFormat;
  filename: string;
  relativePath: string;
  absolutePath: string;
  datePartition: string;
}

export interface StagedEventsBatch {
  glider: string;
  datePartition: string;
  filename: string;
  relativePath: string;
  absolutePath: string;
  sha256: string;
  count: number;
  ndjsonText: string;
}

function sanitizeSegment(value: string, label: string): string {
  const cleaned = basename(value).trim();
  if (!cleaned || cleaned === "." || cleaned === ".." || cleaned !== value) {
    throw new Error(`Invalid ${label} path segment: ${value}`);
  }
  return cleaned;
}

function makeTempPath(targetPath: string): string {
  const dir = dirname(targetPath);
  const base = basename(targetPath);
  return join(dir, `.tmp.${base}.${Deno.pid}.${ulid()}`);
}

export async function writeAtomicBytes(
  targetPath: string,
  data: Uint8Array,
): Promise<void> {
  await Deno.mkdir(dirname(targetPath), { recursive: true });
  const tmpPath = makeTempPath(targetPath);
  try {
    await Deno.writeFile(tmpPath, data);
    await Deno.rename(tmpPath, targetPath);
  } catch (err) {
    await Deno.remove(tmpPath).catch(() => {});
    throw err;
  }
}

export async function writeAtomicText(
  targetPath: string,
  text: string,
): Promise<void> {
  await writeAtomicBytes(targetPath, new TextEncoder().encode(text));
}

export async function copyAtomicFile(
  sourcePath: string,
  targetPath: string,
): Promise<void> {
  await Deno.mkdir(dirname(targetPath), { recursive: true });
  const tmpPath = makeTempPath(targetPath);
  try {
    await Deno.copyFile(sourcePath, tmpPath);
    await Deno.rename(tmpPath, targetPath);
  } catch (err) {
    await Deno.remove(tmpPath).catch(() => {});
    throw err;
  }
}

/**
 * Extract YYYY/MM/DD UTC date from dockserver log filename (`*_YYYYMMDDTHHMMSS_*`),
 * falling back to `fallbackTimeIso`.
 */
export function resolveLogPartitionIso(
  filename: string,
  fallbackTimeIso: string,
): string {
  const match = filename.match(/(\d{4})(\d{2})(\d{2})T\d{6}/);
  if (match) {
    const candidate = `${match[1]}-${match[2]}-${match[3]}T00:00:00.000Z`;
    if (Number.isFinite(Date.parse(candidate))) {
      return candidate;
    }
  }
  return utcIso(fallbackTimeIso) ?? new Date().toISOString();
}

export function buildStagedRelativePath(
  glider: string,
  format: StagingFormat,
  timestampIso: string,
  filename: string,
): { relativePath: string; datePartition: string } {
  const safeFilename = sanitizeSegment(filename, "filename");
  const { year, month, day } = utcDateParts(timestampIso);
  if (format === "cache") {
    return {
      relativePath: `cac/${safeFilename}`,
      datePartition: `${year}-${month}-${day}`,
    };
  }
  const safeGlider = sanitizeSegment(glider, "glider");
  return {
    relativePath: `${safeGlider}/${format}/${year}/${month}/${day}/${safeFilename}`,
    datePartition: `${year}-${month}-${day}`,
  };
}

export async function stageFileCopy(opts: {
  stagingRoot: string;
  glider: string;
  format: FileFormat;
  timestampIso: string;
  filename: string;
  sourcePath: string;
}): Promise<StagedArtifact> {
  const { relativePath, datePartition } = buildStagedRelativePath(
    opts.glider,
    opts.format,
    opts.timestampIso,
    opts.filename,
  );
  const absolutePath = join(opts.stagingRoot, relativePath);
  await copyAtomicFile(opts.sourcePath, absolutePath);
  return {
    glider: opts.glider,
    format: opts.format,
    filename: opts.filename,
    relativePath,
    absolutePath,
    datePartition,
  };
}

export async function stageBytes(opts: {
  stagingRoot: string;
  glider: string;
  format: StagingFormat;
  timestampIso: string;
  filename: string;
  content: Uint8Array;
}): Promise<StagedArtifact> {
  const { relativePath, datePartition } = buildStagedRelativePath(
    opts.glider,
    opts.format,
    opts.timestampIso,
    opts.filename,
  );
  const absolutePath = join(opts.stagingRoot, relativePath);
  await writeAtomicBytes(absolutePath, opts.content);
  return {
    glider: opts.glider,
    format: opts.format,
    filename: opts.filename,
    relativePath,
    absolutePath,
    datePartition,
  };
}

export async function stageEventsNdjson(opts: {
  stagingRoot: string;
  streamOrBatch: string;
  events: RtdEvent[];
}): Promise<StagedEventsBatch[]> {
  if (opts.events.length === 0) {
    return [];
  }

  const safeBatchLabel = opts.streamOrBatch
    .replace(/[^a-zA-Z0-9._-]+/g, "_")
    .replace(/^_+|_+$/g, "") || "events";

  const groups = new Map<string, { glider: string; datePartition: string; events: RtdEvent[] }>();

  for (const ev of opts.events) {
    const { year, month, day } = utcDateParts(ev.time);
    const datePartition = `${year}-${month}-${day}`;
    const key = `${ev.platform}\0${datePartition}`;
    let group = groups.get(key);
    if (!group) {
      group = { glider: ev.platform, datePartition, events: [] };
      groups.set(key, group);
    }
    group.events.push(ev);
  }

  const results: StagedEventsBatch[] = [];
  const sortedGroups = Array.from(groups.values()).sort((a, b) => {
    if (a.glider !== b.glider) return a.glider < b.glider ? -1 : 1;
    return a.datePartition < b.datePartition
      ? -1
      : a.datePartition > b.datePartition
      ? 1
      : 0;
  });

  for (const group of sortedGroups) {
    const sortedEvents = [...group.events].sort((a, b) => {
      if (a.time !== b.time) return a.time < b.time ? -1 : 1;
      if (a.substream !== b.substream) return a.substream < b.substream ? -1 : 1;
      if (a.platform !== b.platform) return a.platform < b.platform ? -1 : 1;
      const sa = a.source ?? "";
      const sb = b.source ?? "";
      if (sa !== sb) return sa < sb ? -1 : 1;
      const pa = JSON.stringify(a.payload);
      const pb = JSON.stringify(b.payload);
      return pa < pb ? -1 : pa > pb ? 1 : 0;
    });

    const ndjsonText = sortedEvents.map((ev) => JSON.stringify(ev)).join("\n") +
      "\n";
    const sha256 = sha256Hex(ndjsonText);
    const prefix12 = sha256.slice(0, 12);
    const filename =
      `${group.glider}_${safeBatchLabel}_${group.datePartition}_${prefix12}.ndjson`;
    const timestampIso = `${group.datePartition}T00:00:00.000Z`;
    const { relativePath } = buildStagedRelativePath(
      group.glider,
      "events",
      timestampIso,
      filename,
    );
    const absolutePath = join(opts.stagingRoot, relativePath);
    await writeAtomicText(absolutePath, ndjsonText);

    results.push({
      glider: group.glider,
      datePartition: group.datePartition,
      filename,
      relativePath,
      absolutePath,
      sha256,
      count: sortedEvents.length,
      ndjsonText,
    });
  }

  return results;
}
