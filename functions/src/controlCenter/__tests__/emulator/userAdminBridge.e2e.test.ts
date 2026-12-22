/**
 * Phase 1C-A1.1 — REAL controlCenterUserAdminBridge receiver E2E (Firestore
 * emulator). Exercises the actual handler path — method → secret → parse →
 * idempotency → Firestore write → audit → response — with fake req/res objects
 * and the emulated Firestore. Emulator/demo data only. Never touches production.
 */
import assert from "node:assert/strict";
import {test} from "node:test";

import {db} from "../../../config/firebase";
import {
  BridgeHttpRequest,
  BridgeHttpResponse,
  handleUserAdminRequest,
} from "../../userAdminBridge";

const SECRET = "test-user-admin-secret-0123456789";
const AUTH = `Bearer ${SECRET}`;

let seq = 0;
function uniq(prefix: string): string {
  seq += 1;
  return `${prefix}_${Date.now()}_${seq}`;
}

function req(method: string, authHeader: string | undefined, body: unknown): BridgeHttpRequest {
  return {
    method,
    header: (name: string) =>
      name.toLowerCase() === "authorization" ? authHeader : undefined,
    body,
  };
}

function res(): {res: BridgeHttpResponse; cap: {code: number; body: Record<string, unknown>}} {
  const cap = {code: 0, body: {} as Record<string, unknown>};
  const response: BridgeHttpResponse = {
    status(code: number) {
      cap.code = code;
      return {
        json(b: unknown) {
          cap.body = (b ?? {}) as Record<string, unknown>;
        },
      };
    },
  };
  return {res: response, cap};
}

async function call(method: string, authHeader: string | undefined, body: unknown) {
  const {res: r, cap} = res();
  await handleUserAdminRequest(req(method, authHeader, body), r, SECRET);
  return cap;
}

async function seedUser(uid: string, data: Record<string, unknown> = {}) {
  await db.collection("users").doc(uid).set({displayName: "T", ...data});
}

async function auditCount(requestId: string): Promise<number> {
  const q = await db.collection("admin_audit_events").where("requestId", "==", requestId).get();
  return q.size;
}

// ── security / envelope ──────────────────────────────────────────────────────
test("1 GET is rejected (405)", async () => {
  const c = await call("GET", AUTH, {});
  assert.equal(c.code, 405);
});

test("2 POST without Authorization is rejected (401)", async () => {
  const c = await call("POST", undefined, {requestId: uniq("r")});
  assert.equal(c.code, 401);
  assert.equal(c.body.errorCode, "UNAUTHENTICATED");
});

test("3 POST with wrong secret is rejected (401)", async () => {
  const c = await call("POST", "Bearer nope", {requestId: uniq("r")});
  assert.equal(c.code, 401);
});

test("4 invalid / non-object body is rejected safely", async () => {
  const c = await call("POST", AUTH, "not-json");
  assert.equal(c.code, 400);
  assert.equal(c.body.errorCode, "INVALID_ACTION");
});

test("6 missing requestId is rejected", async () => {
  const c = await call("POST", AUTH, {action: "SUSPEND_USER", targetUid: "u", reason: "abuse"});
  assert.equal(c.code, 400);
  assert.equal(c.body.errorCode, "INVALID_ACTION");
});

test("5 unsupported action is rejected", async () => {
  const c = await call("POST", AUTH, {requestId: uniq("r"), action: "DELETE_USER", targetUid: "u", reason: "x reason"});
  assert.equal(c.body.errorCode, "INVALID_ACTION");
});

test("7 missing targetUid is rejected", async () => {
  const c = await call("POST", AUTH, {requestId: uniq("r"), action: "SUSPEND_USER", reason: "abuse now"});
  assert.equal(c.body.errorCode, "INVALID_TARGET");
});

test("8 missing/short reason is rejected", async () => {
  const c = await call("POST", AUTH, {requestId: uniq("r"), action: "SUSPEND_USER", targetUid: "u1", reason: " "});
  assert.equal(c.body.errorCode, "INVALID_REASON");
});

test("9 unknown target is rejected (NOT_FOUND) + audit records the error", async () => {
  const rid = uniq("r");
  const c = await call("POST", AUTH, {requestId: rid, action: "SUSPEND_USER", targetUid: uniq("ghost"), reason: "policy abuse"});
  assert.equal(c.code, 404);
  assert.equal(c.body.errorCode, "NOT_FOUND");
  assert.equal(await auditCount(rid), 1);
});

// ── suspend happy path + persistence + audit + idempotency ───────────────────
test("10-17 valid SUSPEND_USER: persists, audits once, idempotent retry", async () => {
  const uid = uniq("u");
  await seedUser(uid);
  const rid = uniq("r");
  const payload = {requestId: rid, action: "SUSPEND_USER", targetUid: uid, reason: "policy abuse", actor: "cc:owner:9"};

  const c1 = await call("POST", AUTH, payload); // 10
  assert.equal(c1.code, 200);
  assert.equal(c1.body.status, "OK");
  assert.equal(c1.body.after, "suspended");
  assert.equal(c1.body.changed, true);

  const snap = (await db.collection("users").doc(uid).get()).data() ?? {};
  assert.equal(snap.accountStatus, "suspended"); // 11
  assert.equal(snap.accountStatusReason, "policy abuse"); // 12
  assert.equal(snap.accountStatusSource, "control_center");
  assert.equal(snap.accountStatusChangedBy, "cc:owner:9");
  assert.ok(typeof snap.accountStatusChangedAt === "number");

  assert.equal(await auditCount(rid), 1); // 13
  const audit = (await db.collection("admin_audit_events").where("requestId", "==", rid).get()).docs[0].data();
  assert.ok(!JSON.stringify(audit).includes(SECRET)); // 14 — no secret
  assert.equal(audit.status, "OK");

  const reqDoc = await db.collection("admin_bridge_requests").doc(`user_admin__${rid}`).get();
  assert.ok(reqDoc.exists); // 15

  // 16/17 — identical retry: no reapply, idempotent response, no new audit.
  const c2 = await call("POST", AUTH, payload);
  assert.equal(c2.code, 200);
  assert.equal(c2.body.idempotent, true);
  assert.equal(await auditCount(rid), 1);
});

test("18 already-suspended, different requestId -> state-idempotent (changed:false)", async () => {
  const uid = uniq("u");
  await seedUser(uid, {accountStatus: "suspended"});
  const c = await call("POST", AUTH, {requestId: uniq("r"), action: "SUSPEND_USER", targetUid: uid, reason: "again abuse"});
  assert.equal(c.body.status, "OK");
  assert.equal(c.body.changed, false);
  assert.equal((await db.collection("users").doc(uid).get()).data()?.accountStatus, "suspended");
});

// ── unsuspend ────────────────────────────────────────────────────────────────
test("19-22 UNSUSPEND_USER restores active, audits, duplicate safe", async () => {
  const uid = uniq("u");
  await seedUser(uid, {accountStatus: "suspended"});
  const rid = uniq("r");
  const c = await call("POST", AUTH, {requestId: rid, action: "UNSUSPEND_USER", targetUid: uid, reason: "appeal ok"});
  assert.equal(c.code, 200); // 19
  assert.equal(c.body.after, "active"); // 20
  assert.equal((await db.collection("users").doc(uid).get()).data()?.accountStatus, "active");
  assert.equal(await auditCount(rid), 1); // 21

  // 22 duplicate unsuspend (new requestId, already active) — safe no-op.
  const c2 = await call("POST", AUTH, {requestId: uniq("r"), action: "UNSUSPEND_USER", targetUid: uid, reason: "appeal ok"});
  assert.equal(c2.body.changed, false);
});

// ── rate protection is bridge-scoped ─────────────────────────────────────────
test("23/24 rate state lives only in admin_bridge_rate (bridge-scoped)", async () => {
  const uid = uniq("u");
  await seedUser(uid);
  await call("POST", AUTH, {requestId: uniq("r"), action: "SUSPEND_USER", targetUid: uid, reason: "rate check ok"});
  const rate = await db.collection("admin_bridge_rate").get();
  assert.ok(rate.size >= 1);
  rate.forEach((d) => assert.ok(String(d.id).startsWith("user_admin__")));
});

// ── no unrelated data mutated ────────────────────────────────────────────────
test("28 unrelated documents are not modified by the bridge", async () => {
  const sentinelUid = uniq("sentinel");
  await seedUser(sentinelUid, {accountStatus: "active", note: "keep"});
  const uid = uniq("u");
  await seedUser(uid);
  await call("POST", AUTH, {requestId: uniq("r"), action: "SUSPEND_USER", targetUid: uid, reason: "isolation ok"});
  const sentinel = (await db.collection("users").doc(sentinelUid).get()).data() ?? {};
  assert.equal(sentinel.accountStatus, "active");
  assert.equal(sentinel.note, "keep");
});
