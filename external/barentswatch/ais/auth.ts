import { getToken } from "../auth.ts";
import { aisAuthConfig } from "./config.ts";

export const getAisTokenMessage = async () => await getToken(aisAuthConfig);

export const getAisToken = async () =>
  (await getAisTokenMessage())?.access_token;
