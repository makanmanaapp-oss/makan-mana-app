/**
 * Phase 1C-A1 — unified audit event contract (pure).
 * Covers: full contract shape, secret redaction (audit never contains secrets),
 * bounded string sizes.
 */
import assert from "node:assert/strict";
import {test} from "node:test";

import {buildAuditEvent, redactMetadata} from "../auditContract";

test("audit event carries the full unified contract", () => {
  const ev = buildAuditEvent({
    eventId: "e1",
    requestId: "req_abcdefgh",
    module: "user_admin",
    action: "SUSPEND_USER",
    actor: "cc-admin:42",
    targetType: "user",
    targetId: "u1",
    before: {accountStatus: "active"},
    after: {accountStatus: "suspended"},
    status: "OK",
    errorCode: null,
    metadata: {reason: "abuse"},
    source: "control_center",
    createdAt: 1000,
  });
  for (const k of [
    "eventId", "requestId", "module", "action", "actor", "targetType",
    "targetId", "before", "after", "status", "errorCode", "metadata",
    "source", "createdAt",
  ]) {
    assert.ok(k in ev, `missing ${k}`);
  }
  assert.equal(ev.action, "SUSPEND_USER");
  assert.equal(ev.source, "control_center");
});

test("audit metadata NEVER contains secrets/tokens", () => {
  const red = redactMetadata({
    reason: "spam",
    secret: "SUPER",
    authorizationHeader: "Bearer xyz",
    api_key: "k",
    bearerToken: "t",
    privateKey: "p",
    password: "pw",
  });
  assert.equal(red.reason, "spam");
  for (const k of ["secret", "authorizationHeader", "api_key", "bearerToken", "privateKey", "password"]) {
    assert.equal(red[k], "[redacted]", `${k} not redacted`);
  }
});

test("actor defaults to control_center; long strings are bounded", () => {
  const ev = buildAuditEvent({
    eventId: "e", requestId: "req_abcdefgh", module: "m", action: "a",
    actor: "", targetType: "user", targetId: "u", before: null, after: null,
    status: "IDEMPOTENT", errorCode: null, metadata: {note: "x".repeat(900)},
    source: "control_center", createdAt: 1,
  });
  assert.equal(ev.actor, "control_center");
  assert.equal((ev.metadata.note as string).length, 500);
});
