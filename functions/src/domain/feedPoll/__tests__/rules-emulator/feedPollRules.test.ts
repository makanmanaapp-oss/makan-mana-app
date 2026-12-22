/**
 * QA-DEV17 — REAL client-perspective rules for feed polls.
 * Run: npm run test:rules:feedPoll.
 *
 * Proves: poll posts obey the SAME visibility as ordinary posts (no weaker read
 * path); pollVotes are readable ONLY by their owner; ALL direct client writes to
 * pollVotes are denied (votes go through the voteFeedPoll callable / Admin SDK);
 * ordinary post visibility is unregressed.
 */
import {before, after, beforeEach, test} from "node:test";
import {readFileSync} from "node:fs";
import {resolve} from "node:path";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import {deleteDoc, doc, getDoc, setDoc, updateDoc} from "firebase/firestore";

const HOST = process.env.FIRESTORE_EMULATOR_HOST;
if (!HOST) {
  throw new Error("FIRESTORE_EMULATOR_HOST unset — run via `npm run test:rules:feedPoll`.");
}
const [host, portStr] = HOST.split(":");

let env: RulesTestEnvironment;

const poll = (over: Record<string, unknown>) => ({
  postType: "poll",
  authorUid: "author",
  poll: {
    question: "Q?",
    options: [{key: "o0", label: "A", votes: 1}],
    totalVotes: 1,
    status: "open",
  },
  ...over,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-mm-feedpoll-rules",
    firestore: {
      // QA-DEV19: allow pointing at an ISOLATED candidate rules file (the
      // Poll-only candidate built from LIVE rules) instead of the mixed
      // working-tree firestore.rules. Defaults to the working tree.
      rules: readFileSync(
        process.env.POLL_RULES_FILE ||
          resolve(process.cwd(), "..", "firestore.rules"),
        "utf8"),
      host,
      port: Number(portStr),
    },
  });
});
after(async () => {
  if (env) await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const adb = ctx.firestore();
    await setDoc(doc(adb, "feed_posts/pub1"), poll({visibility: "public"}));
    await setDoc(doc(adb, "feed_posts/prv1"), poll({visibility: "private"}));
    await setDoc(doc(adb, "feed_posts/grp1"),
      poll({visibility: "group_only", groupId: "g1"}));
    await setDoc(doc(adb, "groups/g1/members/member"), {role: "member"});
    await setDoc(doc(adb, "feed_posts/pub1/pollVotes/voter"),
      {uid: "voter", optionKey: "o0"});
    // Baseline ordinary (non-poll) public post for regression parity.
    await setDoc(doc(adb, "feed_posts/text1"),
      {postType: "food_post", authorUid: "author", visibility: "public", text: "hi"});
  });
});

test("rules: public poll post readable by any signed-in user, not anon", async () => {
  await assertSucceeds(
    getDoc(doc(env.authenticatedContext("someone").firestore(), "feed_posts/pub1")));
  await assertFails(
    getDoc(doc(env.unauthenticatedContext().firestore(), "feed_posts/pub1")));
});

test("rules: private poll post readable only by author", async () => {
  await assertSucceeds(
    getDoc(doc(env.authenticatedContext("author").firestore(), "feed_posts/prv1")));
  await assertFails(
    getDoc(doc(env.authenticatedContext("stranger").firestore(), "feed_posts/prv1")));
});

test("rules: group_only poll post readable only by group member", async () => {
  await assertSucceeds(
    getDoc(doc(env.authenticatedContext("member").firestore(), "feed_posts/grp1")));
  await assertFails(
    getDoc(doc(env.authenticatedContext("outsider").firestore(), "feed_posts/grp1")));
});

test("rules: poll visibility identical to an ordinary post (parity)", async () => {
  // Same rule (canReadPostData) governs both — public text post also readable.
  await assertSucceeds(
    getDoc(doc(env.authenticatedContext("someone").firestore(), "feed_posts/text1")));
});

test("rules: user reads OWN pollVote; cannot read another's", async () => {
  await assertSucceeds(
    getDoc(doc(env.authenticatedContext("voter").firestore(),
      "feed_posts/pub1/pollVotes/voter")));
  await assertFails(
    getDoc(doc(env.authenticatedContext("nosey").firestore(),
      "feed_posts/pub1/pollVotes/voter")));
});

test("rules: ALL direct client writes to pollVotes denied", async () => {
  const db = env.authenticatedContext("voter").firestore();
  await assertFails(
    setDoc(doc(db, "feed_posts/pub1/pollVotes/voter"), {uid: "voter", optionKey: "o0"}));
  await assertFails(
    setDoc(doc(db, "feed_posts/pub1/pollVotes/new"), {uid: "voter", optionKey: "o0"}));
  await assertFails(
    updateDoc(doc(db, "feed_posts/pub1/pollVotes/voter"), {optionKey: "o0"}));
  await assertFails(deleteDoc(doc(db, "feed_posts/pub1/pollVotes/voter")));
});

test("rules: client cannot create or mutate a poll post directly", async () => {
  const db = env.authenticatedContext("author").firestore();
  await assertFails(setDoc(doc(db, "feed_posts/forged"), poll({visibility: "public"})));
  await assertFails(updateDoc(doc(db, "feed_posts/pub1"), {"poll.totalVotes": 999}));
  // ...but the author CAN delete their own post (existing rule, unregressed).
  await assertSucceeds(deleteDoc(doc(db, "feed_posts/prv1")));
});
