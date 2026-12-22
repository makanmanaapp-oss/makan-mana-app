import assert from "node:assert/strict";
import {test} from "node:test";
import {randomUUID} from "node:crypto";
import {db} from "../../../../config/firebase";
import {controlCenterMasterPlaceAdminBridge} from "../../../../controlCenter/masterPlaceAdminBridge";
import {deliverRecommendation} from "../../../../services/recommendationDeliveryService";
import {prepareRecommendationSource} from "../../../../services/recommendationSourceService";

// Step13 S13-D1: a Control Center withdrawal must reach the recommendation source. Before the fix the master place
// bridge only accepted place.publish_master_registry, so a withdrawn outlet stayed "published" in Firestore and was
// still delivered by Home/Spin/Next while Explore (own-data) had already dropped it.
const skip = !process.env.FIRESTORE_EMULATOR_HOST ? "requires isolated Firestore emulator" : false;
process.env.CONTROL_CENTER_ADMIN_BRIDGE_SECRET ??= `s13-test-only-${"x".repeat(40)}`;

type Reply = {code: number; body: Record<string, unknown>};
function bridge(body: Record<string, unknown>): Promise<Reply> {
  return new Promise((resolve, reject) => {
    const auth = `Bearer ${process.env.CONTROL_CENTER_ADMIN_BRIDGE_SECRET}`;
    const headers: Record<string, string> = {authorization: auth, "content-type": "application/json"};
    const req = {method: "POST", body, headers, header: (n: string) => headers[n.toLowerCase()], get: (n: string) => headers[n.toLowerCase()]};
    let code = 200;
    const res = {
      status(c: number) { code = c; return res; },
      json(b: Record<string, unknown>) { resolve({code, body: b}); return res; },
      set() { return res; }, setHeader() { return res; }, end() { resolve({code, body: {}}); return res; },
    };
    Promise.resolve((controlCenterMasterPlaceAdminBridge as unknown as (q: unknown, s: unknown) => unknown)(req, res)).catch(reject);
  });
}

// A random test area per run, so fixtures from earlier runs never share the 3 km radius.
const LAT = 5 + Math.random() * 0.8;
const LNG = 102 + Math.random() * 0.8;
const ctx = (h: string) => ({lat: LAT, lng: LNG, radiusMeters: 3000, mood: null, languageCode: "ms", contextHash: h.repeat(24).slice(0, 24)});
const command = (type: string, masterRegistryId: string, payload: Record<string, unknown>, requestId = `${type}-${randomUUID()}`) => ({
  requestId, commandType: type, resourceType: "place_registry_master", resourceId: masterRegistryId,
  reason: "Step13 regression: withdraw from the app", payload: {masterRegistryId, ...payload},
});
const fixture = {name: "S13 Withdraw Fixture", latitude: LAT, longitude: LNG, priceRange: "budget",
  halalStatus: "verified_halal", cuisineTags: ["Melayu"], businessStatus: "active"};

test("emulator: a Control Center withdrawal removes the outlet from new recommendations and can be republished", {skip}, async () => {
  const masterRegistryId = randomUUID();
  const published = await bridge(command("place.publish_master_registry", masterRegistryId, fixture));
  assert.equal(published.code, 200, JSON.stringify(published.body));
  const canonical = String(published.body.canonicalPlaceId);
  const now = Date.now();
  const before = await prepareRecommendationSource([], ctx("a"), now);
  assert.ok(before.candidates.some((c) => c.placeId === canonical), "published outlet enters the source");

  const withdrawId = `wd-${randomUUID()}`;
  const withdrawn = await bridge(command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}, withdrawId));
  assert.equal(withdrawn.code, 200, JSON.stringify(withdrawn.body));
  assert.equal(withdrawn.body.publicationStatus, "withdrawn");
  const head = await db.collection("place_publication_heads").doc(canonical).get();
  const active = await db.collection("place_publications").doc(String(head.data()?.activePublicationId)).get();
  assert.equal(active.data()?.publicationStatus, "withdrawn");
  assert.equal(typeof active.data()?.withdrawnAt, "number");

  const after = await prepareRecommendationSource([], ctx("b"), now);
  assert.equal(after.candidates.some((c) => c.placeId === canonical), false, "withdrawn outlet leaves the source");
  const delivered = await deliverRecommendation(`s13w-${randomUUID()}`, after, ctx("b"), now);
  assert.notEqual(delivered?.primary.placeId, canonical, "a new recommendation never delivers the withdrawn outlet");

  // Same request retried: idempotent. Another registry record cannot withdraw this outlet.
  const retry = await bridge(command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}, withdrawId));
  assert.equal(retry.code, 200);
  const otherRecord = await bridge(command("place.withdraw_master_registry", randomUUID(), {canonicalPlaceId: canonical}));
  assert.equal(otherRecord.code, 409);

  // Publishing again (the existing CC "Publish Approved Data to App" step) restores the outlet.
  const again = await bridge(command("place.publish_master_registry", masterRegistryId, fixture));
  assert.equal(again.code, 200, JSON.stringify(again.body));
  const restoredHead = await db.collection("place_publication_heads").doc(canonical).get();
  const restored = await db.collection("place_publications").doc(String(restoredHead.data()?.activePublicationId)).get();
  assert.equal(restored.data()?.publicationStatus, "published");
  assert.equal(restored.data()?.withdrawnAt, undefined);
  assert.ok((await prepareRecommendationSource([], ctx("c"), now)).candidates.some((c) => c.placeId === canonical));
});

test("emulator: withdrawing an outlet the bridge never published fails closed", {skip}, async () => {
  const missing = await bridge(command("place.withdraw_master_registry", randomUUID(), {canonicalPlaceId: `CCM-${randomUUID().replace(/-/g, "")}`}));
  assert.equal(missing.code, 404);
  const noId = await bridge(command("place.withdraw_master_registry", randomUUID(), {}));
  assert.equal(noId.code, 400);
});

// Step13.1: the Control Center command queue retries and can deliver an old command late. Each command carries the
// time it was issued (admin_commands.created_at, one clock); a withdrawal issued before the active publication is
// stale and must not withdraw it. Repeats must never add publication versions.
const versions = async (canonical: string) =>
  (await db.collection("place_publications").where("placeId", "==", canonical).get()).size;
const issued = (base: number, offsetMs: number) => new Date(base + offsetMs).toISOString();

test("emulator: a stale withdrawal delivered after a republish leaves the new publication published", {skip}, async () => {
  const masterRegistryId = randomUUID();
  const t0 = Date.now() - 60_000;
  const first = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: issued(t0, 0)});
  assert.equal(first.code, 200, JSON.stringify(first.body));
  const canonical = String(first.body.canonicalPlaceId);
  // W is issued at t0+10s (operator withdraws), P2 at t0+20s (operator republishes). P2 is delivered first.
  const republished = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: issued(t0, 20_000)});
  assert.equal(republished.code, 200, JSON.stringify(republished.body));
  const before = await versions(canonical);
  const stale = await bridge({...command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}), issuedAt: issued(t0, 10_000)});
  assert.equal(stale.code, 200, JSON.stringify(stale.body));
  assert.equal(stale.body.superseded, true, "the late, older withdrawal is recorded as superseded");
  const head = await db.collection("place_publication_heads").doc(canonical).get();
  const active = await db.collection("place_publications").doc(String(head.data()?.activePublicationId)).get();
  assert.equal(active.data()?.publicationStatus, "published");
  assert.equal(active.id, republished.body.publicationId);
  assert.equal(await versions(canonical), before, "a superseded withdrawal writes no version");
  assert.ok((await prepareRecommendationSource([], ctx("d"), Date.now())).candidates.some((c) => c.placeId === canonical));

  // A withdrawal issued AFTER the republish still works.
  const newer = await bridge({...command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}), issuedAt: issued(t0, 30_000)});
  assert.equal(newer.code, 200);
  assert.equal(newer.body.publicationStatus, "withdrawn");
  assert.equal(newer.body.superseded, undefined);
  assert.equal(await versions(canonical), before + 1);
});

test("emulator: repeated withdrawal commands never add publication versions", {skip}, async () => {
  const masterRegistryId = randomUUID();
  const t0 = Date.now() - 60_000;
  const pub = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: issued(t0, 0)});
  const canonical = String(pub.body.canonicalPlaceId);
  const w = {...command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}), issuedAt: issued(t0, 5_000)};
  assert.equal((await bridge(w)).code, 200);
  const after = await versions(canonical);
  // Same command re-delivered (runner retry) and a second command for the same outlet (operator retry).
  const again = await bridge(w);
  const second = await bridge({...command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}), issuedAt: issued(t0, 9_000)});
  assert.equal(again.code, 200); assert.equal(second.code, 200);
  assert.equal(second.body.idempotent, true);
  assert.equal(await versions(canonical), after, "no duplicate withdrawn versions");
});

test("emulator: commands without issuedAt (queued before the upgrade) keep the previous behaviour", {skip}, async () => {
  const masterRegistryId = randomUUID();
  const pub = await bridge(command("place.publish_master_registry", masterRegistryId, fixture));
  const canonical = String(pub.body.canonicalPlaceId);
  const wd = await bridge(command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}));
  assert.equal(wd.code, 200);
  assert.equal(wd.body.publicationStatus, "withdrawn");
});

// Step13.2: the mirror case. A publish issued BEFORE a newer withdrawal but delivered after it must not resurrect the
// outlet. Ties go to the withdrawal in either arrival order. An unstamped command (old Control Center) is deferred
// with a retryable 425 once the outlet has stamped versions, so an upgraded runner delivers it with its issue time.
const activeOf = async (canonical: string) => {
  const head = await db.collection("place_publication_heads").doc(canonical).get();
  return (await db.collection("place_publications").doc(String(head.data()?.activePublicationId)).get()).data() ?? {};
};

test("emulator: a stale publish delivered after a newer withdrawal is superseded and the outlet stays withdrawn", {skip}, async () => {
  const masterRegistryId = randomUUID();
  const t0 = Date.now() - 60_000;
  const first = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: issued(t0, 0)});
  const canonical = String(first.body.canonicalPlaceId);
  const staleId = `stale-publish-${randomUUID()}`;
  // P_old is issued at t0+10s but held; the withdrawal issued at t0+20s is delivered first.
  const wd = await bridge({...command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}), issuedAt: issued(t0, 20_000)});
  assert.equal(wd.body.publicationStatus, "withdrawn");
  const before = await versions(canonical);
  const late = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture, staleId), issuedAt: issued(t0, 10_000)});
  assert.equal(late.code, 200, JSON.stringify(late.body));
  assert.equal(late.body.superseded, true);
  assert.equal(late.body.publicationStatus, "withdrawn");
  assert.equal(await versions(canonical), before, "a superseded publish writes no version");
  assert.equal((await activeOf(canonical)).publicationStatus, "withdrawn");
  const source = await prepareRecommendationSource([], ctx("e"), Date.now());
  assert.equal(source.candidates.some((c) => c.placeId === canonical), false);
  assert.notEqual((await deliverRecommendation(`s132-${randomUUID()}`, source, ctx("e"), Date.now()))?.primary.placeId, canonical);

  // Re-delivery of the same stale command (runner retry) stays superseded and adds nothing.
  const again = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture, staleId), issuedAt: issued(t0, 10_000)});
  assert.equal(again.code, 200); assert.equal(again.body.superseded, true);
  assert.equal(await versions(canonical), before);

  // A republish genuinely issued after the withdrawal still works.
  const republish = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: issued(t0, 30_000)});
  assert.equal(republish.code, 200); assert.equal(republish.body.superseded, undefined);
  assert.equal((await activeOf(canonical)).publicationStatus, "published");
  assert.equal(await versions(canonical), before + 1);
});

test("emulator: equal issue times resolve to withdrawn whichever command arrives last", {skip}, async () => {
  for (const order of ["publish-then-withdraw", "withdraw-then-publish"]) {
    const masterRegistryId = randomUUID();
    const t0 = Date.now() - 60_000;
    const first = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: issued(t0, 0)});
    const canonical = String(first.body.canonicalPlaceId);
    const same = issued(t0, 15_000);
    const p = () => bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: same});
    const w = () => bridge({...command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}), issuedAt: same});
    if (order === "publish-then-withdraw") { assert.equal((await p()).code, 200); assert.equal((await w()).code, 200); }
    else { assert.equal((await w()).code, 200); const late = await p(); assert.equal(late.code, 200); assert.equal(late.body.superseded, true); }
    assert.equal((await activeOf(canonical)).publicationStatus, "withdrawn", order);
  }
});

test("emulator: an unstamped command is deferred (425, retryable) once the outlet has stamped versions", {skip}, async () => {
  const masterRegistryId = randomUUID();
  const t0 = Date.now() - 60_000;
  const first = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: issued(t0, 0)});
  const canonical = String(first.body.canonicalPlaceId);
  await bridge({...command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}), issuedAt: issued(t0, 5_000)});
  const before = await versions(canonical);
  const unstampedId = `old-cc-${randomUUID()}`;
  const deferred = await bridge(command("place.publish_master_registry", masterRegistryId, fixture, unstampedId));
  assert.equal(deferred.code, 425, JSON.stringify(deferred.body));
  assert.equal(await versions(canonical), before);
  assert.equal((await activeOf(canonical)).publicationStatus, "withdrawn");
  // The same queued row delivered later by an upgraded runner carries its issue time and is ordered normally.
  const stamped = await bridge({...command("place.publish_master_registry", masterRegistryId, fixture, unstampedId), issuedAt: issued(t0, 2_000)});
  assert.equal(stamped.code, 200); assert.equal(stamped.body.superseded, true);
  // An unstamped withdrawal against a stamped PUBLISHED version is deferred as well (no write).
  await bridge({...command("place.publish_master_registry", masterRegistryId, fixture), issuedAt: issued(t0, 30_000)});
  const published = await versions(canonical);
  const wdUnstamped = await bridge(command("place.withdraw_master_registry", masterRegistryId, {canonicalPlaceId: canonical}));
  assert.equal(wdUnstamped.code, 425);
  assert.equal(await versions(canonical), published);
  assert.equal((await activeOf(canonical)).publicationStatus, "published");
});
