/**
 * QA-DEV17 — Feed Poll create/vote/close against the REAL Firestore emulator.
 * Run: npm run test:emulator:feedPoll. Skipped when the emulator is not up.
 */
import test from "node:test";
import assert from "node:assert/strict";
import {initializeApp, App} from "firebase-admin/app";
import {getFirestore, FieldValue, Firestore} from "firebase-admin/firestore";

import {
  closeFeedPollTx,
  createFeedPollPost,
  deletePollVotes,
  PollError,
  voteFeedPollTx,
} from "../../feedPollService";
import {validateFeedPoll} from "../../pollValidation";

const EMU = process.env.FIRESTORE_EMULATOR_HOST;
const skip = EMU ?
  false :
  "FIRESTORE_EMULATOR_HOST unset (run via npm run test:emulator:feedPoll)";

let app: App | undefined;
let seq = 0;

function db(): Firestore {
  if (!app) {
    app = initializeApp({projectId: process.env.GCLOUD_PROJECT ?? "demo-mm"});
  }
  return getFirestore(app);
}

function author(uid: string) {
  return {uid, displayName: "Tester", username: null, photoUrl: null, avatarPreset: null};
}

async function seedPoll(
  opts: {uid?: string; options?: string[]; visibility?: string} = {},
): Promise<string> {
  const uid = opts.uid ?? `author_${seq++}`;
  const v = validateFeedPoll({
    question: "Makan mana?",
    options: opts.options ?? ["Nasi Lemak", "Roti Canai"],
  });
  assert.equal(v.ok, true);
  if (!v.ok) throw new Error("seed invalid");
  return createFeedPollPost(db(), FieldValue, {
    author: author(uid),
    text: "",
    poll: v.poll,
    visibility: opts.visibility ?? "public",
    groupId: null,
    timeSlot: "dinner",
  });
}

async function pollOf(postId: string) {
  const snap = await db().collection("feed_posts").doc(postId).get();
  return snap.data()?.poll as {
    options: Array<{key: string; votes: number}>;
    totalVotes: number;
    status: string;
  };
}
const votes = (p: {options: Array<{key: string; votes: number}>}, key: string) =>
  p.options.find((o) => o.key === key)?.votes ?? -1;

test("emulator: create writes a first-class poll post", {skip}, async () => {
  const postId = await seedPoll();
  const snap = await db().collection("feed_posts").doc(postId).get();
  const d = snap.data()!;
  assert.equal(d.postType, "poll");
  assert.equal(d.visibility, "public");
  assert.equal(d.likeCount, 0);
  assert.equal(d.commentEnabled, true);
  assert.equal(d.poll.status, "open");
  assert.equal(d.poll.totalVotes, 0);
  assert.equal(d.poll.options.length, 2);
});

test("emulator: first vote records vote + increments total", {skip}, async () => {
  const postId = await seedPoll();
  const r = await voteFeedPollTx(db(), FieldValue, {postId, uid: "u1", optionKey: "o0"});
  assert.equal(r.status, "OK");
  const p = await pollOf(postId);
  assert.equal(p.totalVotes, 1);
  assert.equal(votes(p, "o0"), 1);
  assert.equal(votes(p, "o1"), 0);
  const vote = await db().doc(`feed_posts/${postId}/pollVotes/u1`).get();
  assert.equal(vote.data()?.optionKey, "o0");
});

test("emulator: change vote moves count atomically, total unchanged", {skip}, async () => {
  const postId = await seedPoll();
  await voteFeedPollTx(db(), FieldValue, {postId, uid: "u1", optionKey: "o0"});
  await voteFeedPollTx(db(), FieldValue, {postId, uid: "u1", optionKey: "o1"});
  const p = await pollOf(postId);
  assert.equal(p.totalVotes, 1);
  assert.equal(votes(p, "o0"), 0);
  assert.equal(votes(p, "o1"), 1);
});

test("emulator: re-voting same option is idempotent (NOOP)", {skip}, async () => {
  const postId = await seedPoll();
  await voteFeedPollTx(db(), FieldValue, {postId, uid: "u1", optionKey: "o0"});
  const r = await voteFeedPollTx(db(), FieldValue, {postId, uid: "u1", optionKey: "o0"});
  assert.equal(r.status, "NOOP");
  const p = await pollOf(postId);
  assert.equal(p.totalVotes, 1);
  assert.equal(votes(p, "o0"), 1);
});

test("emulator: two users → total 2", {skip}, async () => {
  const postId = await seedPoll();
  await voteFeedPollTx(db(), FieldValue, {postId, uid: "uA", optionKey: "o0"});
  await voteFeedPollTx(db(), FieldValue, {postId, uid: "uB", optionKey: "o1"});
  const p = await pollOf(postId);
  assert.equal(p.totalVotes, 2);
  assert.equal(votes(p, "o0"), 1);
  assert.equal(votes(p, "o1"), 1);
});

test("emulator: invalid option key denied", {skip}, async () => {
  const postId = await seedPoll();
  await assert.rejects(
    () => voteFeedPollTx(db(), FieldValue, {postId, uid: "u1", optionKey: "o9"}),
    (e: unknown) => e instanceof PollError && e.code === "invalid-argument");
});

test("emulator: close by non-author denied; author closes; vote-after-close denied", {skip}, async () => {
  const postId = await seedPoll({uid: "owner"});
  await assert.rejects(
    () => closeFeedPollTx(db(), FieldValue, {postId, uid: "intruder", isAdmin: false}),
    (e: unknown) => e instanceof PollError && e.code === "permission-denied");
  const c = await closeFeedPollTx(db(), FieldValue, {postId, uid: "owner", isAdmin: false});
  assert.equal(c.status, "OK");
  assert.equal((await pollOf(postId)).status, "closed");
  await assert.rejects(
    () => voteFeedPollTx(db(), FieldValue, {postId, uid: "u1", optionKey: "o0"}),
    (e: unknown) => e instanceof PollError && e.code === "failed-precondition");
});

test("emulator: admin may close another author's poll", {skip}, async () => {
  const postId = await seedPoll({uid: "owner2"});
  const c = await closeFeedPollTx(db(), FieldValue, {postId, uid: "mod", isAdmin: true});
  assert.equal(c.status, "OK");
  assert.equal((await pollOf(postId)).status, "closed");
});

test("emulator: concurrent distinct-user votes do not corrupt totals", {skip}, async () => {
  const postId = await seedPoll();
  const N = 12;
  await Promise.all(
    Array.from({length: N}, (_, i) =>
      voteFeedPollTx(db(), FieldValue, {
        postId,
        uid: `c${i}`,
        optionKey: i % 2 === 0 ? "o0" : "o1",
      })),
  );
  const p = await pollOf(postId);
  assert.equal(p.totalVotes, N);
  assert.equal(votes(p, "o0") + votes(p, "o1"), N);
});

// ---------------- QA-DEV18 orphan-vote cleanup ----------------

async function voteCount(postId: string): Promise<number> {
  const snap = await db()
    .collection("feed_posts").doc(postId).collection("pollVotes").get();
  return snap.size;
}

test("cleanup: poll with 0 votes → deletePollVotes returns 0 (idempotent)", {skip}, async () => {
  const postId = await seedPoll();
  assert.equal(await deletePollVotes(db(), postId), 0);
  assert.equal(await voteCount(postId), 0);
});

test("cleanup: single vote doc removed", {skip}, async () => {
  const postId = await seedPoll();
  await voteFeedPollTx(db(), FieldValue, {postId, uid: "v1", optionKey: "o0"});
  assert.equal(await voteCount(postId), 1);
  assert.equal(await deletePollVotes(db(), postId), 1);
  assert.equal(await voteCount(postId), 0);
});

test("cleanup: many votes all removed (batched)", {skip}, async () => {
  const postId = await seedPoll();
  for (let i = 0; i < 7; i++) {
    await voteFeedPollTx(db(), FieldValue,
      {postId, uid: `m${i}`, optionKey: i % 2 === 0 ? "o0" : "o1"});
  }
  assert.equal(await voteCount(postId), 7);
  // Small batchSize to force multiple delete pages.
  assert.equal(await deletePollVotes(db(), postId, {batchSize: 2}), 7);
  assert.equal(await voteCount(postId), 0);
});

test("cleanup: idempotent on repeat (second call removes nothing)", {skip}, async () => {
  const postId = await seedPoll();
  await voteFeedPollTx(db(), FieldValue, {postId, uid: "v1", optionKey: "o0"});
  assert.equal(await deletePollVotes(db(), postId), 1);
  assert.equal(await deletePollVotes(db(), postId), 0);
  assert.equal(await voteCount(postId), 0);
});

test("cleanup: touches ONLY the target post (other poll + group poll intact)", {skip}, async () => {
  const a = await seedPoll();
  const b = await seedPoll();
  await voteFeedPollTx(db(), FieldValue, {postId: a, uid: "x", optionKey: "o0"});
  await voteFeedPollTx(db(), FieldValue, {postId: b, uid: "y", optionKey: "o0"});
  // A group poll vote lives under a DIFFERENT path — must be untouched.
  await db().doc("groups/g1/polls/p1/votes/z").set({uid: "z", optionKey: "o0"});

  assert.equal(await deletePollVotes(db(), a), 1);
  assert.equal(await voteCount(a), 0);
  assert.equal(await voteCount(b), 1, "other feed poll votes must remain");
  const gp = await db().doc("groups/g1/polls/p1/votes/z").get();
  assert.equal(gp.exists, true, "group poll votes must be untouched");
});
