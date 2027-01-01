import { createRemoteJWKSet, jwtVerify } from "jose";
import { handle, TOKEN_RULES } from "./handler.ts";

// Public keys only: they prove that a sign-in token is genuine.
const keys = createRemoteJWKSet(
  new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"),
);

// Both are provided to every Edge Function by Supabase itself.
const key: string = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}").default ??
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const headers: Record<string, string> = { apikey: key, "content-type": "application/json" };
if (key.startsWith("ey")) headers.authorization = `Bearer ${key}`;

const url = Deno.env.get("SUPABASE_URL");
// The photo store wants the key in both places.
const photos = { apikey: key, authorization: `Bearer ${key}` };

Deno.serve((req) =>
  handle(req, {
    verify: async (token) => (await jwtVerify(token, keys, TOKEN_RULES)).payload,
    rpc: (name, args) =>
      fetch(`${url}/rest/v1/rpc/${name}`, {
        method: "POST",
        headers,
        body: JSON.stringify(args),
        signal: AbortSignal.timeout(8000),
      }),
    // Every photo has its own address for ever, so phones may keep it a year.
    store: (path, bytes, type) =>
      fetch(`${url}/storage/v1/object/threads/${path}`, {
        method: "POST",
        headers: { ...photos, "content-type": type, "cache-control": "max-age=31536000" },
        body: bytes as BodyInit,
        signal: AbortSignal.timeout(20000),
      }),
    remove: (prefixes) =>
      fetch(`${url}/storage/v1/object/threads`, {
        method: "DELETE",
        headers: { ...photos, "content-type": "application/json" },
        body: JSON.stringify({ prefixes }),
        signal: AbortSignal.timeout(8000),
      }),
    fetch: (address, init) => fetch(address, { ...init, redirect: "error", signal: AbortSignal.timeout(15000) }),
  })
);
