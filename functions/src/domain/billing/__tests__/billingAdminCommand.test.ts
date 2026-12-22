import test from "node:test";
import assert from "node:assert/strict";

import {
  parseBillingAdminCommand,
} from "../billingAdminCommand";

test("accepts exact subscription.force_sync contract", () => {
  const result = parseBillingAdminCommand({
    commandType: "subscription.force_sync",
    resourceType: "subscription",
    resourceId: "uid_test_123",
    payload: {
      action: "force_sync",
    },
    reason: "Support requested authoritative billing refresh.",
  });

  assert.equal(result.ok, true);

  if (result.ok) {
    assert.equal(
      result.command.action,
      "subscription.force_sync",
    );

    assert.equal(
      result.command.targetUid,
      "uid_test_123",
    );
  }
});

test("cancel remains blocked", () => {
  const result = parseBillingAdminCommand({
    commandType: "subscription.cancel",
    resourceType: "subscription",
    resourceId: "uid_test_123",
    reason: "test reason",
  });

  assert.deepEqual(
    result,
    {
      ok: false,
      code: "INVALID_ACTION",
    },
  );
});

test("restore entitlement remains blocked", () => {
  const result = parseBillingAdminCommand({
    commandType: "subscription.restore_entitlement",
    resourceType: "subscription",
    resourceId: "uid_test_123",
    reason: "test reason",
  });

  assert.deepEqual(
    result,
    {
      ok: false,
      code: "INVALID_ACTION",
    },
  );
});

test("wrong resource type is blocked", () => {
  const result = parseBillingAdminCommand({
    commandType: "subscription.force_sync",
    resourceType: "user",
    resourceId: "uid_test_123",
    reason: "test reason",
  });

  assert.equal(result.ok, false);
});

test("invalid uid is blocked", () => {
  const result = parseBillingAdminCommand({
    commandType: "subscription.force_sync",
    resourceType: "subscription",
    resourceId: "../other-user",
    reason: "test reason",
  });

  assert.equal(result.ok, false);
});

test("short reason is blocked", () => {
  const result = parseBillingAdminCommand({
    commandType: "subscription.force_sync",
    resourceType: "subscription",
    resourceId: "uid_test_123",
    reason: "x",
  });

  assert.deepEqual(
    result,
    {
      ok: false,
      code: "INVALID_REASON",
    },
  );
});

test("conflicting payload action is blocked", () => {
  const result = parseBillingAdminCommand({
    commandType: "subscription.force_sync",
    resourceType: "subscription",
    resourceId: "uid_test_123",
    payload: {
      action: "cancel",
    },
    reason: "test reason",
  });

  assert.equal(result.ok, false);
});
test("extra payload keys are blocked", () => {
  const result = parseBillingAdminCommand({
    commandType: "subscription.force_sync",
    resourceType: "subscription",
    resourceId: "uid_test_123",
    payload: {
      action: "force_sync",
      purchaseToken: "MUST_NEVER_BE_ACCEPTED",
    },
    reason: "test reason",
  });

  assert.deepEqual(
    result,
    {
      ok: false,
      code: "INVALID_ACTION",
    },
  );
});
