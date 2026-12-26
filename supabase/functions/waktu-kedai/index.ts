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

Deno.serve((req) =>
  handle(req, {
    verify: async (token) => (await jwtVerify(token, keys, TOKEN_RULES)).payload,
    submit: (args) =>
      fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/own_data_hours_submit_v1`, {
        method: "POST",
        headers,
        body: JSON.stringify(args),
        signal: AbortSignal.timeout(8000),
      }),
  })
);
