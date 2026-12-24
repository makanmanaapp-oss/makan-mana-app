/**
 * Data sendiri hujung ke hujung pada emulator Firestore: kolam kawasan, carian,
 * check-in dan syor. Tiada rangkaian luar.
 */
import {strict as assert} from "node:assert";
import {beforeEach, test} from "node:test";

import {db} from "../../../../config/firebase";
import {getAreaCandidatePool} from "../../../../services/areaCandidatePoolService";
import {searchOwnPlaces} from "../../../../services/ownPlaceSearchService";
import {setPlaceVouch} from "../../../../callable/placeVouchControl";
import {createFeedPost} from "../../../../callable/createFeedPost";
import {searchCheckinPlaces} from "../../../../callable/searchCheckinPlaces";
import {storageCellForPlace} from "../../coverage/areaCandidatePool";
import {buildMasterRegistryCandidate} from "../../canonical/masterRegistryCandidate";

if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error("FIRESTORE_EMULATOR_HOST unset");

const lat = 3.2300, lng = 101.4400;
const now = Date.now();

async function publish(id: string, name: string, address: string) {
  await db.doc(`place_registry/${id}`).set({canonicalPlaceId: id, provenanceSource: "makanmana_master_registry", lifecycleStatus: "active"});
  await db.doc(`place_publication_heads/${id}`).set({canonicalPlaceId: id, activePublicationId: `pub-${id}`});
  await db.doc(`place_publications/pub-${id}`).set({canonicalPlaceId: id, publicationStatus: "published", blocked: false,
    title: name, address, lat, lng, businessStatus: "active"});
}
// eslint-disable-next-line @typescript-eslint/no-explicit-any
const call = (fn: any, uid: string | null, data: unknown) =>
  fn.run({data, auth: uid ? {uid, token: {}} : undefined, rawRequest: {}});

beforeEach(async () => {
  for (const c of ["place_registry", "place_publication_heads", "place_publications", "area_place_cache", "place_vouches", "place_vouch_stats", "users"]) {
    const s = await db.collection(c).get();
    await Promise.all(s.docs.map((d) => d.ref.delete()));
  }
});

test("kolam kawasan: kedai sendiri sahaja, tiada tulisan, tiada foto luar", async () => {
  const own = buildMasterRegistryCandidate({canonicalPlaceId: "PLC-1", name: "Warung Kita", latitude: lat, longitude: lng});
  const foreign = {...own, placeId: "ChIJ_lama", canonicalPlaceId: undefined, name: "Kedai pembekal"};
  delete (foreign as Record<string, unknown>).canonicalPlaceId;
  await db.collection("area_place_cache").doc(storageCellForPlace(lat, lng)).set({
    candidates: [{...own, photoUrl: "https://lh3.googleusercontent.com/x"}, foreign], updatedAt: 1,
  });
  const pool = await getAreaCandidatePool({lat, lng, radiusMeters: 3000, now});
  assert.deepEqual(pool.candidates.map((p) => p.placeId), ["PLC-1"]);
  assert.equal(pool.candidates[0].photoUrl, null);
  assert.equal((await db.collection("area_place_cache").get()).size, 1);
  assert.equal((await db.collection("place_details").get()).size, 0);
});

test("carian nama kawasan mencari seluruh daftar, tanpa jarak rekaan", async () => {
  await publish("PLC-1", "Warung Kita", "Jalan 1, Puncak Alam, Selangor");
  await publish("PLC-2", "Nasi Kandar Utara", "Alor Setar, Kedah");
  const noOrigin = await searchOwnPlaces({query: "puncak alam", now});
  assert.deepEqual(noOrigin.map((p) => [p.placeId, p.distanceKm]), [["PLC-1", 0]]);
  const far = await searchOwnPlaces({query: "warung", lat: 5.4, lng: 100.3, now});
  assert.ok(far[0].distanceKm > 200);
  assert.deepEqual(await searchOwnPlaces({query: "tiada", now}), []);
  const checkin = await call(searchCheckinPlaces, "u1", {query: "Warung"});
  assert.equal(checkin.places[0].provider, "makanmana");
  await assert.rejects(call(searchCheckinPlaces, null, {query: "Warung"}));
});

test("check-in: nama dan ID datang daripada data kita, bukan daripada klien", async () => {
  await publish("PLC-1", "Warung Kita", "Puncak Alam");
  const post = async (checkinPlace: object) => {
    const r = await call(createFeedPost, "u1", {postType: "checkin", placeName: "Nama klien", placeId: "PLC-X", checkinPlace});
    return (await db.doc(`feed_posts/${r.postId}`).get()).data()!;
  };
  const own = await post({placeId: "PLC-1", isManual: false});
  assert.deepEqual([own.placeId, own.placeName, own.placeVerified], ["PLC-1", "Warung Kita", true]);
  const fake = await post({placeId: "PLC-PALSU", verified: true});
  assert.deepEqual([fake.placeId, fake.placeName, fake.placeVerified], [null, "Nama klien", false]);
});

test("syor: satu undi seakaun walaupun serentak; tukar dan buang kekal tepat", async () => {
  await publish("PLC-1", "Warung Kita", "Puncak Alam");
  const vote = (uid: string, data: object) => call(setPlaceVouch, uid, {canonicalPlaceId: "PLC-1", ...data});
  await Promise.all([1, 2, 3].map(() => vote("u1", {recommend: true, tags: ["tasty"]})));
  const second = await vote("u2", {recommend: false});
  assert.deepEqual([second.stats.up, second.stats.down, second.stats.tags.tasty], [1, 1, 1]);
  const removed = await vote("u1", {recommend: null});
  assert.deepEqual([removed.stats.up, removed.stats.down], [0, 1]);
  await vote("u1", {recommend: null});
  assert.deepEqual((await db.doc("place_vouch_stats/PLC-1").get()).data()?.up, 0);
  await assert.rejects(call(setPlaceVouch, "u1", {canonicalPlaceId: "PLC-TIADA", recommend: true}));
  await assert.rejects(call(setPlaceVouch, "u1", {canonicalPlaceId: "PLC-1", recommend: true, tags: ["x"]}));
  await db.doc("users/u3").set({accountStatus: "suspended"});
  await assert.rejects(vote("u3", {recommend: true}));
});
