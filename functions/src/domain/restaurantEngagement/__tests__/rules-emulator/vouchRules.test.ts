/** Undi syor: peribadi kepada pengundi, jumlah boleh dibaca, tulisan pelayan sahaja. */
import {after, before, test} from "node:test";
import {readFileSync} from "node:fs";
import {resolve} from "node:path";
import {assertFails, assertSucceeds, initializeTestEnvironment, RulesTestEnvironment} from "@firebase/rules-unit-testing";
import {collection, deleteDoc, doc, getDoc, getDocs, serverTimestamp, setDoc, updateDoc} from "firebase/firestore";

const HOST = process.env.FIRESTORE_EMULATOR_HOST;
if (!HOST) throw new Error("FIRESTORE_EMULATOR_HOST unset — run via `npm run test:rules`.");
const [host, port] = HOST.split(":");
let env: RulesTestEnvironment;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-mm-vouch-rules",
    firestore: {rules: readFileSync(resolve(process.cwd(), "..", "firestore.rules"), "utf8"), host, port: Number(port)},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "place_vouches/v1"), {uid: "alice", canonicalPlaceId: "PLC-1", recommend: true, tags: []});
    await setDoc(doc(ctx.firestore(), "place_vouch_stats/PLC-1"), {up: 1, down: 0});
  });
});
after(async () => { if (env) await env.cleanup(); });

test("undi hanya dibaca pemiliknya; tiada senarai pengundi", async () => {
  const alice = env.authenticatedContext("alice").firestore();
  const bob = env.authenticatedContext("bob").firestore();
  await assertSucceeds(getDoc(doc(alice, "place_vouches/v1")));
  await assertSucceeds(getDoc(doc(bob, "place_vouches/belum-ada")));
  await assertFails(getDoc(doc(bob, "place_vouches/v1")));
  await assertFails(getDocs(collection(alice, "place_vouches")));
});

test("jumlah dibaca pengguna log masuk; klien tidak boleh menulis apa-apa", async () => {
  const alice = env.authenticatedContext("alice").firestore();
  await assertSucceeds(getDoc(doc(alice, "place_vouch_stats/PLC-1")));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), "place_vouch_stats/PLC-1")));
  await assertFails(setDoc(doc(alice, "place_vouch_stats/PLC-1"), {up: 999, down: 0}));
  await assertFails(updateDoc(doc(alice, "place_vouches/v1"), {recommend: false}));
  await assertFails(deleteDoc(doc(alice, "place_vouches/v1")));
});

test("pernah pergi: peribadi, sekali, masa pelayan", async () => {
  const alice = env.authenticatedContext("alice").firestore();
  const bob = env.authenticatedContext("bob").firestore();
  const ref = doc(alice, "users/alice/visited_outlets/PLC-1");
  const good = {canonicalPlaceId: "PLC-1", name: "Kedai", visitedAt: serverTimestamp()};
  await assertFails(setDoc(doc(bob, "users/alice/visited_outlets/PLC-1"), good));
  await assertFails(setDoc(ref, {...good, visitedAt: new Date(0)}));
  await assertFails(setDoc(ref, {...good, rating: 5}));
  await assertSucceeds(setDoc(ref, good));
  await assertFails(setDoc(ref, good));
  await assertFails(getDoc(doc(bob, "users/alice/visited_outlets/PLC-1")));
  await assertSucceeds(deleteDoc(ref));
});
