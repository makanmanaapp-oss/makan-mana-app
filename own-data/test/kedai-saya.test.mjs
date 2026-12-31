import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";
import { handle, TOKEN_RULES } from "../../supabase/functions/kedai-saya/handler.ts";

const { SignJWT, generateKeyPair, jwtVerify } = createRequire(new URL("../../functions/package.json", import.meta.url))("jose");
const real = await generateKeyPair("RS256"), other = await generateKeyPair("RS256");

function token({ key = real.privateKey, iss = TOKEN_RULES.issuer, aud = TOKEN_RULES.audience, exp = "1h", provider = "google.com", sub = "uid-1", claims = {} } = {}) {
  return new SignJWT({ firebase: { sign_in_provider: provider }, ...claims }).setProtectedHeader({ alg: "RS256" })
    .setIssuer(iss).setAudience(aud).setSubject(sub).setIssuedAt().setExpirationTime(exp).sign(key);
}
async function send({ auth, body = { action: "list" }, method = "POST", db = () => Response.json({ shops: [], links: [] }) } = {}) {
  const calls = [];
  const res = await handle(new Request("https://x.test/kedai-saya", {
    method, headers: { authorization: auth ?? `Bearer ${await token()}` },
    ...(method === "POST" ? { body: typeof body === "string" ? body : JSON.stringify(body) } : {}),
  }), {
    verify: async (t) => (await jwtVerify(t, real.publicKey, TOKEN_RULES)).payload,
    rpc: async (...args) => { calls.push(args); return db(); },
  });
  return { status: res.status, body: await res.json(), calls };
}

test("a request always concerns the person who signed in", async () => {
  const r = await send({ body: { action: "save", item: { id: "src-1", uid: "orang-lain" }, uid: "orang-lain", p_uid: "orang-lain" } });
  assert.equal(r.status, 200);
  assert.deepEqual(r.calls, [["own_data_mine_v1", { p_uid: "uid-1", p_action: "save", p_item: { id: "src-1", uid: "orang-lain" } }]]);
  assert.deepEqual((await send()).calls[0][1].p_item, {});
});

test("badges have their own rules, for the same person", async () => {
  const r = await send({ body: { about: "badges", action: "sync", item: { counts: { kameraDulu: 3 } } } });
  assert.deepEqual([r.status, r.calls], [200, [["own_data_badges_v1", { p_uid: "uid-1", p_action: "sync", p_item: { counts: { kameraDulu: 3 } } }]]]);
  for (const about of ["lain", 5, ["badges"], "", "constructor"]) assert.deepEqual((await send({ body: { about, action: "sync" } })).calls, []);
});

test("facts about a shop go to their own function, with the verified email", async () => {
  const body = { about: "facts", action: "halal", item: { id: "src-1", answer: "certified" } };
  const auth = `Bearer ${await token({ claims: { email: "a@example.test", email_verified: false } })}`;
  const r = await send({ body, auth });
  assert.deepEqual([r.status, r.calls], [200, [["own_data_facts_v1", { p_uid: "uid-1", p_email: "", p_action: "halal", p_item: body.item }]]]);
  const wrong = await send({ body, db: () => new Response('{"message":"own_data_hours_invalid"}', { status: 400 }) });
  assert.deepEqual([wrong.status, wrong.body], [400, { error: "invalid" }]);
});

test("reviews also learn the verified email, which only an admin needs", async () => {
  const body = { about: "reviews", action: "waiting", p_email: "admin@example.test", item: {} };
  const email = async (claims) => (await send({ body, auth: `Bearer ${await token({ claims })}` })).calls;
  assert.deepEqual(await email({ email: "a@example.test", email_verified: true }), [["own_data_reviews_v1", { p_uid: "uid-1", p_email: "a@example.test", p_action: "waiting", p_item: {} }]]);
  for (const claims of [{}, { email: "a@example.test" }, { email: "a@example.test", email_verified: false }, { email: 5, email_verified: true }]) assert.equal((await email(claims))[0][1].p_email, "");
  assert.ok(!("p_email" in (await send()).calls[0][1]));
});

test("nothing is asked without a genuine sign-in", async () => {
  for (const auth of ["", "Bearer x", `Basic ${await token()}`, `Bearer ${await token({ key: other.privateKey })}`, `Bearer ${await token({ iss: "https://securetoken.google.com/lain" })}`,
    `Bearer ${await token({ aud: "lain" })}`, `Bearer ${await token({ exp: 1_700_000_000 })}`, `Bearer ${await token({ provider: "anonymous" })}`, `Bearer ${await token({ sub: "" })}`]) {
    const r = await send({ auth });
    assert.deepEqual([r.status, r.body, r.calls], [401, { error: "sign_in" }, []], auth.slice(0, 40));
  }
});

test("malformed requests stop here", async () => {
  for (const body of ["{", "null", "[]", "{}", { action: 5 }, { action: "save", item: [] }, { action: "save", item: "x" }, { action: "link", item: { url: "x".repeat(8000) } }]) {
    const r = await send({ body });
    assert.deepEqual([r.status, r.calls], [400, []], JSON.stringify(body).slice(0, 60));
  }
  assert.equal((await send({ method: "GET" })).status, 405);
});

test("refusals keep their reason; anything else says try again, without details", async () => {
  for (const [code, status] of [["invalid", 400], ["blocked", 403], ["not_admin", 403], ["unavailable", 404], ["far", 409], ["early", 425], ["limit", 429]]) {
    const r = await send({ db: () => Response.json({ message: `own_data_mine_${code}` }, { status: 400 }) });
    assert.deepEqual([r.status, r.body], [status, { error: code }]);
  }
  for (const db of [() => Response.json({ message: "rahsia dalaman" }, { status: 500 }), () => { throw new Error("rahsia dalaman"); }, () => new Response("bukan json")]) {
    const r = await send({ db });
    assert.deepEqual([r.status, r.body], [503, { error: "try_again" }]);
  }
});
