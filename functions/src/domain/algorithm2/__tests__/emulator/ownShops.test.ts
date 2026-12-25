import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {createServer, type Server} from "node:http";
import {after, before, beforeEach, test} from "node:test";
import {db} from "../../../../config/firebase";
import {getNearbyPlacesOwn} from "../../../../callable/getNearbyPlacesOwn";
import {getSuggestionsOwn} from "../../../../callable/getSuggestions";
import {nextSuggestionOwn} from "../../../../callable/nextSuggestion";
import {searchCheckinPlacesOwn} from "../../../../callable/searchCheckinPlaces";

/** A stand-in for the Supabase RPC. The SQL itself is tested in own-data/test/nearby.sql. */
const skip = !process.env.FIRESTORE_EMULATOR_HOST ? "requires isolated Firestore emulator" : false;
const LAT = 3.07, LNG = 101.5;
type Row = Record<string, unknown>;
let server: Server;
let rows: Row[] = [];
let requests: Array<{path?: string; key?: string; body: Row}> = [];
let failing = false;

const shop = (n: number, extra: Row = {}): Row => ({
  publication_id: randomUUID(), canonical_place_id: `src-${n}`, display_name: `Kedai ${n}`, branch_name: null, address: `No ${n}`,
  latitude: LAT, longitude: LNG, primary_category: "Restoran", search_terms: "restaurant", price_range: null,
  halal_status: "unknown", business_status: "active", review_state: "source", distance_m: n * 100, ...extra,
});
const saved = {...process.env};
before(async () => {
  if (skip) return;
  server = createServer((req, res) => {
    let raw = "";
    req.on("data", (c) => { raw += c; });
    req.on("end", () => {
      requests.push({path: req.url, key: req.headers.apikey as string, body: JSON.parse(raw)});
      res.writeHead(failing ? 503 : 200, {"content-type": "application/json"});
      res.end(JSON.stringify(failing ? {message: "down"} : rows));
    });
  });
  await new Promise<void>((done) => server.listen(0, "127.0.0.1", done));
  const {port} = server.address() as {port: number};
  Object.assign(process.env, {FUNCTIONS_EMULATOR: "true", OWN_DATA_URL: `http://127.0.0.1:${port}`, OWN_DATA_PUBLISHABLE_KEY: "sb_publishable_test"});
});
after(() => { process.env = saved; server?.close(); });
beforeEach(() => { rows = [1, 2, 3].map((n) => shop(n)); requests = []; failing = false; });

type Callable = {run: (request: never) => Promise<unknown>};
async function call(fn: unknown, uid: string | null, data: Row): Promise<Record<string, any>> {
  return await (fn as Callable).run({auth: uid ? {uid, token: {}} : undefined, data} as never) as Record<string, any>;
}
const spin = (uid: string, extra: Row = {}) => call(getSuggestionsOwn, uid,
  {lat: LAT, lng: LNG, radiusMeters: 3000, mode: "spin", requestId: randomUUID(), ...extra});
const user = () => `own-${randomUUID()}`;

test("spin and next use Supabase only, and never repeat a shop", {skip}, async () => {
  const uid = user();
  const first = await spin(uid);
  assert.equal(first.status, "OK");
  assert.equal(first.source, "own_supabase");
  assert.equal(first.spinUsed, 1);
  assert.equal(requests[0].path, "/rest/v1/rpc/own_data_nearby_v1");
  assert.equal(requests[0].key, "sb_publishable_test");
  assert.equal(requests[0].body.p_radius_m, 3000);
  const seen = [first.primary.placeId as string];
  let current = first;
  for (let i = 0; i < 2; i++) {
    const next = await call(nextSuggestionOwn, uid, {action: "reject", placeId: seen[i], suggestionId: current.suggestionId,
      contextHash: first.contextHash, actionId: randomUUID(), reason: "too_far"});
    assert.equal(next.actionAccepted, true);
    seen.push(next.nextPlace.placeId);
    current = next;
  }
  assert.deepEqual([...seen].sort(), ["src-1", "src-2", "src-3"]);
  assert.equal(requests[1].body.p_seed, requests[0].body.p_seed, "the queue keeps its own pool");
  const done = await call(nextSuggestionOwn, uid, {action: "next", contextHash: first.contextHash, actionId: randomUUID()});
  assert.equal(done.nextPlace, null);
  // Nothing new left: the spin is given back.
  const empty = await spin(uid);
  assert.equal(empty.status, "OK_EMPTY");
  assert.equal(empty.spinRefunded, true);
  assert.equal(empty.spinUsed, 1);
  assert.notEqual(requests.at(-1)!.body.p_seed, requests[0].body.p_seed, "every spin draws a new pool");
});

test("a shop hidden after the spin is not offered by next", {skip}, async () => {
  const uid = user();
  const first = await spin(uid);
  rows = rows.filter((r) => r.canonical_place_id === first.primary.placeId);
  const next = await call(nextSuggestionOwn, uid, {action: "next", contextHash: first.contextHash, actionId: randomUUID()});
  assert.equal(next.nextPlace, null);
});

test("an outage is an outage, not an empty area, and costs no spin", {skip}, async () => {
  failing = true;
  const uid = user();
  const down = await spin(uid);
  assert.equal(down.status, "PLACES_UNAVAILABLE");
  assert.equal(down.retryable, true);
  assert.equal(down.spinUsed, 0);
  assert.equal((await call(getNearbyPlacesOwn, uid, {lat: LAT, lng: LNG})).status, "PLACES_UNAVAILABLE");
  await assert.rejects(call(searchCheckinPlacesOwn, uid, {query: "kedai"}), /tidak tersedia/);
});

test("halal and vegetarian users: clear non-halal shops go, vegetarian is searched for", {skip}, async () => {
  const uid = user();
  await db.collection("user_profiles").doc(uid).set({halalPreference: true});
  rows = [shop(1, {display_name: "Kepong Bak Kut Teh"}), shop(2, {display_name: "Porkville"}), shop(3)];
  const first = await spin(uid);
  assert.equal(first.primary.placeId, "src-3");
  assert.ok(first.primary.negativeSignals.includes("halal_status_unknown"));
  assert.ok(!first.primary.matchReasonKeys.includes("halalFriendly"));
  const list = await call(getNearbyPlacesOwn, uid, {lat: LAT, lng: LNG, cursor: 0});
  assert.deepEqual(list.places.map((p: Row) => p.placeId), ["src-3"]);
  await db.collection("user_profiles").doc(uid).set({dietTypes: ["vegetarian"]});
  await call(getNearbyPlacesOwn, uid, {lat: LAT, lng: LNG});
  assert.equal(requests.at(-1)!.body.p_term, "vegetarian");
});

test("home list: reviewed first, paged; search keeps the database order", {skip}, async () => {
  const uid = user();
  rows = [...Array.from({length: 20}, (_, i) => shop(i + 1)),
    shop(30, {canonical_place_id: "CCM-30", review_state: "reviewed", halal_status: "muslim_owned", distance_m: 2900})];
  const one = await call(getNearbyPlacesOwn, uid, {lat: LAT, lng: LNG, radius: 3000, cursor: 0});
  assert.equal(one.places[0].placeId, "CCM-30");
  assert.equal(one.places.length, 12);
  assert.equal(one.poolSize, 21);
  const two = await call(getNearbyPlacesOwn, uid, {lat: LAT, lng: LNG, radius: 3000, cursor: one.nextCursor});
  assert.equal(two.endOfResults, true);
  assert.equal(new Set([...one.places, ...two.places].map((p: Row) => p.placeId)).size, 21);
  const found = await call(getNearbyPlacesOwn, uid, {lat: LAT, lng: LNG, query: "kedai", cursor: 0});
  assert.deepEqual(found.places.slice(0, 3).map((p: Row) => p.placeId), ["src-1", "src-2", "src-3"]);
  rows = [];
  assert.equal((await call(getNearbyPlacesOwn, uid, {lat: LAT, lng: LNG, query: "tiada"})).status, "OK_EMPTY");
  assert.equal(requests.at(-1)!.body.p_radius_m, null, "then everywhere");
  assert.equal((await call(getNearbyPlacesOwn, uid, {})).reason, "location_unavailable");
});

test("check-in search marks unverified shops, and accounts are enforced", {skip}, async () => {
  const uid = user();
  rows = [shop(1), shop(2, {canonical_place_id: "CCM-2", review_state: "reviewed"})];
  const {places} = await call(searchCheckinPlacesOwn, uid, {query: "kedai"});
  assert.deepEqual(places.map((p: Row) => p.verified), [false, true]);
  assert.equal(requests.at(-1)!.body.p_lat, null);
  await db.collection("users").doc(uid).set({accountStatus: "suspended"});
  for (const [fn, data] of [[getSuggestionsOwn, {lat: LAT, lng: LNG, requestId: "r"}], [getNearbyPlacesOwn, {lat: LAT, lng: LNG}],
    [searchCheckinPlacesOwn, {query: "kedai"}], [nextSuggestionOwn, {action: "next", contextHash: "a".repeat(24), actionId: "a"}]] as Array<[unknown, Row]>) {
    await assert.rejects(call(fn, uid, data), /ACCOUNT_SUSPENDED/);
    await assert.rejects(call(fn, null, data), /log masuk/);
  }
});
