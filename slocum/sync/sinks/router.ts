import { type StagedEventsBatch, stageEventsNdjson } from "../staging.ts";
import type {
  EventSink,
  RtdEvent,
  SinkResult,
  Substream,
  XbaArtifact,
  XbaSink,
} from "../types.ts";

export interface StagingSinkOptions {
  stagingRoot: string;
  streamOrBatch?: string;
}

export class StagingSink implements EventSink {
  readonly name = "staging";
  readonly stagingRoot: string;
  readonly streamOrBatch: string;

  constructor(opts: StagingSinkOptions) {
    this.stagingRoot = opts.stagingRoot;
    this.streamOrBatch = opts.streamOrBatch ?? "events";
  }

  supports(_substream: Substream): boolean {
    return true;
  }

  async stageEvents(
    events: RtdEvent[],
    streamOrBatch?: string,
  ): Promise<StagedEventsBatch[]> {
    return await stageEventsNdjson({
      stagingRoot: this.stagingRoot,
      streamOrBatch: streamOrBatch ?? this.streamOrBatch,
      events,
    });
  }

  async sendEvents(
    events: RtdEvent[],
    streamOrBatch?: string,
  ): Promise<SinkResult> {
    if (events.length === 0) {
      return { sink: this.name, ok: true, count: 0 };
    }
    try {
      await this.stageEvents(events, streamOrBatch);
      return {
        sink: this.name,
        ok: true,
        count: events.length,
      };
    } catch (err) {
      return {
        sink: this.name,
        ok: false,
        error: err instanceof Error ? err.message : String(err),
        count: events.length,
      };
    }
  }
}

export interface SinkRouterOptions {
  eventSinks?: EventSink[];
  xbaSinks?: XbaSink[];
}

/**
 * Pluggable router for structured events and XBA artifacts.
 * In v1, RTD and local R2 staging are registered; future sinks (e.g. BarentsWatch
 * GPS sink) can be registered without modifying stream ingestion or transforms.
 */
export class SinkRouter {
  private readonly eventSinks: EventSink[];
  private readonly xbaSinks: XbaSink[];

  constructor(opts: SinkRouterOptions = {}) {
    this.eventSinks = [...(opts.eventSinks ?? [])];
    this.xbaSinks = [...(opts.xbaSinks ?? [])];
  }

  registerEventSink(sink: EventSink): void {
    this.eventSinks.push(sink);
  }

  registerXbaSink(sink: XbaSink): void {
    this.xbaSinks.push(sink);
  }

  getEventSinks(substream?: Substream): EventSink[] {
    if (!substream) {
      return [...this.eventSinks];
    }
    return this.eventSinks.filter((sink) => sink.supports(substream));
  }

  getXbaSinks(): XbaSink[] {
    return [...this.xbaSinks];
  }

  async dispatchEvents(events: RtdEvent[]): Promise<SinkResult[]> {
    if (events.length === 0) {
      return [];
    }

    const results: SinkResult[] = [];
    for (const sink of this.eventSinks) {
      const matching = events.filter((ev) => sink.supports(ev.substream));
      if (matching.length === 0) {
        continue;
      }
      try {
        results.push(await sink.sendEvents(matching));
      } catch (err) {
        results.push({
          sink: sink.name,
          ok: false,
          error: err instanceof Error ? err.message : String(err),
          count: matching.length,
        });
      }
    }
    return results;
  }

  async dispatchXba(item: XbaArtifact): Promise<SinkResult[]> {
    const results: SinkResult[] = [];
    for (const sink of this.xbaSinks) {
      try {
        results.push(await sink.sendXba(item));
      } catch (err) {
        results.push({
          sink: sink.name,
          ok: false,
          error: err instanceof Error ? err.message : String(err),
          count: 1,
        });
      }
    }
    return results;
  }
}

export function createDefaultSinkRouter(opts: {
  stagingRoot: string;
  rtdSink?: (EventSink & XbaSink) | null;
  includeRtdDirect?: boolean;
  extraEventSinks?: EventSink[];
  extraXbaSinks?: XbaSink[];
}): SinkRouter {
  const eventSinks: EventSink[] = [
    new StagingSink({ stagingRoot: opts.stagingRoot }),
    ...(opts.includeRtdDirect && opts.rtdSink ? [opts.rtdSink] : []),
    ...(opts.extraEventSinks ?? []),
  ];
  const xbaSinks: XbaSink[] = [
    ...(opts.includeRtdDirect && opts.rtdSink ? [opts.rtdSink] : []),
    ...(opts.extraXbaSinks ?? []),
  ];
  return new SinkRouter({ eventSinks, xbaSinks });
}
