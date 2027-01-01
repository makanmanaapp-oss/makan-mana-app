import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";
import { bring, plain } from "../../supabase/functions/kedai-saya/bring.ts";
import { handle, MAX_PHOTO, photoType, TOKEN_RULES } from "../../supabase/functions/kedai-saya/handler.ts";

const { SignJWT, generateKeyPair, jwtVerify } = createRequire(new URL("../../functions/package.json", import.meta.url))("jose");
const real = await generateKeyPair("RS256"), other = await generateKeyPair("RS256");

function token({ key = real.privateKey, iss = TOKEN_RULES.issuer, aud = TOKEN_RULES.audience, exp = "1h", provider = "google.com", sub = "uid-1", claims = {} } = {}) {
  return new SignJWT({ firebase: { sign_in_provider: provider }, ...claims }).setProtectedHeader({ alg: "RS256" })
    .setIssuer(iss).setAudience(aud).setSubject(sub).setIssuedAt().setExpirationTime(exp).sign(key);
}
async function send({ auth, body = { action: "list" }, method = "POST", type, db = () => Response.json({ shops: [], links: [] }), store = () => Response.json({}), remove = () => Response.json([]), old } = {}) {
  const calls = [], kept = [], gone = [];
  const res = await handle(new Request("https://x.test/kedai-saya", {
    method, headers: { authorization: auth ?? `Bearer ${await token()}`, ...(type ? { "content-type": type } : {}) },
    ...(method === "POST" ? { body: typeof body === "string" || body instanceof Uint8Array ? body : JSON.stringify(body) } : {}),
  }), {
    verify: async (t) => (await jwtVerify(t, real.publicKey, TOKEN_RULES)).payload,
    rpc: async (...args) => { calls.push(args); return db(...args); },
    store: async (...args) => { kept.push(args); return store(); },
    remove: async (paths) => { gone.push(paths); return remove(); },
    fetch: old,
  });
  return { status: res.status, body: await res.json(), calls, kept, gone };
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
  for (const body of ["{", "null", "[]", "{}", { action: 5 }, { action: "save", item: [] }, { action: "save", item: "x" }, { action: "link", item: { url: "x".repeat(16000) } }]) {
    const r = await send({ body });
    assert.deepEqual([r.status, r.calls], [400, []], JSON.stringify(body).slice(0, 60));
  }
  assert.equal((await send({ method: "GET" })).status, 405);
});

test("refusals keep their reason; anything else says try again, without details", async () => {
  for (const [code, status] of [["invalid", 400], ["blocked", 403], ["not_admin", 403], ["unavailable", 404], ["far", 409], ["taken", 409], ["early", 425], ["limit", 429]]) {
    const r = await send({ db: () => Response.json({ message: `own_data_mine_${code}` }, { status: 400 }) });
    assert.deepEqual([r.status, r.body], [status, { error: code }]);
  }
  for (const db of [() => Response.json({ message: "rahsia dalaman" }, { status: 500 }), () => { throw new Error("rahsia dalaman"); }, () => new Response("bukan json")]) {
    const r = await send({ db });
    assert.deepEqual([r.status, r.body], [503, { error: "try_again" }]);
  }
});

const JPG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);
const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10, 0]);
const WEBP = new TextEncoder().encode("RIFF1234WEBPVP8 ");

test("groups have their own rules, which need no email", async () => {
  const r = await send({ body: { about: "groups", action: "open", item: { id: "g" } }, db: () => Response.json({ group: { id: "g" }, _remove: ["a/1.jpg"] }) });
  assert.deepEqual([r.status, r.body, r.gone], [200, { group: { id: "g" } }, [["a/1.jpg"]]]);
  assert.deepEqual(r.calls, [["own_data_groups_v1", { p_uid: "uid-1", p_action: "open", p_item: { id: "g" } }]]);
});

test("threads and coupons have their own rules and learn the verified email", async () => {
  for (const [about, name] of [["threads", "own_data_threads_v1"], ["coupons", "own_data_coupons_v1"]]) {
    const r = await send({ body: { about, action: "start", item: { name: "A" } } });
    assert.deepEqual(r.calls, [[name, { p_uid: "uid-1", p_email: "", p_action: "start", p_item: { name: "A" } }]]);
  }
});

test("a photo gets a place first, and is kept there", async () => {
  const r = await send({ body: JPG, type: "image/png", db: () => Response.json({ path: "aa/1.jpg", _remove: ["aa/0.jpg"] }) });
  assert.deepEqual([r.status, r.body], [200, { path: "aa/1.jpg" }]);
  assert.deepEqual(r.calls, [["own_data_threads_v1", { p_uid: "uid-1", p_email: "", p_action: "photo", p_item: { type: "image/jpeg" } }]]);
  assert.deepEqual(r.kept.map(([path, bytes, type]) => [path, [...bytes], type]), [["aa/1.jpg", [...JPG], "image/jpeg"]]);
  assert.deepEqual(r.gone, [["aa/0.jpg"]]);
  assert.deepEqual([JPG, PNG, WEBP, new Uint8Array(), new TextEncoder().encode("<svg>")].map(photoType), ["image/jpeg", "image/png", "image/webp", null, null]);
});

test("something else, too large, over the limit or not kept is no photo", async () => {
  for (const body of [new TextEncoder().encode("<svg onload=x>"), new Uint8Array(0), new Uint8Array(MAX_PHOTO + 1).fill(0xff)]) {
    const r = await send({ body, type: "image/jpeg" });
    assert.deepEqual([r.status, r.calls, r.kept], [400, [], []]);
  }
  const full = await send({ body: JPG, type: "image/jpeg", db: () => Response.json({ message: "own_data_mine_limit" }, { status: 400 }) });
  assert.deepEqual([full.status, full.kept], [429, []]);
  const down = await send({ body: JPG, type: "image/jpeg", db: () => Response.json({ path: "a" }), store: () => new Response("rahsia", { status: 500 }) });
  assert.deepEqual([down.status, down.body], [503, { error: "try_again" }]);
});

test("photos nobody needs are removed, and the phone does not hear of it", async () => {
  const r = await send({ body: { about: "threads", action: "remove", item: { id: "1" } }, db: () => Response.json({ removed: "1", _remove: ["a/1.jpg", "a/2.jpg"] }) });
  assert.deepEqual([r.body, r.gone], [{ removed: "1" }, [["a/1.jpg", "a/2.jpg"]]]);
  const kept = await send({ body: { about: "threads", action: "remove" }, db: () => Response.json({ removed: "1", _remove: ["a"] }), remove: () => { throw new Error("x"); } });
  assert.deepEqual([kept.status, kept.body], [200, { removed: "1" }]);
  assert.deepEqual((await send({ body: { about: "threads", action: "remove" }, db: () => Response.json({ removed: "1", _remove: [] }) })).gone, []);
});

test("older values become plain ones", () => {
  assert.deepEqual(plain({ mapValue: { fields: { a: { integerValue: "5" }, b: { arrayValue: { values: [{ stringValue: "x" }, { doubleValue: 1.5 }] } }, c: { nullValue: null }, d: { arrayValue: {} },
    e: { timestampValue: "2026-08-01T01:02:03.123456Z" }, f: { booleanValue: false }, g: { mapValue: {} } } } }),
  { a: 5, b: ["x", 1.5], c: null, d: [], e: "2026-08-01T01:02:03.123456Z", f: false, g: {} });
});

/** A small copy of the old service: answers what its rules would. */
function oldPlace(docs, photo = () => new Response(JPG)) {
  const asked = [];
  const value = (v) => typeof v === "string" ? { stringValue: v } : typeof v === "boolean" ? { booleanValue: v } : Array.isArray(v) ? { arrayValue: { values: v.map(value) } } : { integerValue: String(v) };
  const doc = (path, data) => ({ name: `projects/p/databases/(default)/documents/${path}`, fields: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, value(v)])) });
  return { asked, fetch: async (url, init = {}) => {
    asked.push([url, init]);
    if (url.startsWith("https://firebasestorage.")) return photo(url);
    const path = decodeURIComponent(new URL(url).pathname.split("/documents")[1]);
    if (path.endsWith(":runQuery")) {
      const { from: [{ collectionId, allDescendants }], where, limit, offset } = JSON.parse(init.body).structuredQuery;
      const fits = (d) => (where.compositeFilter?.filters ?? [where]).every(({ fieldFilter: { field: { fieldPath }, op, value: { stringValue } } }) => op === "ARRAY_CONTAINS" ? d[fieldPath]?.includes(stringValue) : d[fieldPath] === stringValue);
      const parent = path.slice(0, -9), prefix = `${parent ? `${parent.slice(1)}/` : ""}${collectionId}/`;
      const found = Object.entries(docs).filter(([p, d]) => (allDescendants ? p.split("/").at(-2) === collectionId : p.startsWith(prefix) && !p.slice(prefix.length).includes("/")) && fits(d)).slice(offset, offset + limit);
      return Response.json(found.length ? found.map(([p, d]) => ({ document: doc(p, d) })) : [{ readTime: "x" }]);
    }
    if (docs[path.slice(1)]) return Response.json(doc(path.slice(1), docs[path.slice(1)]));
    const all = Object.entries(docs).filter(([p]) => p.startsWith(`${path.slice(1)}/`) && p.split("/").length === path.split("/").length);
    if (!all.length) return path.split("/").length % 2 ? new Response("{}", { status: 404 }) : Response.json({});
    const at = Number(new URL(url).searchParams.get("pageToken") ?? 0);
    return Response.json({ documents: all.slice(at, at + 2).map(([p, d]) => doc(p, d)), ...(at + 2 < all.length ? { nextPageToken: String(at + 2) } : {}) });
  } };
}
const DOCS = {
  "public_profiles/a": { displayName: "A" }, "public_profiles/b": { displayName: "B", username: "b_1" }, "public_profiles/uid-1": { displayName: "Saya" },
  "feed_posts/p1": { authorUid: "a", visibility: "public", status: "active", text: "Satu", likedBy: ["b"] },
  "feed_posts/p2": { authorUid: "a", visibility: "public", status: "active", text: "Grup", groupId: "g" },
  "feed_posts/p3": { authorUid: "uid-1", visibility: "private", status: "active", text: "Rahsia" },
  "feed_posts/p4": { authorUid: "uid-1", visibility: "private", status: "deleted", text: "Padam" },
  "feed_posts/p1/comments/k1": { authorUid: "b", status: "active", text: "Hai" }, "feed_posts/p1/comments/k2": { authorUid: "b", status: "deleted", text: "x" },
  "follows/b_a": { followerUid: "b", followingUid: "a" }, "blocks/uid-1_b": { blockerUid: "uid-1", blockedUid: "b" }, "mutes/uid-1_a": { muterUid: "uid-1", mutedUid: "a" },
  "users/uid-1/saved_posts/p1": { postId: "p1" },
  "groups/g": { name: "Geng", ownerUid: "a", status: "active" }, "groups/g/members/a": { uid: "a", role: "owner", displayName: "A" }, "groups/g/members/uid-1": { uid: "uid-1", role: "member" },
  "groups/g/status/a": { mood: "lapar" }, "groups/g/polls/u": { question: "Mana?", createdBy: "a" }, "groups/g/polls/u/votes/a": { optionKey: "o0" },
  "groups/mati": { name: "Lama", status: "deleted" }, "groups/mati/members/uid-1": { uid: "uid-1" }, "merchants/m/members/uid-1": { uid: "uid-1" },
  "groups/lain": { name: "Lain" }, "groups/lain/members/b": { uid: "b" }, "feed_posts/p5": { authorUid: "a", groupId: "g", visibility: "group_only", status: "deleted", text: "x" },
  "feed_posts/p2/comments/k3": { authorUid: "uid-1", status: "active", text: "Dalam grup" },
  "group_invites/i1": { inviteeUid: "uid-1", status: "pending", groupId: "lain" }, "group_invites/i2": { inviteeUid: "uid-1", status: "declined" },
  "group_bills/b1": { participantUids: ["a", "uid-1"], hostId: "a" }, "group_bills/b2": { participantUids: ["a"], hostId: "a" },
};
const database = (begin, photos = [], group = { mine: false }) => {
  const parts = {}, grouped = {};
  return { parts, grouped, rpc: async (part, rows = []) => {
    (parts[part] ??= []).push(...rows);
    return part === "begin" ? begin : part === "old_photos" ? { photos } : { ok: true };
  }, groups: async (part, rows = []) => {
    (grouped[part] ??= []).push(...rows);
    return part === "begin" ? { groups: rows.map((r) => r.id), waiting: false, ...group } : { ok: true };
  } };
};

test("the first person brings what everybody may read, and their own records", async () => {
  const old = oldPlace(DOCS), db = database({ public: true, mine: true, photos: false });
  await bring("uid-1", "TOKEN", "CHECK", { ...db, fetch: old.fetch, keep: async () => "old/1.jpg" });
  assert.deepEqual(db.parts.people.map((p) => [p.uid, p.displayName]), [["a", "A"], ["b", "B"], ["uid-1", "Saya"], ["uid-1", "Saya"]]);
  assert.deepEqual(db.parts.posts.map((p) => p.id), ["p1", "p3"]);
  assert.deepEqual(db.parts.posts[0].likedBy, ["b"]);
  assert.deepEqual(db.parts.comments.map((c) => [c.id, c.postId, c.text]), [["k1", "p1", "Hai"]]);
  assert.deepEqual(db.parts.follows.map((f) => [f.followerUid, f.followingUid]), [["b", "a"]]);
  assert.deepEqual(db.parts.limits, [{ other: "b", kind: "block" }, { other: "a", kind: "mute" }]);
  assert.deepEqual(db.parts.saves.map((s) => s.id), ["p1"]);
  assert.ok("done_public" in db.parts && "done_mine" in db.parts);
  for (const [url, init] of old.asked) {
    assert.ok(url.startsWith("https://firestore.googleapis.com/v1/projects/makanmana-c59f3/"));
    assert.deepEqual([init.headers.authorization, init.headers["x-firebase-appcheck"]], ["Bearer TOKEN", "CHECK"]);
  }
});

test("later ones bring only their own, and nothing is called finished after a refusal", async () => {
  const old = oldPlace(DOCS), db = database({ public: false, mine: true, photos: false });
  await bring("uid-1", "T", "", { ...db, fetch: old.fetch, keep: async () => null });
  assert.deepEqual(db.parts.people.map((p) => p.uid), ["uid-1"]);
  assert.ok(!("done_public" in db.parts) && !old.asked.some(([url]) => url.includes("/follows")));
  const refused = database({ public: true, mine: true, photos: false });
  await assert.rejects(bring("uid-1", "T", "", { fetch: async () => new Response("no", { status: 403 }), ...refused, keep: async () => null }));
  assert.deepEqual(Object.keys(refused.parts), ["begin"]);
});

test("a member brings the groups they are in, with the wall, polls and bills", async () => {
  const old = oldPlace(DOCS), db = database({ public: false, mine: false, photos: false }, [], { mine: true });
  await bring("uid-1", "T", "", { ...db, fetch: old.fetch, keep: async () => null });
  const g = db.grouped;
  assert.deepEqual(g.begin.map((r) => r.id), ["g", "mati"], "not the members of something else");
  assert.deepEqual(g.groups.map((r) => [r.id, r.name]), [["g", "Geng"]]);
  assert.deepEqual(g.members.map((m) => [m.groupId, m.uid, m.ownerUid, m.role]), [["g", "a", "a", "owner"], ["g", "uid-1", "a", "member"]]);
  assert.deepEqual([g.status, g.polls.map((p) => [p.id, p.groupId]), g.votes.map((v) => [v.pollId, v.uid, v.optionKey])], [[{ id: "a", uid: "a", groupId: "g", mood: "lapar" }], [["u", "g"]], [["u", "a", "o0"]]]);
  assert.deepEqual([db.parts.posts.map((p) => p.id), db.parts.comments.map((c) => c.id)], [["p2"], ["k3"]]);
  assert.deepEqual([g.invites.map((i) => i.id), g.bills.map((b) => b.id), g.done.map((r) => r.id)], [["i1"], ["b1"], ["g", "mati"]]);
  assert.ok("done_mine" in g && !old.asked.some(([url]) => url.includes("/groups/lain")));
  const busy = database({ public: false, mine: false, photos: false }, [], { mine: true, groups: [], waiting: true });
  await bring("uid-1", "T", "", { ...busy, fetch: old.fetch, keep: async () => null });
  assert.ok(!("done_mine" in busy.grouped), "somebody else is not ready yet");
});

test("old photos are moved when they open, and only from our own old store", async () => {
  const from = "https://firebasestorage.googleapis.com/v0/b/makanmana-c59f3.firebasestorage.app/o/x%2F1.jpg?alt=media&token=t";
  const photos = [from, `${from}2`, "https://firebasestorage.googleapis.com/v0/b/orang-lain.appspot.com/o/1.jpg"];
  const old = oldPlace({}, (url) => url === from ? new Response(JPG) : new Response("closed", { status: 402 })), db = database({ public: false, mine: false, photos: true }, photos);
  await bring("uid-1", "T", "", { ...db, fetch: old.fetch, keep: async () => "old/1.jpg" });
  assert.deepEqual(db.parts.moved_photos, [{ from, to: "old/1.jpg" }]);
  assert.deepEqual(old.asked.map(([url, init]) => [url, init]), [[from, {}], [`${from}2`, {}]], "without the sign-in");
  const none = database({ public: false, mine: false, photos: false }, photos);
  await bring("uid-1", "T", "", { fetch: () => assert.fail("nothing to ask"), ...none, keep: async () => null });
});

test("bringing goes through the sign-in like everything else", async () => {
  const old = oldPlace(DOCS);
  const r = await send({ body: { about: "threads", action: "bring", item: { check: "c.h-k" } }, old: old.fetch, db: (_, { p_part }) => Response.json(p_part === "begin" ? { public: false, mine: true, photos: false, groups: [] } : p_part === "old_photos" ? { photos: [] } : { ok: true }) });
  assert.deepEqual([r.status, r.body], [200, { brought: true }]);
  assert.ok(r.calls.every(([name, args]) => /^own_data_(threads|groups)_bring_v1$/.test(name) && args.p_uid === "uid-1"));
  assert.equal(old.asked[0][1].headers["x-firebase-appcheck"], "c.h-k");
  assert.deepEqual((await send({ body: { about: "threads", action: "bring", item: { check: "a\nb" } }, old: async () => new Response("x", { status: 500 }), db: () => Response.json({ mine: true }) })).body, { error: "try_again" });
});
