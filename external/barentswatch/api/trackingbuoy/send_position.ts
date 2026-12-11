import type { BwBuoyMessage, SlocumGeoMessage } from "./types.ts";
import { postJson } from "../../http.ts";
import { kvListOfSlocumGeoMessagesFromNowMinusDuration } from "./kv.ts";
import { config } from "./config.ts";

const bwBuoyMessageFromSlocumMessage = (
  { platform, time, latitude, longitude }: SlocumGeoMessage,
  vendorId: string,
) => ({
  vendorId,
  latitude,
  longitude,
  messageTime: time.toJSON(),
  vendorBuoyId: platform,
} satisfies BwBuoyMessage);

const pointFromSurfaceMovement = (
  m: {
    name: string;
    // gps_date_time: 2026-03-20T03:15:34.310Z,
    // gps_lat: 7020.068,
    // gps_lon: 1516.507,
    // gps_valid: true,
    // creation_date_time: 2026-03-20T03:24:12.918Z,
    // dock_server_connection_id: "1971",
    // log_file_path: "sl_936_20260320T031628_network_net_0.log",
    // deployment: string;
  },
) => {
  const { x, ...properties } = m;
  const geometry = { coordinates: [], type: "Point" };
  return ({ type: "Feature", geometry, properties });
};

const postTrackingBuoyMessage = async (
  message: BwBuoyMessage,
  token?: string,
) =>
  await postJson(
    new URL("/bwapi/v1/trackingbuoys/messages", config.base),
    message,
    token,
  );

const sendLastSlocumMessage = async (platform: string, vendorId: string) => {
  const list = await kvListOfSlocumGeoMessagesFromNowMinusDuration({
    platform,
    duration: Temporal.Duration.from("P3D"),
    limit: 1,
    reverse: true,
  });
  for await (const { value } of list) {
    console.warn(platform, value.time);
    const bwm = bwBuoyMessageFromSlocumMessage(value, vendorId);
    const res = await postTrackingBuoyMessage(bwm);
    console.warn(res, bwm);
  }
};

// $ deno run --unstable-kv -EN --env-file external/barentswatch/api/trackingbuoy/send_position.ts
if (import.meta.main) {
  ["sl_936", "sl_1236"].map((platform) =>
    sendLastSlocumMessage(platform, "akvaplan-niva")
  );
}
