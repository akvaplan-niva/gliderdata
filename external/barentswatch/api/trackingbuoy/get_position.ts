import { config } from "./config.ts";
import { getJson } from "../../http.ts";

const getLatestTrackingBuoyMessages = async () =>
  await getJson(
    new URL("/bwapi/v1/trackingbuoys/messages/latest", config.base),
  );

if (import.meta.main) {
  const latest = await getLatestTrackingBuoyMessages();
  console.warn(latest);
}
