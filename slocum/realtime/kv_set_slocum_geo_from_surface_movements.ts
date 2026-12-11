import { surfaceMovements } from "slocum-ts/db/surface_movements.ts";
import { SlocumGeoMessage } from "slocum-ts/types.ts";
import { decimalDegreesFromNmea } from "slocum-ts/nmea.ts";

export const kvNmotYetSetSlocumGeoFromSurfaceMovements = async ({
  platform,
  log_file_path,
  limit,
  now = Temporal.Now.zonedDateTimeISO("UTC").add("P1D"),
  timeframe = Temporal.Duration.from("P2D"),
}: {
  platform: string;
  timeframe?: Temporal.Duration;
  now?: Temporal.ZonedDateTime;
}) => {
  const moves = await surfaceMovements({ platform, log_file_path, limit });
  const kv = await Deno.openKv(Deno.env.get("RTD_KV"));

  const before = now.subtract(timeframe);
  const start = ["slocum_geo", platform, before.year, before.month, before.day];
  const end = ["slocum_geo", platform, now.year, now.month, now.day];
  console.warn({ start, end, before, timeframe });
  const known = new Map();
  let c = 0;
  for await (
    const { value } of kv.list<SlocumGeoMessage>({ start, end }, {
      reverse: true,
      limit: 5,
    })
  ) {
    console.warn("KV", ++c, pointFromSlocumGeo(value));
  }
  let i = 0;
  for (const m of moves) {
    const p = pointFromSurfaceMovement(m, i++);
    const { properties } = p;
    console.warn("DB", p);
  }
};

const pointFromSlocumGeo = (sg: SlocumGeoMessage) => {
  const { time, platform, longitude, latitude } = sg;
  const properties = { time, platform };
  const coordinates = [longitude, latitude];
  return { properties, coordinates };
};

const pointFromSurfaceMovement = (
  m: {
    name: string;
    gps_date_time: Date;
    // gps_lat: 7020.068,
    // gps_lon: 1516.507,
    // gps_valid: true,
    // creation_date_time: 2026-03-20T03:24:12.918Z,
    // dock_server_connection_id: "1971",
    // log_file_path: "sl_936_20260320T031628_network_net_0.log",
    // deployment: string;
  },
  i: number,
) => {
  const { gps_lat, gps_lon, gps_date_time, ...rest } = m;

  // rest:
  // name: "sl_936",
  // id: "2690",
  // gps_invalid_reason: null,
  // gps_valid: true,
  // creation_date_time: 2026-03-27T15:59:28.854Z,
  // dock_server_connection_id: "2102",
  // log_file_path: "sl_936_20260327T165924_network_net_0.log",
  // deployment: "sl_936-2026-03-13T11:02"

  const lon = decimalDegreesFromNmea(gps_lon);
  const lat = decimalDegreesFromNmea(gps_lat);
  const time = gps_date_time;
  const geometry = { coordinates: [lon, lat], type: "Point" };
  const properties = { time, ...rest, i };
  return ({ type: "Feature", geometry, properties });
};

if (import.meta.main) {
  const [platform, log_file_path] = Deno.args;
  kvNmotYetSetSlocumGeoFromSurfaceMovements({
    platform,
    log_file_path,
    limit: 10,
  });
}
