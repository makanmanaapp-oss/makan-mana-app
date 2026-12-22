/**
 * Phase 1C-A1 — user administration domain (pure).
 * Covers: action allowlist (unsupported rejected), missing/invalid target,
 * missing reason, valid suspend/unsuspend, idempotent transitions, forbidden
 * action set is documented + rejected.
 */
import assert from "node:assert/strict";
import {test} from "node:test";

import {
  computeTransition,
  FORBIDDEN_USER_ADMIN_ACTIONS,
  parseUserAdminCommand,
  targetStatusFor,
  USER_ADMIN_ACTIONS,
} from "../userAccountStatus";

test("only SUSPEND_USER / UNSUSPEND_USER are supported", () => {
  assert.deepEqual([...USER_ADMIN_ACTIONS], ["SUSPEND_USER", "UNSUSPEND_USER"]);
});

test("unsupported / dangerous actions are rejected", () => {
  for (const bad of FORBIDDEN_USER_ADMIN_ACTIONS) {
    const r = parseUserAdminCommand({action: bad, targetUid: "u1", reason: "x reason"});
    assert.equal(r.ok, false);
    if (!r.ok) assert.equal(r.code, "INVALID_ACTION");
  }
  const missing = parseUserAdminCommand({targetUid: "u1", reason: "x reason"});
  assert.equal(missing.ok, false);
});

test("missing / malformed target is rejected", () => {
  const noTarget = parseUserAdminCommand({action: "SUSPEND_USER", reason: "abuse"});
  assert.equal(noTarget.ok, false);
  if (!noTarget.ok) assert.equal(noTarget.code, "INVALID_TARGET");
  const badTarget = parseUserAdminCommand({action: "SUSPEND_USER", targetUid: "has space", reason: "abuse"});
  assert.equal(badTarget.ok, false);
});

test("missing / too-short reason is rejected", () => {
  const r = parseUserAdminCommand({action: "SUSPEND_USER", targetUid: "u1", reason: "  "});
  assert.equal(r.ok, false);
  if (!r.ok) assert.equal(r.code, "INVALID_REASON");
});

test("valid suspend command parses; actor is recorded (audit only)", () => {
  const r = parseUserAdminCommand({
    action: "SUSPEND_USER", targetUid: "u1", reason: "policy abuse", actor: "cc:owner:9",
  });
  assert.equal(r.ok, true);
  if (r.ok) {
    assert.equal(r.command.action, "SUSPEND_USER");
    assert.equal(r.command.targetUid, "u1");
    assert.equal(r.command.reason, "policy abuse");
    assert.equal(r.command.actorRef, "cc:owner:9");
  }
});

test("valid suspend transition active -> suspended (changed)", () => {
  const t = computeTransition("active", "SUSPEND_USER");
  assert.deepEqual(t, {before: "active", after: "suspended", changed: true});
  assert.equal(targetStatusFor("SUSPEND_USER"), "suspended");
});

test("duplicate suspend is idempotent (no repeated write)", () => {
  const t = computeTransition("suspended", "SUSPEND_USER");
  assert.deepEqual(t, {before: "suspended", after: "suspended", changed: false});
});

test("valid unsuspend transition suspended -> active (changed)", () => {
  const t = computeTransition("suspended", "UNSUSPEND_USER");
  assert.deepEqual(t, {before: "suspended", after: "active", changed: true});
});

test("duplicate unsuspend is idempotent; missing status treated as active", () => {
  assert.deepEqual(computeTransition("active", "UNSUSPEND_USER"), {before: "active", after: "active", changed: false});
  assert.deepEqual(computeTransition(undefined, "UNSUSPEND_USER"), {before: "active", after: "active", changed: false});
});
