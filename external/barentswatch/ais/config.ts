const id = Deno.env.get("BW_AIS_ID") ?? "";
const secret = Deno.env.get("BW_AIS_SECRET") ?? "";
const scope = "ais";
const url = "https://id.barentswatch.no/connect/token";
export const aisAuthConfig = { id, secret, scope, url } as const;
