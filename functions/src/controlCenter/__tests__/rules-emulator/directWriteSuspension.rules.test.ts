/**
 * Phase 1C-A1.2 — client-perspective rules tests proving accountActive() blocks
 * a SUSPENDED account from every newly-guarded DIRECT-WRITE mutation path, while
 * ACTIVE and LEGACY (no accountStatus) users are unaffected and reads/allowlist
 * paths still work. Run: npm run test:rules.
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
import {doc, setDoc, getDoc} from "firebase/firestore";

const HOST = process.env.FIRESTORE_EMULATOR_HOST;
if (!HOST) {
  throw new Error("FIRESTORE_EMULATOR_HOST unset — run via `npm run test:rules`.");
}
const [host, portStr] = HOST.split(":");
const PROJECT_ID = "demo-mm-directwrite-rules";

let env: RulesTestEnvironment;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: readFileSync(resolve(process.cwd(), "..", "firestore.rules"), "utf8"),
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
});

/** Seed a user doc: "active" | "suspended" | "legacy" (no accountStatus field). */
async function seedUser(uid: string, kind: "active" | "suspended" | "legacy") {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const data: Record<string, unknown> =
      kind === "legacy" ? {displayName: uid} : {displayName: uid, accountStatus: kind};
    await setDoc(doc(ctx.firestore(), `users/${uid}`), data);
  });
}
async function seedRaw(path: string, data: Record<string, unknown>) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), path), data);
  });
}
function db(uid: string) {
  return env.authenticatedContext(uid).firestore();
}

// (collection label, write closure keyed by uid) — one representative mutation
// per domain that a client performs DIRECTLY (not via a guarded callable).
const CASES: {name: string; write: (uid: string) => Promise<unknown>; setup?: () => Promise<void>}[] = [
  {
    name: "messaging: send DM message",
    // threadId = sorted uids joined by '_'; uids have no '_'.
    write: (uid) => setDoc(doc(db(uid), `dm_threads/${uid}_zzz/messages/m1`), {
      senderId: uid, receiverId: "zzz", text: "hi",
    }),
  },
  {
    name: "social: author comment",
    setup: () => seedRaw("feed_posts/p1", {authorUid: "owner", visibility: "public", status: "active", commentEnabled: true}),
    write: (uid) => setDoc(doc(db(uid), "feed_posts/p1/comments/c1"), {authorUid: uid, text: "nice"}),
  },
  {
    name: "wallet: create meal expense",
    write: (uid) => setDoc(doc(db(uid), "meal_expenses/e1"), {userId: uid, amount: 12}),
  },
  {
    name: "wallet: create group bill",
    write: (uid) => setDoc(doc(db(uid), "group_bills/b1"), {hostId: uid, participantUids: [uid], totalAmount: 50}),
  },
  {
    name: "wallet: write budget profile",
    write: (uid) => setDoc(doc(db(uid), `budget_profiles/${uid}`), {monthlyLimit: 500}),
  },
  {
    name: "group: create group-decision session",
    write: (uid) => setDoc(doc(db(uid), "group_sessions/s1"), {createdBy: uid, title: "Lunch"}),
  },
  {
    name: "fit: write fitness profile",
    write: (uid) => setDoc(doc(db(uid), `fitness_profiles/${uid}`), {selectedSportMood: "cardio"}),
  },
  {
    name: "fit: log body measurement",
    write: (uid) => setDoc(doc(db(uid), `body_measurements/${uid}`), {latestWeightKg: 70}),
  },
  {
    name: "fit: create meal log",
    write: (uid) => setDoc(doc(db(uid), "meal_logs/ml1"), {userId: uid, kcal: 500}),
  },
  {
    name: "profile: write user_profiles",
    write: (uid) => setDoc(doc(db(uid), `user_profiles/${uid}`), {bio: "hello"}),
  },
  {
    name: "save: bookmark saved_post",
    write: (uid) => setDoc(doc(db(uid), `users/${uid}/saved_posts/p1`), {postId: "p1", postOwnerId: "owner", createdAt: 1}),
  },
];

for (const c of CASES) {
  test(`${c.name}: ACTIVE allowed`, async () => {
    if (c.setup) await c.setup();
    await seedUser("uActive", "active");
    await assertSucceeds(c.write("uActive"));
  });
  test(`${c.name}: LEGACY (no accountStatus) allowed`, async () => {
    if (c.setup) await c.setup();
    await seedUser("uLegacy", "legacy");
    await assertSucceeds(c.write("uLegacy"));
  });
  test(`${c.name}: SUSPENDED denied`, async () => {
    if (c.setup) await c.setup();
    await seedUser("uSusp", "suspended");
    await assertFails(c.write("uSusp"));
  });
}

test("suspended user can STILL READ own data (privacy/read unchanged)", async () => {
  await seedUser("uSusp", "suspended");
  await seedRaw("meal_expenses/e9", {userId: "uSusp", amount: 5});
  await assertSucceeds(getDoc(doc(db("uSusp"), "meal_expenses/e9")));
});

test("suspended user CAN file an account-deletion request (allowlist)", async () => {
  await seedUser("uSusp", "suspended");
  await assertSucceeds(
    setDoc(doc(db("uSusp"), "deletion_requests/uSusp"), {uid: "uSusp", status: "pending", source: "app"})
  );
});

test("suspended user CAN write telemetry event (documented allowlist)", async () => {
  await seedUser("uSusp", "suspended");
  await assertSucceeds(
    setDoc(doc(db("uSusp"), "events/ev1"), {userId: "uSusp", eventType: "app_open"})
  );
});
