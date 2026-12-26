import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";
import { handle, TOKEN_RULES } from "../../supabase/functions/waktu-kedai/handler.ts";

const { SignJWT, generateKeyPair, jwtVerify } = createRequire(new URL("../../functions/package.json", import.meta.url))("jose");
const real = await generateKeyPair("RS256"), other = await generateKeyPair("RS256");
const week = Array(7).fill([[600, 1320]]);

function token({ key = real.privateKey, iss = TOKEN_RULES.issuer, aud = TOKEN_RULES.audience, exp = "1h", provider = "google.com", sub = "uid-1" } = {}) {
  return new SignJWT({ firebase: { sign_in_provider: provider } }).setProtectedHeader({ alg: "RS256" })
    .setIssuer(iss).setAudience(aud).setSubject(sub).setIssuedAt().setExpirationTime(exp).sign(key);
}
async function send({ auth, body = { placeId: "src-1", hours: week }, method = "POST", db = () => Response.json({ place_id: "src-1", answers: 1 }) } = {}) {
  const calls = [];
  const res = await handle(new Request("https://x.test/waktu-kedai", {
    method, headers: { authorization: auth ?? `Bearer ${await token()}` },
    ...(method === "POST" ? { body: typeof body === "string" ? body : JSON.stringify(body) } : {}),
  }), {
    verify: async (t) => (await jwtVerify(t, real.publicKey, TOKEN_RULES)).payload,
    submit: async (args) => { calls.push(args); return db(); },
  });
  return { status: res.status, body: await res.json(), calls };
}

test("a signed-in answer reaches the database under the token's own account", async () => {
  const r = await send({ body: { placeId: "src-1", hours: week, p_uid: "orang-lain", uid: "orang-lain" } });
  assert.equal(r.status, 200);
  assert.equal(r.body.answers, 1);
  assert.deepEqual(r.calls, [{ p_uid: "uid-1", p_place_id: "src-1", p_hours: week }]);
});

test("nothing is written without a genuine sign-in", async () => {
  const bad = ["", "Bearer x", `Basic ${await token()}`, `Bearer ${await token({ key: other.privateKey })}`, `Bearer ${await token({ iss: "https://securetoken.google.com/lain" })}`,
    `Bearer ${await token({ aud: "lain" })}`, `Bearer ${await token({ exp: 1_700_000_000 })}`, `Bearer ${await token({ provider: "anonymous" })}`, `Bearer ${await token({ sub: "" })}`,
    `Bearer ${Buffer.from('{"alg":"none"}').toString("base64url")}.${Buffer.from(JSON.stringify({ iss: TOKEN_RULES.issuer, aud: TOKEN_RULES.audience, sub: "u", exp: 9e9 })).toString("base64url")}.`];
  for (const auth of bad) {
    const r = await send({ auth });
    assert.deepEqual([r.status, r.body, r.calls], [401, { error: "sign_in" }, []], auth.slice(0, 40));
  }
});

test("malformed requests stop here", async () => {
  for (const body of ["{", "null", "[]", "{}", { placeId: 1, hours: week }, { placeId: "", hours: week }, { placeId: "x".repeat(257), hours: week }, { placeId: "src-1", hours: "x" }, "x".repeat(2001)]) {
    const r = await send({ body });
    assert.deepEqual([r.status, r.calls], [400, []]);
  }
  assert.equal((await send({ method: "GET" })).status, 405);
});

test("database answers become plain codes, and nothing internal leaks", async () => {
  const cases = { own_data_hours_invalid: [400, "invalid"], own_data_hours_blocked: [403, "blocked"], own_data_hours_unavailable: [404, "unavailable"], own_data_hours_limit: [429, "limit"], "secret detail": [503, "try_again"] };
  const log = console.error; console.error = () => {};
  try {
    for (const [message, [status, error]] of Object.entries(cases)) {
      const r = await send({ db: () => Response.json({ message }, { status: 400 }) });
      assert.deepEqual([r.status, r.body], [status, { error }]);
    }
    assert.equal((await send({ db: () => { throw new Error("down"); } })).status, 503);
  } finally { console.error = log; }
});
