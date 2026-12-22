/**
 * Phase 1C-A1 — shared bridge security primitives (pure).
 * Covers: missing auth, wrong secret, valid secret, requestId validity,
 * rate-window determinism, error-status mapping.
 */
import assert from "node:assert/strict";
import {test} from "node:test";

import {
  bearerToken,
  constantTimeEqual,
  httpStatusFor,
  isValidRequestId,
  rateWindowKey,
  verifyBridgeSecret,
} from "../bridgeSecurity";

const SECRET = "s3cr3t-bridge-value-0123456789";

test("missing authentication is rejected", () => {
  assert.equal(verifyBridgeSecret(undefined, SECRET), false);
  assert.equal(verifyBridgeSecret("", SECRET), false);
  assert.equal(verifyBridgeSecret("Basic xxx", SECRET), false);
  assert.equal(verifyBridgeSecret("Bearer ", SECRET), false);
});

test("wrong secret is rejected (constant-time)", () => {
  assert.equal(verifyBridgeSecret(`Bearer ${SECRET}x`, SECRET), false);
  assert.equal(verifyBridgeSecret("Bearer totally-wrong", SECRET), false);
  assert.equal(constantTimeEqual("a", "ab"), false);
  assert.equal(constantTimeEqual("", SECRET), false);
});

test("valid secret is accepted", () => {
  assert.equal(verifyBridgeSecret(`Bearer ${SECRET}`, SECRET), true);
  assert.equal(constantTimeEqual(SECRET, SECRET), true);
});

test("bearerToken extracts only well-formed bearer values", () => {
  assert.equal(bearerToken("Bearer abc"), "abc");
  assert.equal(bearerToken("bearer abc"), "");
  assert.equal(bearerToken(undefined), "");
});

test("requestId validity (8..120 url-safe)", () => {
  assert.equal(isValidRequestId("req_12345678"), true);
  assert.equal(isValidRequestId("short"), false);
  assert.equal(isValidRequestId(""), false);
  assert.equal(isValidRequestId(123 as unknown), false);
  assert.equal(isValidRequestId("has space 123456"), false);
  assert.equal(isValidRequestId("x".repeat(121)), false);
});

test("rate window key is deterministic per window", () => {
  assert.equal(rateWindowKey(0, 60_000), 0);
  assert.equal(rateWindowKey(59_999, 60_000), 0);
  assert.equal(rateWindowKey(60_000, 60_000), 1);
});

test("error codes map to stable HTTP statuses", () => {
  assert.equal(httpStatusFor("UNAUTHENTICATED"), 401);
  assert.equal(httpStatusFor("UNAUTHORIZED"), 403);
  assert.equal(httpStatusFor("INVALID_ACTION"), 400);
  assert.equal(httpStatusFor("NOT_FOUND"), 404);
  assert.equal(httpStatusFor("RATE_LIMITED"), 429);
  assert.equal(httpStatusFor("REPLAY_REJECTED"), 409);
  assert.equal(httpStatusFor("INTERNAL_ERROR"), 500);
});
