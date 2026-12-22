/**
 * Phase 1C-A1.1 — client-perspective rules tests for account-status protection
 * and admin-bridge store immutability. Run: npm run test:rules.
 *
 * Proves: (a) a normal user cannot forge accountStatus* moderation fields;
 * (b) a suspended user cannot mutate its own users doc; (c) active + legacy
 * (no-status) users remain unaffected; (d) no client can create/read/update/
 * delete admin_audit_events / admin_bridge_requests / admin_bridge_rate.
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
  throw new Error("FIRESTORE_EMULATOR_HOST unset — run via `npm run test:rules`.");
}
const [host, portStr] = HOST.split(":");
const PROJECT_ID = "demo-mm-adminbridge-rules";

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

async function seed(path: string, data: Record<string, unknown>) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), path), data);
  });
}

test("normal user cannot forge accountStatus / suspension metadata", async () => {
  // Seed WITHOUT accountStatus so each write is a genuine change (add), not a
  // no-op the diff would ignore. A normal user must not introduce any of these
  // server-only moderation fields.
  await seed("users/uidA", {displayName: "A"});
  const db = env.authenticatedContext("uidA").firestore();
  await assertFails(updateDoc(doc(db, "users/uidA"), {accountStatus: "suspended"}));
  await assertFails(updateDoc(doc(db, "users/uidA"), {accountStatus: "active"}));
  await assertFails(updateDoc(doc(db, "users/uidA"), {accountStatusReason: "x"}));
  await assertFails(updateDoc(doc(db, "users/uidA"), {accountStatusChangedBy: "me"}));
  await assertFails(updateDoc(doc(db, "users/uidA"), {accountStatusSource: "self"}));
});

test("suspended user cannot mutate its own users doc", async () => {
  await seed("users/uidS", {displayName: "S", accountStatus: "suspended"});
  const db = env.authenticatedContext("uidS").firestore();
  await assertFails(updateDoc(doc(db, "users/uidS"), {displayName: "changed"}));
});

test("active user CAN update non-protected fields (unaffected)", async () => {
  await seed("users/uidB", {displayName: "B", accountStatus: "active"});
  const db = env.authenticatedContext("uidB").firestore();
  await assertSucceeds(updateDoc(doc(db, "users/uidB"), {displayName: "B2"}));
});

test("legacy user with no accountStatus CAN update (backward-compatible)", async () => {
  await seed("users/uidL", {displayName: "L"});
  const db = env.authenticatedContext("uidL").firestore();
  await assertSucceeds(updateDoc(doc(db, "users/uidL"), {bio: "hi"}));
});

test("no client can access admin_audit_events (immutable from clients)", async () => {
  await seed("admin_audit_events/e1", {action: "SUSPEND_USER", actor: "cc"});
  const owner = env.authenticatedContext("uidA").firestore();
  const anon = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(owner, "admin_audit_events/e1")));
  await assertFails(setDoc(doc(owner, "admin_audit_events/e2"), {x: 1}));
  await assertFails(updateDoc(doc(owner, "admin_audit_events/e1"), {action: "x"}));
  await assertFails(deleteDoc(doc(owner, "admin_audit_events/e1")));
  await assertFails(setDoc(doc(anon, "admin_audit_events/e3"), {x: 1}));
});

test("no client can access admin_bridge_requests / admin_bridge_rate", async () => {
  await seed("admin_bridge_requests/user_admin__r1", {status: "done"});
  await seed("admin_bridge_rate/user_admin__1", {count: 1});
  const db = env.authenticatedContext("uidA").firestore();
  await assertFails(getDoc(doc(db, "admin_bridge_requests/user_admin__r1")));
  await assertFails(setDoc(doc(db, "admin_bridge_requests/user_admin__r2"), {x: 1}));
  await assertFails(deleteDoc(doc(db, "admin_bridge_requests/user_admin__r1")));
  await assertFails(getDoc(doc(db, "admin_bridge_rate/user_admin__1")));
  await assertFails(setDoc(doc(db, "admin_bridge_rate/user_admin__2"), {x: 1}));
});
