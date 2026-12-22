import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {join} from "node:path";
import test from "node:test";

import {
  assertFails,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from "@firebase/rules-unit-testing";

import {
  doc,
  getDoc,
  setDoc,
} from "firebase/firestore";

import {db} from "../../../config/firebase";

import {
  type BillingBridgeHttpRequest,
  type BillingBridgeHttpResponse,
  handleBillingAdminRequest,
} from "../../billingAdminBridge";

import {
  claimBillingRequest,
} from "../../bridge/billingIdempotency";

import {
  __setPlaySubscriptionAcknowledger,
  __setPlaySubscriptionFetcher,
  sha256,
} from "../../../services/googlePlaySubscriptionService";

import {
  storeSubscriptionPurchaseToken,
} from "../../../services/subscriptionTokenVault";

import type {
  SubscriptionPurchaseV2Like,
} from "../../../domain/billing/googlePlaySubscription";

const SECRET =
  "test-billing-admin-bridge-secret";

const SERVICE_ACCOUNT_JSON =
  '{"test":true}';

const VAULT_SECRET =
  "test-vault-secret-abcdefghijklmnopqrstuvwxyz-0123456789";

const MODULE =
  "subscription_admin";

const DAY =
  86_400_000;

let playCalls = 0;

function activePro(): SubscriptionPurchaseV2Like {
  return {
    subscriptionState:
      "SUBSCRIPTION_STATE_ACTIVE",

    acknowledgementState:
      "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED",

    lineItems: [
      {
        productId:
          "makanmana_pro_monthly",

        expiryTime:
          new Date(
            Date.now() + 30 * DAY,
          ).toISOString(),

        autoRenewingPlan: {
          autoRenewEnabled: true,
        },
      },
    ],
  };
}

function expiredPro(): SubscriptionPurchaseV2Like {
  return {
    subscriptionState:
      "SUBSCRIPTION_STATE_EXPIRED",

    acknowledgementState:
      "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED",

    lineItems: [
      {
        productId:
          "makanmana_pro_monthly",

        expiryTime:
          new Date(
            Date.now() - DAY,
          ).toISOString(),

        autoRenewingPlan: {
          autoRenewEnabled: false,
        },
      },
    ],
  };
}

__setPlaySubscriptionFetcher(
  async ({purchaseToken}) => {
    playCalls += 1;

    if (purchaseToken.includes("_provider_fail_")) {
      throw new Error(
        "mock_provider_failure",
      );
    }

    if (purchaseToken.includes("_expired_")) {
      return expiredPro();
    }

    return activePro();
  },
);

__setPlaySubscriptionAcknowledger(
  async () => {
    throw new Error(
      "acknowledger_must_not_run_for_acknowledged_fixture",
    );
  },
);

interface CapturedResponse {
  status: number;
  body: Record<string, unknown>;
}

async function callBridge(params: {
  method?: string;
  auth?: string;
  body?: Record<string, unknown>;
  requestIdHeader?: string;
}): Promise<CapturedResponse> {
  let statusCode = 0;
  let responseBody:
    Record<string, unknown> = {};

  const request: BillingBridgeHttpRequest = {
    method:
      params.method ?? "POST",

    header(name: string) {
      const key =
        name.toLowerCase();

      if (key === "authorization") {
        return params.auth;
      }

      if (
        key ===
        "x-makanmana-request-id"
      ) {
        return params.requestIdHeader;
      }

      return undefined;
    },

    body:
      params.body ?? {},
  };

  const response: BillingBridgeHttpResponse = {
    status(code: number) {
      statusCode = code;

      return {
        json(body: unknown) {
          responseBody =
            body &&
            typeof body === "object" &&
            !Array.isArray(body)
              ? body as Record<string, unknown>
              : {
                  value: body,
                };
        },
      };
    },
  };

  await handleBillingAdminRequest(
    request,
    response,
    SECRET,
    SERVICE_ACCOUNT_JSON,
    VAULT_SECRET,
  );

  return {
    status: statusCode,
    body: responseBody,
  };
}

function command(params: {
  requestId: string;
  uid: string;
  commandType?: string;
  resourceType?: string;
  payload?: Record<string, unknown>;
  reason?: string;
}): Record<string, unknown> {
  return {
    requestId:
      params.requestId,

    commandType:
      params.commandType ??
      "subscription.force_sync",

    resourceType:
      params.resourceType ??
      "subscription",

    resourceId:
      params.uid,

    payload:
      params.payload ?? {
        action: "force_sync",
      },

    reason:
      params.reason ??
      "Billing support force sync.",
  };
}

async function seedUser(
  uid: string,
  fields: Record<string, unknown> = {},
): Promise<void> {
  await db
    .collection("users")
    .doc(uid)
    .set({
      plan: "free",
      planStatus: "expired",
      planSource: "google_play",
      ...fields,
    });
}

async function vault(
  uid: string,
  purchaseToken: string,
): Promise<void> {
  await storeSubscriptionPurchaseToken({
    uid,
    purchaseToken,
    productId:
      "makanmana_pro_monthly",
    vaultSecret:
      VAULT_SECRET,
  });
}

function unique(prefix: string): string {
  return `${prefix}_${Date.now()}_${Math.random()
    .toString(36)
    .slice(2, 10)}`;
}

test(
  "Phase 2C Billing Admin Bridge emulator E2E",
  async () => {
    // -------------------------------------------------------
    // 1. Wrong method
    // -------------------------------------------------------

    {
      const c =
        await callBridge({
          method: "GET",
        });

      assert.equal(
        c.status,
        405,
      );
    }

    // -------------------------------------------------------
    // 2. Missing/wrong auth
    // -------------------------------------------------------

    {
      const rid =
        unique("billing_auth");

      const c =
        await callBridge({
          body: command({
            requestId: rid,
            uid: "uid_auth_test",
          }),
        });

      assert.equal(
        c.status,
        401,
      );
    }

    {
      const rid =
        unique("billing_wrong_auth");

      const c =
        await callBridge({
          auth:
            "Bearer definitely-wrong",

          body: command({
            requestId: rid,
            uid: "uid_wrong_auth",
          }),
        });

      assert.equal(
        c.status,
        401,
      );
    }

    // -------------------------------------------------------
    // 3. Header/body requestId mismatch
    // -------------------------------------------------------

    {
      const rid =
        unique("billing_mismatch");

      const c =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,

          requestIdHeader:
            unique("different"),

          body: command({
            requestId: rid,
            uid: "uid_mismatch",
          }),
        });

      assert.equal(
        c.status,
        400,
      );
    }

    // -------------------------------------------------------
    // 4. Cancel / restore remain impossible
    // -------------------------------------------------------

    {
      const rid =
        unique("billing_cancel");

      const c =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,

          requestIdHeader: rid,

          body: command({
            requestId: rid,
            uid: "uid_cancel",
            commandType:
              "subscription.cancel",
          }),
        });

      assert.equal(
        c.status,
        400,
      );
    }

    {
      const rid =
        unique("billing_restore");

      const c =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,

          requestIdHeader: rid,

          body: command({
            requestId: rid,
            uid: "uid_restore",
            commandType:
              "subscription.restore_entitlement",
          }),
        });

      assert.equal(
        c.status,
        400,
      );
    }

    // -------------------------------------------------------
    // 5. Raw purchase token in CC payload is rejected
    // -------------------------------------------------------

    {
      const rid =
        unique("billing_payload_token");

      const c =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,

          requestIdHeader: rid,

          body: command({
            requestId: rid,
            uid: "uid_payload_token",
            payload: {
              action:
                "force_sync",

              purchaseToken:
                "MUST_NEVER_BE_ACCEPTED",
            },
          }),
        });

      assert.equal(
        c.status,
        400,
      );
    }

    // -------------------------------------------------------
    // 6. Missing user -> durable 404 replay
    // -------------------------------------------------------

    {
      const rid =
        unique("billing_missing_user");

      const body =
        command({
          requestId: rid,
          uid: unique(
            "missing_user",
          ),
        });

      const c1 =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,
          requestIdHeader: rid,
          body,
        });

      assert.equal(
        c1.status,
        404,
      );

      const c2 =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,
          requestIdHeader: rid,
          body,
        });

      assert.equal(
        c2.status,
        404,
      );

      assert.equal(
        c2.body.idempotent,
        true,
      );
    }

    // -------------------------------------------------------
    // 7. Existing user but no verified vault -> 404
    // -------------------------------------------------------

    {
      const uid =
        unique("billing_no_vault");

      const rid =
        unique("billing_no_vault_req");

      await seedUser(uid);

      const c =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,

          requestIdHeader: rid,

          body: command({
            requestId: rid,
            uid,
          }),
        });

      assert.equal(
        c.status,
        404,
      );

      assert.equal(
        c.body.errorCode,
        "NOT_FOUND",
      );
    }

    // -------------------------------------------------------
    // 8. Valid authoritative force sync
    // -------------------------------------------------------

    let validUid = "";
    let validToken = "";

    {
      validUid =
        unique("billing_valid_user");

      validToken =
        unique("TOKEN_active");

      const rid =
        unique("billing_valid_req");

      await seedUser(validUid);
      await vault(
        validUid,
        validToken,
      );

      const beforeCalls =
        playCalls;

      const body =
        command({
          requestId: rid,
          uid: validUid,
        });

      const c1 =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,
          requestIdHeader: rid,
          body,
        });

      assert.equal(
        c1.status,
        200,
      );

      assert.equal(
        c1.body.status,
        "OK",
      );

      assert.equal(
        c1.body.plan,
        "pro",
      );

      assert.equal(
        c1.body.planStatus,
        "active",
      );

      assert.equal(
        c1.body.planSource,
        "google_play",
      );

      assert.equal(
        c1.body.providerPlan,
        "pro",
      );

      assert.equal(
        playCalls,
        beforeCalls + 1,
      );

      const user =
        (
          await db
            .collection("users")
            .doc(validUid)
            .get()
        ).data();

      assert.equal(
        user?.plan,
        "pro",
      );

      assert.equal(
        user?.planStatus,
        "active",
      );

      assert.equal(
        user?.planSource,
        "google_play",
      );

      const verification =
        await db
          .collection(
            "subscription_verifications",
          )
          .doc(
            sha256(validToken),
          )
          .get();

      assert.equal(
        verification.exists,
        true,
      );

      assert.equal(
        JSON.stringify(
          verification.data(),
        ).includes(validToken),
        false,
      );

      const vaultDoc =
        await db
          .collection(
            "subscription_token_vault",
          )
          .doc(validUid)
          .get();

      assert.equal(
        vaultDoc.exists,
        true,
      );

      assert.equal(
        JSON.stringify(
          vaultDoc.data(),
        ).includes(validToken),
        false,
      );

      const audits =
        await db
          .collection(
            "admin_audit_events",
          )
          .where(
            "requestId",
            "==",
            rid,
          )
          .get();

      assert.equal(
        audits.size,
        1,
      );

      assert.equal(
        JSON.stringify(
          audits.docs[0].data(),
        ).includes(validToken),
        false,
      );

      // Same completed request:
      // HTTP 200 and NO second Play call.
      const c2 =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,
          requestIdHeader: rid,
          body,
        });

      assert.equal(
        c2.status,
        200,
      );

      assert.equal(
        c2.body.idempotent,
        true,
      );

      assert.equal(
        playCalls,
        beforeCalls + 1,
      );
    }

    // -------------------------------------------------------
    // 9. Coupon/manual provenance survives provider expiry
    // -------------------------------------------------------

    {
      const uid =
        unique(
          "billing_coupon_user",
        );

      const token =
        unique(
          "TOKEN_expired_",
        );

      const rid =
        unique(
          "billing_coupon_req",
        );

      await seedUser(
        uid,
        {
          plan: "pro",
          planStatus:
            "trial_active",
          planSource:
            "coupon",
        },
      );

      await vault(
        uid,
        token,
      );

      const c =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,
          requestIdHeader: rid,

          body: command({
            requestId: rid,
            uid,
          }),
        });

      assert.equal(
        c.status,
        200,
      );

      // Canonical account remains coupon-backed.
      assert.equal(
        c.body.plan,
        "pro",
      );

      assert.equal(
        c.body.planSource,
        "coupon",
      );

      // Provider observation is separately honest.
      assert.equal(
        c.body.providerPlan,
        "free",
      );

      assert.equal(
        c.body.providerPlanStatus,
        "expired",
      );

      const user =
        (
          await db
            .collection("users")
            .doc(uid)
            .get()
        ).data();

      assert.equal(
        user?.plan,
        "pro",
      );

      assert.equal(
        user?.planSource,
        "coupon",
      );
    }

    // -------------------------------------------------------
    // 10. Provider failure never becomes fake success
    // -------------------------------------------------------

    {
      const uid =
        unique(
          "billing_provider_fail_user",
        );

      const token =
        unique(
          "TOKEN_provider_fail_",
        );

      const rid =
        unique(
          "billing_provider_fail_req",
        );

      await seedUser(uid);
      await vault(uid, token);

      const body =
        command({
          requestId: rid,
          uid,
        });

      const c1 =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,
          requestIdHeader: rid,
          body,
        });

      assert.equal(
        c1.status,
        500,
      );

      // Immediate duplicate sees live pending lease.
      const c2 =
        await callBridge({
          auth:
            `Bearer ${SECRET}`,
          requestIdHeader: rid,
          body,
        });

      assert.equal(
        c2.status,
        425,
      );

      assert.equal(
        c2.body.errorCode,
        "REQUEST_IN_PROGRESS",
      );
    }

    // -------------------------------------------------------
    // 11. Direct active lease + stale reclaim
    // -------------------------------------------------------

    {
      const rid =
        unique(
          "billing_lease_req",
        );

      const now =
        Date.now();

      const first =
        await claimBillingRequest(
          MODULE,
          rid,
          now,
          45_000,
        );

      assert.equal(
        first.state,
        "fresh",
      );

      const duplicate =
        await claimBillingRequest(
          MODULE,
          rid,
          now + 5_000,
          45_000,
        );

      assert.equal(
        duplicate.state,
        "in_progress",
      );

      const reclaimed =
        await claimBillingRequest(
          MODULE,
          rid,
          now + 46_000,
          45_000,
        );

      assert.equal(
        reclaimed.state,
        "fresh",
      );

      const requestDoc =
        await db
          .collection(
            "admin_bridge_requests",
          )
          .doc(
            `${MODULE}__${rid}`,
          )
          .get();

      assert.equal(
        requestDoc.data()
          ?.attemptCount,
        2,
      );
    }

    // -------------------------------------------------------
    // 12. Firestore client cannot read OR write vault
    // -------------------------------------------------------

    let rulesEnv:
      RulesTestEnvironment |
      null = null;

    try {
      const emulatorHost =
        process.env
          .FIRESTORE_EMULATOR_HOST ??
        "";

      const match =
        emulatorHost.match(
          /^(.*):(\d+)$/,
        );

      assert.ok(
        match,
        "FIRESTORE_EMULATOR_HOST missing",
      );

      const host =
        match[1]
          .replace(/^\[/, "")
          .replace(/\]$/, "");

      const port =
        Number(match[2]);

      const rulesPath =
        join(
          process.cwd(),
          "..",
          "firestore.rules",
        );

      rulesEnv =
        await initializeTestEnvironment({
          projectId:
            process.env
              .GCLOUD_PROJECT ??
            "demo-mm-billing",

          firestore: {
            host,
            port,
            rules:
              readFileSync(
                rulesPath,
                "utf8",
              ),
          },
        });

      const client =
        rulesEnv
          .authenticatedContext(
            "ordinary-client",
          )
          .firestore();

      await assertFails(
        getDoc(
          doc(
            client,
            "subscription_token_vault",
            validUid,
          ),
        ),
      );

      await assertFails(
        setDoc(
          doc(
            client,
            "subscription_token_vault",
            unique("client_write"),
          ),
          {
            ciphertext:
              "forbidden",
          },
        ),
      );
    } finally {
      if (rulesEnv) {
        await rulesEnv.cleanup();
      }
    }
  },
);