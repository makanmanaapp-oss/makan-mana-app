/**
 * Phase 1C-A1.1 — central active-account guard E2E (Firestore emulator).
 * Proves the enforcement contract every guarded callable now uses:
 *   - suspended account  → HttpsError permission-denied / ACCOUNT_SUSPENDED
 *   - active account     → returns the authoritative uid
 *   - legacy (no status) → returns uid (backward-compatible; missing => active)
 *   - unauthenticated    → HttpsError unauthenticated
 */
import assert from "node:assert/strict";
import {test} from "node:test";

import type {CallableRequest} from "firebase-functions/v2/https";

import {db} from "../../../config/firebase";
import {
  ACCOUNT_SUSPENDED_CODE,
  requireActiveAuth,
} from "../../../utils/requireActiveAuth";

let seq = 0;
function uid(p: string): string {
  seq += 1;
  return `${p}_${Date.now()}_${seq}`;
}
function reqFor(uidValue: string | undefined): CallableRequest {
  return {auth: uidValue ? {uid: uidValue} : undefined} as unknown as CallableRequest;
}

test("suspended account is rejected with ACCOUNT_SUSPENDED", async () => {
  const u = uid("susp");
  await db.collection("users").doc(u).set({accountStatus: "suspended"});
  await assert.rejects(
    () => requireActiveAuth(reqFor(u)),
    (e: unknown) => {
      const err = e as {code?: string; message?: string};
      assert.equal(err.code, "permission-denied");
      assert.equal(err.message, ACCOUNT_SUSPENDED_CODE);
      return true;
    },
  );
});

test("active account passes and returns the authoritative uid", async () => {
  const u = uid("act");
  await db.collection("users").doc(u).set({accountStatus: "active"});
  assert.equal(await requireActiveAuth(reqFor(u)), u);
});

test("legacy account with no accountStatus is allowed (backward-compatible)", async () => {
  const u = uid("legacy");
  await db.collection("users").doc(u).set({displayName: "L"});
  assert.equal(await requireActiveAuth(reqFor(u)), u);
});

test("missing accountStatus doc is allowed (treated as active)", async () => {
  const u = uid("nodoc");
  assert.equal(await requireActiveAuth(reqFor(u)), u);
});

test("unauthenticated is rejected", async () => {
  await assert.rejects(
    () => requireActiveAuth(reqFor(undefined)),
    (e: unknown) => (e as {code?: string}).code === "unauthenticated",
  );
});

test("preloaded suspended data is honoured without an extra read", async () => {
  await assert.rejects(
    () => requireActiveAuth(reqFor("someuid"), {accountStatus: "suspended"}),
    (e: unknown) => (e as {message?: string}).message === ACCOUNT_SUSPENDED_CODE,
  );
});
