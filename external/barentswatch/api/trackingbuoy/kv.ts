// const xba_file_meta0 = "slocum_file_meta";

import type { SlocumGeoMessage } from "./types.ts";

export const kvListOfSlocumGeoMessagesFromNowMinusDuration = async (
  {
    platform,
    now = Temporal.Now.zonedDateTimeISO("UTC").add("P1D"),
    duration,
    limit,
    reverse = true,
  }: {
    platform: string;
    duration: Temporal.Duration;
    now?: Temporal.ZonedDateTime;
    limit?: number;
    reverse?: boolean;
  },
) => {
  const before = now.subtract(duration);
  const start = ["slocum_geo", platform, before.year, before.month, before.day];

  const end = ["slocum_geo", platform, now.year, now.month, now.day];

  const kv = await Deno.openKv(Deno.env.get("RTD_KV"));
  return kv.list<SlocumGeoMessage>({ start, end }, { limit, reverse });
};

const list = async ({
  platform,
  duration,
  limit = 1,
}: {
  platform: string;
  duration: Temporal.Duration;
  limit?: number;
}) => {
  const list = await kvListOfSlocumGeoMessagesFromNowMinusDuration({
    platform,
    duration,
    limit,
    reverse: true,
  });
  let n = 0;
  for await (const { value } of list) {
    console.warn(++n, platform, value.time);
  }
};

if (import.meta.main) {
  const [platform, dur, lim] = Deno.args;
  const duration = Temporal.Duration.from(dur ?? "P1M");
  const limit = lim ? Number(lim) : 1;
  list({ platform, duration, limit });
}
