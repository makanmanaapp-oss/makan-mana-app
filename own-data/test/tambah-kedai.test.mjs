import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";
import { handle, TOKEN_RULES } from "../../supabase/functions/tambah-kedai/handler.ts";

const { SignJWT, generateKeyPair, jwtVerify } = createRequire(new URL("../../functions/package.json", import.meta.url))("jose");
const real = await generateKeyPair("RS256"), other = await generateKeyPair("RS256");
const shop = { name: "Burger Bakar Abang", category: "Burger", lat: 3.2, lng: 101.45 }, id = "00000000-0000-4000-8000-000000000001";

function token({ key = real.privateKey, iss = TOKEN_RULES.issuer, aud = TOKEN_RULES.audience, exp = "1h", provider = "google.com", sub = "uid-1", ...claims } = {}) {
  return new SignJWT({ email: "a@example.test", email_verified: true, ...claims, firebase: { sign_in_provider: provider } }).setProtectedHeader({ alg: "RS256" })
    .setIssuer(iss).setAudience(aud).setSubject(sub).setIssuedAt().setExpirationTime(exp).sign(key);
}
async function send({ auth, body = { action: "submit", shop }, method = "POST", db = () => Response.json({ status: "sent" }) } = {}) {
  const calls = [];
  const res = await handle(new Request("https://x.test/tambah-kedai", {
    method, headers: { authorization: auth ?? `Bearer ${await token()}` },
    ...(method === "POST" ? { body: typeof body === "string" ? body : JSON.stringify(body) } : {}),
  }), {
    verify: async (t) => (await jwtVerify(t, real.publicKey, TOKEN_RULES)).payload,
    rpc: async (...args) => { calls.push(args); return db(); },
  });
  return { status: res.status, body: await res.json(), calls };
}

test("each request reaches its own database function, as the person who signed in", async () => {
  const who = { uid: "orang-lain", email: "bos@example.test", p_uid: "orang-lain", p_email: "bos@example.test" };
  for (const [body, name, args] of [
    [{ action: "submit", shop }, "own_data_shop_submit_v1", { p_uid: "uid-1", p_email: "a@example.test", p_shop: shop }],
    [{ action: "mine" }, "own_data_shop_mine_v1", { p_uid: "uid-1", p_email: "a@example.test" }],
    [{ action: "queue" }, "own_data_shop_queue_v1", { p_email: "a@example.test" }],
    [{ action: "decide", id, decision: "approve" }, "own_data_shop_decide_v1", { p_email: "a@example.test", p_id: id, p_action: "approve", p_reason: null }],
    [{ action: "decide", id, decision: "reject", reason: "wrong" }, "own_data_shop_decide_v1", { p_email: "a@example.test", p_id: id, p_action: "reject", p_reason: "wrong" }],
  ]) {
    const r = await send({ body: { ...who, ...body } });
    assert.equal(r.status, 200);
    assert.deepEqual(r.calls, [[name, args]]);
  }
});

test("an address nobody verified never counts as an admin's", async () => {
  for (const email_verified of [false, "true", 1, undefined]) {
    const r = await send({ auth: `Bearer ${await token({ email: "bos@example.test", email_verified, provider: "password" })}`, body: { action: "queue" } });
    assert.deepEqual(r.calls, [["own_data_shop_queue_v1", { p_email: "" }]]);
  }
});

test("nothing is asked without a genuine sign-in", async () => {
  for (const auth of ["", "Bearer x", `Basic ${await token()}`, `Bearer ${await token({ key: other.privateKey })}`, `Bearer ${await token({ iss: "https://securetoken.google.com/lain" })}`,
    `Bearer ${await token({ aud: "lain" })}`, `Bearer ${await token({ exp: 1_700_000_000 })}`, `Bearer ${await token({ provider: "anonymous" })}`, `Bearer ${await token({ sub: "" })}`]) {
    const r = await send({ auth });
    assert.deepEqual([r.status, r.body, r.calls], [401, { error: "sign_in" }, []], auth.slice(0, 40));
  }
});

test("malformed requests stop here", async () => {
  for (const body of ["{", "null", "[]", "{}", { action: "padam" }, { action: "submit" }, { action: "submit", shop: [] }, { action: "submit", shop: "x" }, { action: "decide", id: "1", decision: "approve" },
    { action: "decide", id }, { action: "submit", shop: { ...shop, name: "x".repeat(4000) } }]) {
    const r = await send({ body });
    assert.deepEqual([r.status, r.calls], [400, []], JSON.stringify(body).slice(0, 60));
  }
  assert.equal((await send({ method: "GET" })).status, 405);
});

test("refusals keep their reason; anything else says try again, without details", async () => {
  for (const [code, status, error] of [["invalid", 400, "invalid"], ["blocked", 403, "blocked"], ["not_admin", 403, "not_admin"], ["unavailable", 404, "unavailable"], ["exists", 409, "exists"], ["limit", 429, "limit"]]) {
    const r = await send({ db: () => Response.json({ message: `own_data_shop_${code}` }, { status: 400 }) });
    assert.deepEqual([r.status, r.body], [status, { error }]);
  }
  for (const db of [() => Response.json({ message: "rahsia dalaman" }, { status: 500 }), () => { throw new Error("rahsia dalaman"); }, () => new Response("bukan json")]) {
    const r = await send({ db });
    assert.deepEqual([r.status, r.body], [503, { error: "try_again" }]);
  }
});
