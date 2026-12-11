import { encodeBase64 } from "jsr:@std/encoding/base64";
import type { BwScope, BwTokenMessage } from "./types.ts";

// {
//   "iss": "https://id.barentswatch.no",
//   "nbf": 1774196218,
//   "iat": 1774196218,
//   "exp": 1774199818,
//   "aud": "ais",
//   "scope": [
//     "ais"
//   ],
//   "client_id": "che@akvaplan.niva.no:akvaplan"
// }
export const isMaybeValidToken = (t: string, scope: string) =>
  t && t.length > 0 && scope;
export const getToken = async (
  {
    id,
    secret,
    url = "https://id.pilot.bwlab.no/connect/token",
    scope = "api",
    grant_type = "client_credentials",
  }: {
    id: string;
    secret: string;
    url: URL | string;
    scope: BwScope;
    grant_type?: "client_credentials";
  },
) => {
  const body = new URLSearchParams({ scope, grant_type });
  const headers = new Headers({
    authorization: "Basic " + encodeBase64(`${id}:${secret}`),
  });

  const req = new Request(url, {
    method: "POST",
    body,
    headers,
  });
  const res = await fetch(req);
  if (res.ok) {
    return await res.json() as BwTokenMessage;
  } else {
    console.error(res.status, res.statusText);
    console.error(await res.text());
  }
};

export const createAuthorizationHeader = async (
  { token, scope }: { token?: string; scope: BwScope },
) => {
  if (token && isMaybeValidToken(token, scope)) {
    return { authorization: `Bearer ${token}` };
  }
  const id = Deno.env.get("BW_CLIENT_ID") ?? "";
  const secret = Deno.env.get("BW_CLIENT_SECRET") ?? "";
  const tokenMessage = await getToken({ id, secret, scope });

  if (tokenMessage) {
    return { authorization: `Bearer ${tokenMessage.access_token}` };
  }
};

if (import.meta.main) {
  const [scope] = Deno.args;
}
