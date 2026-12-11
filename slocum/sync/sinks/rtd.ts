import { basename } from "node:path";
import { normalizeRtdUrl, redactUrlCredentials } from "../config.ts";
import type { StateStore } from "../state.ts";
import type {
  EventSink,
  OutboxRecord,
  RtdEvent,
  SinkResult,
  Substream,
  XbaArtifact,
  XbaSink,
} from "../types.ts";

export interface RtdSinkOptions {
  rtdUrl: string;
  rtdUser?: string;
  rtdPassword?: string;
  fetchImpl?: typeof fetch;
  timeoutMs?: number;
}

export interface FlushOutboxOptions {
  dryRun?: boolean;
  force?: boolean;
  glider?: string;
  limit?: number;
  maxAttempts?: number;
  nowIso?: string;
}

export interface FlushOutboxSummary {
  attempted: number;
  delivered: number;
  failed: number;
  deadLettered: number;
  skippedDryRun: boolean;
  pendingReady: number;
}

const DEFAULT_HTTP_TIMEOUT_MS = 30_000;
const DEFAULT_MAX_OUTBOX_ATTEMPTS = 20;
const MAX_RATE_LIMIT_WAITS_PER_ITEM = 5;
const MAX_RATE_LIMIT_SLEEP_SECONDS = 120;

function parseRetryAfterSeconds(
  response: Response,
  responseText: string,
): number | undefined {
  const header = response.headers.get("retry-after");
  if (header) {
    const n = Number(header.trim());
    if (Number.isFinite(n) && n >= 0) return Math.ceil(n);
  }
  try {
    const body = JSON.parse(responseText) as {
      retryAfterSeconds?: unknown;
      error?: { retryAfterSeconds?: unknown };
    };
    const raw = body?.error?.retryAfterSeconds ?? body?.retryAfterSeconds;
    const n = Number(raw);
    if (Number.isFinite(n) && n >= 0) return Math.ceil(n);
  } catch {
    // non-JSON response body
  }
  return undefined;
}

function encodeBase64Utf8(value: string): string {
  const bytes = new TextEncoder().encode(value);
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

export function sanitizeRtdError(
  message: string,
  rtdPassword?: string,
  rtdUser?: string,
): string {
  let out = redactUrlCredentials(message);
  if (rtdPassword) {
    out = out.split(rtdPassword).join("***");
    const basicToken = rtdUser !== undefined
      ? encodeBase64Utf8(`${rtdUser}:${rtdPassword}`)
      : null;
    if (basicToken) {
      out = out.split(basicToken).join("***");
    }
  }
  return out;
}

export class RtdSink implements EventSink, XbaSink {
  readonly name = "rtd";
  readonly rtdUrl: string;
  private readonly rtdUser: string;
  private readonly rtdPassword: string;
  private readonly authHeader: string | null;
  private readonly fetchImpl: typeof fetch;
  private readonly timeoutMs: number;

  constructor(opts: RtdSinkOptions) {
    this.rtdUrl = normalizeRtdUrl(opts.rtdUrl);
    this.rtdUser = opts.rtdUser ?? "";
    this.rtdPassword = opts.rtdPassword ?? "";
    this.authHeader = this.rtdUser || this.rtdPassword
      ? `Basic ${encodeBase64Utf8(`${this.rtdUser}:${this.rtdPassword}`)}`
      : null;
    this.fetchImpl = opts.fetchImpl ?? fetch;
    this.timeoutMs = opts.timeoutMs ?? DEFAULT_HTTP_TIMEOUT_MS;
  }

  supports(_substream: Substream): boolean {
    return true;
  }

  private buildHeaders(contentType: string): HeadersInit {
    const headers: Record<string, string> = {
      "Content-Type": contentType,
    };
    if (this.authHeader) {
      headers["Authorization"] = this.authHeader;
    }
    return headers;
  }

  private async postPayload(
    endpoint: "/stream/slocum" | "/slocum/xba",
    contentType: "application/x-ndjson" | "text/plain",
    body: string | Uint8Array,
    count: number,
  ): Promise<SinkResult> {
    const targetUrl = `${this.rtdUrl}${endpoint}`;
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), this.timeoutMs);

    try {
      const requestBody: BodyInit = typeof body === "string"
        ? body
        : new Uint8Array(body);

      const response = await this.fetchImpl(targetUrl, {
        method: "POST",
        headers: this.buildHeaders(contentType),
        body: requestBody,
        signal: controller.signal,
      });

      const responseText = await response.text().catch(() => "");
      if (response.ok) {
        return {
          sink: this.name,
          ok: true,
          httpStatus: response.status,
          count,
        };
      }

      // RTD /slocum/xba returns 409 Conflict when the file is already ingested.
      if (endpoint === "/slocum/xba" && response.status === 409) {
        return {
          sink: this.name,
          ok: true,
          httpStatus: response.status,
          count,
        };
      }

      const snippet = responseText.trim().slice(0, 300);
      const rawErr = snippet
        ? `HTTP ${response.status} ${response.statusText}: ${snippet}`
        : `HTTP ${response.status} ${response.statusText}`.trim();

      const retryAfterSeconds = response.status === 429
        ? (parseRetryAfterSeconds(response, responseText) ?? 15)
        : undefined;
      const permanent = endpoint === "/slocum/xba" &&
        response.status === 400 &&
        responseText.includes("No XBA data");

      return {
        sink: this.name,
        ok: false,
        httpStatus: response.status,
        error: sanitizeRtdError(rawErr, this.rtdPassword, this.rtdUser),
        count,
        retryAfterSeconds,
        permanent,
      };
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      return {
        sink: this.name,
        ok: false,
        error: sanitizeRtdError(msg, this.rtdPassword, this.rtdUser),
        count,
      };
    } finally {
      clearTimeout(timer);
    }
  }

  async postRawNdjson(ndjsonText: string, eventCount?: number): Promise<SinkResult> {
    if (!ndjsonText || ndjsonText.trim().length === 0) {
      return { sink: this.name, ok: true, count: 0 };
    }
    const body = ndjsonText.endsWith("\n") ? ndjsonText : `${ndjsonText}\n`;
    const count = eventCount ??
      body.split("\n").filter((line) => line.trim().length > 0).length;
    return await this.postPayload(
      "/stream/slocum",
      "application/x-ndjson",
      body,
      count,
    );
  }

  async postRawXba(content: Uint8Array | string): Promise<SinkResult> {
    return await this.postPayload(
      "/slocum/xba",
      "text/plain",
      content,
      1,
    );
  }

  async sendEvents(events: RtdEvent[]): Promise<SinkResult> {
    if (events.length === 0) {
      return { sink: this.name, ok: true, count: 0 };
    }
    const ndjson = events.map((ev) => JSON.stringify(ev)).join("\n") + "\n";
    return await this.postRawNdjson(ndjson, events.length);
  }

  async sendXba(item: XbaArtifact): Promise<SinkResult> {
    return await this.postRawXba(item.content);
  }
}

async function deliverOutboxRow(
  row: OutboxRecord,
  rtdSink: RtdSink,
): Promise<SinkResult> {
  if (row.endpoint === "/stream/slocum") {
    let text = row.payload_text;
    if (text === null && row.payload_path) {
      try {
        text = await Deno.readTextFile(row.payload_path);
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return {
          sink: rtdSink.name,
          ok: false,
          error: `Unable to read NDJSON payload_path ${row.payload_path}: ${msg}`,
        };
      }
    }
    if (text === null) {
      return {
        sink: rtdSink.name,
        ok: false,
        error: `Outbox item ${row.id} (/stream/slocum) has no payload_text or payload_path`,
      };
    }
    return await rtdSink.postRawNdjson(text);
  }

  if (row.endpoint === "/slocum/xba") {
    let content: Uint8Array | string | null = null;
    if (row.payload_path) {
      try {
        content = await Deno.readFile(row.payload_path);
      } catch (err) {
        if (row.payload_text !== null) {
          content = row.payload_text;
        } else {
          const msg = err instanceof Error ? err.message : String(err);
          return {
            sink: rtdSink.name,
            ok: false,
            error: `Unable to read XBA payload_path ${basename(row.payload_path)}: ${msg}`,
          };
        }
      }
    } else if (row.payload_text !== null) {
      content = row.payload_text;
    }

    if (content === null) {
      return {
        sink: rtdSink.name,
        ok: false,
        error: `Outbox item ${row.id} (/slocum/xba) has no payload_path or payload_text`,
      };
    }

    return await rtdSink.postRawXba(content);
  }

  return {
    sink: rtdSink.name,
    ok: false,
    error: `Unsupported outbox endpoint: ${row.endpoint}`,
  };
}

export async function flushOutbox(
  state: StateStore,
  rtdSink: RtdSink,
  options: FlushOutboxOptions = {},
): Promise<FlushOutboxSummary> {
  const dryRun = options.dryRun ?? state.dryRun;
  const maxAttempts = options.maxAttempts ?? DEFAULT_MAX_OUTBOX_ATTEMPTS;

  if (dryRun) {
    const ready = state.getReadyOutbox({
      force: options.force,
      glider: options.glider,
      limit: options.limit,
      nowIso: options.nowIso,
    });
    return {
      attempted: 0,
      delivered: 0,
      failed: 0,
      deadLettered: 0,
      skippedDryRun: true,
      pendingReady: ready.length,
    };
  }

  let attempted = 0;
  let delivered = 0;
  let failed = 0;
  let deadLettered = 0;
  const seenIds = new Set<string>();
  const batchLimit = options.limit ?? 500;

  while (true) {
    const remainingLimit = options.limit !== undefined
      ? Math.max(0, options.limit - attempted)
      : batchLimit;
    if (remainingLimit === 0) break;

    const candidates = state.getReadyOutbox({
      force: options.force,
      glider: options.glider,
      limit: remainingLimit,
      nowIso: options.nowIso,
    });

    const batch = candidates.filter((row) => !seenIds.has(row.id));
    if (batch.length === 0) {
      break;
    }

    for (const row of batch) {
      seenIds.add(row.id);
      attempted += 1;

      let result = await deliverOutboxRow(row, rtdSink);
      let rateLimitWaits = 0;
      while (
        !result.ok &&
        result.httpStatus === 429 &&
        rateLimitWaits < MAX_RATE_LIMIT_WAITS_PER_ITEM
      ) {
        rateLimitWaits += 1;
        const sleepSec = Math.min(
          Math.max(1, (result.retryAfterSeconds ?? 15) + 1),
          MAX_RATE_LIMIT_SLEEP_SECONDS,
        );
        console.error(
          `[outbox] rate-limited (429) on ${row.endpoint}; sleeping ${sleepSec}s before retry (${rateLimitWaits}/${MAX_RATE_LIMIT_WAITS_PER_ITEM})`,
        );
        await new Promise((r) => setTimeout(r, sleepSec * 1000));
        result = await deliverOutboxRow(row, rtdSink);
      }

      if (result.ok) {
        state.markOutboxDelivered(row.id, result.httpStatus ?? 200);
        delivered += 1;
        if (delivered === 1 || delivered % 25 === 0) {
          console.error(
            `[outbox] delivered=${delivered} failed=${failed} attempted=${attempted} last=${row.endpoint} (${result.httpStatus ?? 200})`,
          );
        }
      } else {
        const effectiveMaxAttempts = result.permanent ? 1 : maxAttempts;
        const nextAttempts = row.attempts + 1;
        state.markOutboxFailed(
          row.id,
          result.httpStatus ?? null,
          result.error ?? "RTD delivery failed",
          effectiveMaxAttempts,
        );
        failed += 1;
        if (nextAttempts >= effectiveMaxAttempts) {
          deadLettered += 1;
        }
        if (failed <= 10 || failed % 25 === 0) {
          const label = row.payload_path ? basename(row.payload_path) : row.id;
          console.error(
            `[outbox] FAIL #${failed} ${row.endpoint} ${label}: ${result.error ?? "RTD delivery failed"}`,
          );
        }
      }
    }

    if (options.limit !== undefined || candidates.length < remainingLimit) {
      break;
    }
  }

  return {
    attempted,
    delivered,
    failed,
    deadLettered,
    skippedDryRun: false,
    pendingReady: 0,
  };
}
