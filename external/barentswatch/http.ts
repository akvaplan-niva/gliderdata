import { createAuthorizationHeader } from "./auth.ts";

export const getJson = async <T>(
  url: URL | string,
  token?: string,
) => {
  const headers = await createAuthorizationHeader({ token, scope: "api" });
  const res = await fetch(url, { headers });

  if (res.ok) {
    return await res.json() as T;
  } else {
    console.error(res);
  }
};

export const postJson = async <T>(
  url: URL | string,
  message: T,
  token?: string,
) => {
  const headers = new Headers(
    await createAuthorizationHeader({ token, scope: "api" }),
  );
  headers.append("content-type", "application/json");

  const res = await fetch(url, {
    method: "POST",
    headers,
    body: JSON.stringify(message),
  });
  if (res.ok) {
    console.warn(res.status, res.statusText);
    return await res.text();
  } else {
    console.error(res);
  }
};
