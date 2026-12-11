import { BwAis } from "./types.ts";
import { getAisToken } from "./auth.ts";
import type { Feature, Point } from "geojson";

const getAisJson = async (path: string) => {
  const token = await getAisToken();
  if (token) {
    const headers = {
      authorization: `Bearer ${token}`,
    };
    const r = await fetch(path, { headers });
    if (r.ok) {
      return r.json();
    }
  }
};

const latestCombined = async () =>
  await getAisJson("https://live.ais.barentswatch.no/v1/latest/combined");

// const latestGeoJson = async () => {
//   const url =
//     "https://live.ais.barentswatch.no/v1/combined?modelType=Full&modelFormat=Geojson";
//   return await getAisJson(url);
// };

const latestPoints = async (): Promise<Feature<Point> | undefined> => {
  const latest = await latestCombined();
  return latest?.map(({ longitude, latitude, ...ais }: BwAis) => {
    const coordinates = [longitude, latitude];
    return {
      type: "Feature",
      geometry: { coordinates, type: "Point" },
      properties: { ...ais },
    } as Feature<Point>;
  });
};

if (import.meta.main) {
  const features = await latestPoints();
  const fc = { features, type: "FeatureCollection" };
  console.warn(fc);

  // Deno.writeTextFileSync(
  //   "/home/che/akvaplan-niva/owesome_deck/data/ais.json",
  //   JSON.stringify(fc),
  // );
}
