// Step11 — ujian rules kedai disimpan + pautan ditampal (Emulator Suite).
// Jalankan dari AKAR REPO:
//   firebase emulators:exec --project demo-makanmana-qa --only firestore \
//     "node rules_test/saved_places_test.mjs"
//
// Membuktikan: rekod users/{uid}/saved_outlets & saved_links PERIBADI (akaun
// lain / tanpa log masuk tidak boleh baca, senarai, cipta, ubah atau padam);
// simpanan berulang TIDAK boleh tindih/menduakan (tiada kemas kini outlet;
// pautan dikunci kepada sha256(url)); bentuk rekod & padanan manual disahkan.
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection,
  serverTimestamp, deleteField, Timestamp,
} from 'firebase/firestore';

let passed = 0, failed = 0;
async function check(name, fn) {
  try { await fn(); passed++; console.log(`PASS  ${name}`); }
  catch (e) { failed++; console.log(`FAIL  ${name}: ${e.message?.slice(0, 160)}`); }
}

const env = await initializeTestEnvironment({
  projectId: 'demo-saved-places-rules',
  firestore: { rules: readFileSync('firestore.rules', 'utf8') },
});

const alice = env.authenticatedContext('alice').firestore();
const bob = env.authenticatedContext('bob').firestore();
const anon = env.unauthenticatedContext().firestore();

const outlet = (db, uid, id) => doc(db, 'users', uid, 'saved_outlets', id);
const link = (db, uid, id) => doc(db, 'users', uid, 'saved_links', id);
const sha = (s) => createHash('sha256').update(s, 'utf8').digest('hex');
const URL1 = 'https://maps.app.goo.gl/AbC123';
const L1 = sha(URL1);
const goodOutlet = (id = 'PLC-STEP9R-0002') => ({
  canonicalPlaceId: id, name: 'Synthetic Step9R Second Outlet',
  branch: 'Bangi', savedAt: serverTimestamp(),
});
const goodLink = () => ({
  url: URL1, host: 'maps.app.goo.gl', status: 'link_saved',
  savedAt: serverTimestamp(),
});
const matchFields = (id = 'PLC-STEP9R-0002') => ({
  status: 'matched', matchedCanonicalPlaceId: id,
  matchedName: 'Synthetic Step9R Second Outlet', matchedBranch: 'Bangi',
  matchedAt: serverTimestamp(),
});

// ---------- saved_outlets ----------
await check('owner can save an outlet keyed by its canonical ID', () =>
  assertSucceeds(setDoc(outlet(alice, 'alice', 'PLC-STEP9R-0002'), goodOutlet())));
await check('owner can read and list own saved outlets', async () => {
  await assertSucceeds(getDoc(outlet(alice, 'alice', 'PLC-STEP9R-0002')));
  const s = await assertSucceeds(getDocs(collection(alice, 'users', 'alice', 'saved_outlets')));
  if (s.size !== 1) throw new Error(`expected 1 record, got ${s.size}`);
});
await check('repeated save of the same outlet cannot overwrite (no update)', () =>
  assertFails(setDoc(outlet(alice, 'alice', 'PLC-STEP9R-0002'), goodOutlet())));
await check('saved outlet cannot be edited in place', () =>
  assertFails(updateDoc(outlet(alice, 'alice', 'PLC-STEP9R-0002'), { name: 'Lain' })));
await check('still exactly one record after the repeated save', async () => {
  const s = await getDocs(collection(alice, 'users', 'alice', 'saved_outlets'));
  if (s.size !== 1) throw new Error(`expected 1 record, got ${s.size}`);
});
await check('other account cannot read a saved outlet', () =>
  assertFails(getDoc(outlet(bob, 'alice', 'PLC-STEP9R-0002'))));
await check('other account cannot list saved outlets', () =>
  assertFails(getDocs(collection(bob, 'users', 'alice', 'saved_outlets'))));
await check('other account cannot create in someone else\'s list', () =>
  assertFails(setDoc(outlet(bob, 'alice', 'PLC-OTHER'), goodOutlet('PLC-OTHER'))));
await check('other account cannot delete someone else\'s outlet', () =>
  assertFails(deleteDoc(outlet(bob, 'alice', 'PLC-STEP9R-0002'))));
await check('signed-out client cannot read or write', async () => {
  await assertFails(getDoc(outlet(anon, 'alice', 'PLC-STEP9R-0002')));
  await assertFails(setDoc(outlet(anon, 'alice', 'PLC-X'), goodOutlet('PLC-X')));
});
await check('canonical field must equal the document ID', () =>
  assertFails(setDoc(outlet(alice, 'alice', 'PLC-A1'), goodOutlet('PLC-B1'))));
await check('extra fields are refused', () =>
  assertFails(setDoc(outlet(alice, 'alice', 'PLC-E1'), { ...goodOutlet('PLC-E1'), rating: 5 })));
await check('client-chosen savedAt is refused (must be server time)', () =>
  assertFails(setDoc(outlet(alice, 'alice', 'PLC-T1'),
    { ...goodOutlet('PLC-T1'), savedAt: Timestamp.fromDate(new Date('2020-01-01')) })));
await check('name over 200 characters is refused', () =>
  assertFails(setDoc(outlet(alice, 'alice', 'PLC-N1'),
    { ...goodOutlet('PLC-N1'), name: 'x'.repeat(201) })));
await check('untrimmed canonical ID is refused', () =>
  assertFails(setDoc(outlet(alice, 'alice', ' PLC-S1'), goodOutlet(' PLC-S1'))));
await check('bob saving the same outlet is a separate private record', async () => {
  await assertSucceeds(setDoc(outlet(bob, 'bob', 'PLC-STEP9R-0002'), goodOutlet()));
  await assertSucceeds(deleteDoc(outlet(bob, 'bob', 'PLC-STEP9R-0002')));
});

// ---------- saved_links ----------
await check('owner can save a pasted link keyed by sha256(url)', () =>
  assertSucceeds(setDoc(link(alice, 'alice', L1), goodLink())));
await check('repeated paste of the same link cannot overwrite', () =>
  assertFails(setDoc(link(alice, 'alice', L1), goodLink())));
await check('link ID that is not sha256(url) is refused', () =>
  assertFails(setDoc(link(alice, 'alice', sha('https://other.example/a')), goodLink())));
await check('upper-case hex ID is refused (lower-case only)', () =>
  assertFails(setDoc(link(alice, 'alice', L1.toUpperCase()), goodLink())));
await check('non-http(s) link is refused', async () => {
  const bad = 'javascript:alert(1)';
  await assertFails(setDoc(link(alice, 'alice', sha(bad)), { ...goodLink(), url: bad }));
});
await check('link with whitespace is refused', async () => {
  const bad = 'https://a.example/x y';
  await assertFails(setDoc(link(alice, 'alice', sha(bad)), { ...goodLink(), url: bad }));
});
await check('a new link cannot be created already matched', async () => {
  const u = 'https://maps.app.goo.gl/NewOne';
  await assertFails(setDoc(link(alice, 'alice', sha(u)),
    { url: u, host: 'maps.app.goo.gl', savedAt: serverTimestamp(), ...matchFields() }));
});
await check('other account cannot read, list or change a link', async () => {
  await assertFails(getDoc(link(bob, 'alice', L1)));
  await assertFails(getDocs(collection(bob, 'users', 'alice', 'saved_links')));
  await assertFails(updateDoc(link(bob, 'alice', L1), matchFields()));
  await assertFails(deleteDoc(link(bob, 'alice', L1)));
});
await check('owner can match the link manually', () =>
  assertSucceeds(updateDoc(link(alice, 'alice', L1), matchFields())));
await check('match must carry server time and a valid canonical ID', async () => {
  await assertFails(updateDoc(link(alice, 'alice', L1),
    { ...matchFields(), matchedAt: Timestamp.fromDate(new Date('2020-01-01')) }));
  await assertFails(updateDoc(link(alice, 'alice', L1),
    { ...matchFields(' PLC-BAD') }));
});
await check('url, host and savedAt are immutable', async () => {
  await assertFails(updateDoc(link(alice, 'alice', L1), { url: 'https://evil.example/x' }));
  await assertFails(updateDoc(link(alice, 'alice', L1), { host: 'evil.example' }));
  await assertFails(updateDoc(link(alice, 'alice', L1), { savedAt: serverTimestamp() }));
});
await check('owner can change the match to another outlet', () =>
  assertSucceeds(updateDoc(link(alice, 'alice', L1), matchFields('PLC-STEP10-PAGE-01'))));
await check('owner can remove the match (back to "Pautan disimpan")', () =>
  assertSucceeds(updateDoc(link(alice, 'alice', L1), {
    status: 'link_saved', matchedCanonicalPlaceId: deleteField(),
    matchedName: deleteField(), matchedBranch: deleteField(), matchedAt: deleteField(),
  })));
await check('"link_saved" cannot keep stale match fields', async () => {
  await assertSucceeds(updateDoc(link(alice, 'alice', L1), matchFields()));
  await assertFails(updateDoc(link(alice, 'alice', L1), { status: 'link_saved' }));
});
await check('unknown status is refused', () =>
  assertFails(updateDoc(link(alice, 'alice', L1), { status: 'verified' })));
await check('owner can delete own link and outlet', async () => {
  await assertSucceeds(deleteDoc(link(alice, 'alice', L1)));
  await assertSucceeds(deleteDoc(outlet(alice, 'alice', 'PLC-STEP9R-0002')));
});

await env.cleanup();
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
