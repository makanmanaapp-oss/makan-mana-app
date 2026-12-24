/**
 * Phase 2C — Control Center -> Firebase trusted Billing Admin receiver.
 *
 * Supported action:
 *   subscription.force_sync
 *
 * This bridge NEVER accepts purchase tokens from Control Center.
 * It loads the UID-bound encrypted token from the server-only vault,
 * decrypts only inside Firebase, queries Google Play authoritatively,
 * and passes the result through the canonical entitlement processor.
 *
 * Suspended users are intentionally allowed through billing/entitlement.
 */
import {logger} from "firebase-functions";
import {defineSecret} from "firebase-functions/params";
import {onRequest} from "firebase-functions/v2/https";

import {
  playServiceAccount,
} from "../callable/verifyGooglePlaySubscription";

import {db} from "../config/firebase";

import {
  type BridgeErrorCode,
  httpStatusFor,
  isValidRequestId,
  verifyBridgeSecret,
} from "../domain/controlCenterBridge/bridgeSecurity";

import {
  parseBillingAdminCommand,
} from "../domain/billing/billingAdminCommand";

import {
  processGooglePlaySubscription,
} from "../services/googlePlaySubscriptionService";

import {
  loadSubscriptionPurchaseToken,
  storeSubscriptionPurchaseToken,
} from "../services/subscriptionTokenVault";

import {
  writeAdminAuditEvent,
} from "./bridge/auditStore";

import {
  claimBillingRequest,
  completeBillingRequest,
} from "./bridge/billingIdempotency";

import {
  checkBridgeRate,
} from "./bridge/rateLimit";

// The recovered source imported this from verifyGooglePlaySubscription, which
// does not export it. This bridge is not exported from index.ts, so nothing is
// deployed with this name yet: confirm the real secret name before exporting.
const billingTokenVaultKey = defineSecret("BILLING_TOKEN_VAULT_KEY");

const BILLING_ADMIN_BRIDGE_SECRET =
  defineSecret("BILLING_ADMIN_BRIDGE_SECRET");

const MODULE = "subscription_admin";
const SOURCE = "control_center";
const TARGET_TYPE = "subscription";

export interface BillingBridgeHttpRequest {
  method: string;
  header(name: string): string | undefined;
  body: unknown;
}

export interface BillingBridgeHttpResponse {
  status(code: number): {
    json(body: unknown): void;
  };
}

function safeSubscriptionState(
  data: Record<string, unknown> | undefined,
): Record<string, unknown> {
  return {
    plan:
      typeof data?.plan === "string"
        ? data.plan
        : null,

    planStatus:
      typeof data?.planStatus === "string"
        ? data.planStatus
        : null,

    planSource:
      typeof data?.planSource === "string"
        ? data.planSource
        : null,

    productId:
      typeof data?.subscriptionProductId === "string"
        ? data.subscriptionProductId
        : null,

    expiryMillis:
      typeof data?.subscriptionExpiryMillis === "number"
        ? data.subscriptionExpiryMillis
        : null,

    autoRenewing:
      typeof data?.subscriptionAutoRenewing === "boolean"
        ? data.subscriptionAutoRenewing
        : null,
  };
}

export async function handleBillingAdminRequest(
  request: BillingBridgeHttpRequest,
  response: BillingBridgeHttpResponse,
  configuredSecret: string,
  serviceAccountJson: string,
  vaultSecret: string,
): Promise<void> {
  const fail = (
    code: BridgeErrorCode,
    detail?: string,
  ) =>
    response
      .status(httpStatusFor(code))
      .json({
        status: "ERROR",
        errorCode: code,
        ...(detail ? {detail} : {}),
      });

  if (request.method !== "POST") {
    response
      .status(405)
      .json({
        status: "ERROR",
        errorCode: "INVALID_ACTION",
        detail: "POST required.",
      });

    return;
  }

  // Secret authentication happens before any Firestore/Play work.
  if (
    !verifyBridgeSecret(
      request.header("authorization"),
      configuredSecret,
    )
  ) {
    fail("UNAUTHENTICATED");
    return;
  }

  const body =
    request.body &&
    typeof request.body === "object" &&
    !Array.isArray(request.body)
      ? request.body as Record<string, unknown>
      : {};

  const requestId =
    typeof body.requestId === "string"
      ? body.requestId.trim()
      : "";

  if (!isValidRequestId(requestId)) {
    fail(
      "INVALID_ACTION",
      "A valid requestId is required.",
    );
    return;
  }

  const headerRequestId =
    request.header("x-makanmana-request-id")?.trim();

  if (
    headerRequestId &&
    headerRequestId !== requestId
  ) {
    fail(
      "INVALID_ACTION",
      "requestId header/body mismatch.",
    );
    return;
  }

  try {
    if (!(await checkBridgeRate(MODULE))) {
      fail("RATE_LIMITED");
      return;
    }

    const parsed = parseBillingAdminCommand({
      commandType: body.commandType,
      resourceType: body.resourceType,
      resourceId: body.resourceId,
      payload: body.payload,
      reason: body.reason,
    });

    if (!parsed.ok) {
      fail(parsed.code);
      return;
    }

    const cmd = parsed.command;

    // Billing-specific leased idempotency.
    //
    // Important:
    // - an active pending request is NOT a success;
    // - HTTP 425 is retryable by the Control Center adapter;
    // - a stale pending request can later be reclaimed;
    // - a completed ERROR is replayed as an HTTP error, never fake HTTP 200.
    const claim =
      await claimBillingRequest(
        MODULE,
        requestId,
      );

    if (claim.state === "in_progress") {
      response
        .status(425)
        .json({
          status: "ERROR",
          errorCode: "REQUEST_IN_PROGRESS",
          retryable: true,
          requestId,
        });

      return;
    }

    if (claim.state === "done") {
      const stored =
        claim.storedResult ?? {
          status: "ERROR",
          errorCode: "INTERNAL_ERROR",
        };

      if (stored["status"] === "ERROR") {
        const storedError =
          typeof stored["errorCode"] === "string"
            ? stored["errorCode"]
            : "INTERNAL_ERROR";

        const replayStatus =
          storedError === "NOT_FOUND"
            ? 404
            : storedError === "RATE_LIMITED"
              ? 429
              : storedError === "INVALID_ACTION" ||
                  storedError === "INVALID_TARGET" ||
                  storedError === "INVALID_REASON"
                ? 400
                : 500;

        response
          .status(replayStatus)
          .json({
            ...stored,
            idempotent: true,
            requestId,
          });

        return;
      }

      response
        .status(200)
        .json({
          ...stored,
          idempotent: true,
          requestId,
        });

      return;
    }

    const userRef =
      db.collection("users").doc(cmd.targetUid);

    const userSnap = await userRef.get();

    if (!userSnap.exists) {
      await writeAdminAuditEvent({
        requestId,
        module: MODULE,
        action: cmd.action,
        actor: SOURCE,
        targetType: TARGET_TYPE,
        targetId: cmd.targetUid,
        before: null,
        after: null,
        status: "ERROR",
        errorCode: "NOT_FOUND",
        metadata: {
          reason: cmd.reason,
          failure: "user_not_found",
        },
        source: SOURCE,
      });

      await completeBillingRequest(
        MODULE,
        requestId,
        {
          status: "ERROR",
          errorCode: "NOT_FOUND",
        },
      );

      fail("NOT_FOUND");
      return;
    }

    const before =
      safeSubscriptionState(
        userSnap.data(),
      );

    if (
      !serviceAccountJson ||
      serviceAccountJson.trim().length === 0 ||
      !vaultSecret ||
      vaultSecret.trim().length < 32
    ) {
      await writeAdminAuditEvent({
        requestId,
        module: MODULE,
        action: cmd.action,
        actor: SOURCE,
        targetType: TARGET_TYPE,
        targetId: cmd.targetUid,
        before,
        after: null,
        status: "ERROR",
        errorCode: "INTERNAL_ERROR",
        metadata: {
          reason: cmd.reason,
          failure: "billing_backend_not_configured",
        },
        source: SOURCE,
      });

      await completeBillingRequest(
        MODULE,
        requestId,
        {
          status: "ERROR",
          errorCode: "INTERNAL_ERROR",
        },
      );

      fail("INTERNAL_ERROR");
      return;
    }

    const vaulted =
      await loadSubscriptionPurchaseToken({
        uid: cmd.targetUid,
        vaultSecret,
      });

    if (!vaulted) {
      await writeAdminAuditEvent({
        requestId,
        module: MODULE,
        action: cmd.action,
        actor: SOURCE,
        targetType: TARGET_TYPE,
        targetId: cmd.targetUid,
        before,
        after: null,
        status: "ERROR",
        errorCode: "NOT_FOUND",
        metadata: {
          reason: cmd.reason,
          failure: "verified_billing_token_not_available",
        },
        source: SOURCE,
      });

      await completeBillingRequest(
        MODULE,
        requestId,
        {
          status: "ERROR",
          errorCode: "NOT_FOUND",
        },
      );

      fail(
        "NOT_FOUND",
        "Verified Google Play billing state is not available for force sync.",
      );

      return;
    }

    // Raw token exists only in this server-side memory scope.
    // It is never returned, logged, audited or accepted from Control Center.
    const result =
      await processGooglePlaySubscription({
        uid: cmd.targetUid,
        purchaseToken: vaulted.purchaseToken,
        serviceAccountJson,
        // Force-sync trusts the CURRENT Google Play product.
        // Cached vault product metadata is never authoritative.
        source: "controlCenterBillingAdminBridge",
      });

    // Re-encrypt with a fresh random IV and refresh canonical product metadata.
    // Failure here must not undo an already-authoritative Play sync.
    await storeSubscriptionPurchaseToken({
      uid: cmd.targetUid,
      purchaseToken: vaulted.purchaseToken,
      productId:
        result.entitlement.productId,
      vaultSecret,
    }).catch(() => {
      logger.error(
        "billing_token_vault_refresh_failed",
        {
          source:
            "controlCenterBillingAdminBridge",
        },
      );
    });

    // Re-read the canonical user after processing. Google Play observation and
    // canonical entitlement can legitimately differ when coupon/trial/manual
    // provenance must be preserved by the canonical processor.
    const afterSnap = await userRef.get();

    const after =
      safeSubscriptionState(
        afterSnap.data(),
      );

    const changed =
      JSON.stringify(before) !==
      JSON.stringify(after);

    const safeResult: Record<string, unknown> = {
      status: "OK",
      action: cmd.action,
      targetUid: cmd.targetUid,
      requestId,
      changed,

      // Canonical persisted account state.
      plan: after["plan"],
      planStatus: after["planStatus"],
      planSource: after["planSource"],
      productId: after["productId"],
      expiryMillis: after["expiryMillis"],
      autoRenewing: after["autoRenewing"],

      // Provider observation, kept separate and explicit.
      providerEntitled:
        result.entitlement.entitled,
      providerPlan:
        result.entitlement.plan,
      providerPlanStatus:
        result.entitlement.planStatus,
      providerProductId:
        result.entitlement.productId,
      providerExpiryMillis:
        result.entitlement.expiryMillis,
      providerAutoRenewing:
        result.entitlement.autoRenewing,

      acknowledgementStatus:
        result.acknowledgementStatus,
    };

    await writeAdminAuditEvent({
      requestId,
      module: MODULE,
      action: cmd.action,
      actor: SOURCE,
      targetType: TARGET_TYPE,
      targetId: cmd.targetUid,
      before,
      after,
      status: changed
        ? "OK"
        : "IDEMPOTENT",
      errorCode: null,
      metadata: {
        reason: cmd.reason,
        provider: "google_play",
        acknowledgementStatus:
          result.acknowledgementStatus,
      },
      source: SOURCE,
    });

    await completeBillingRequest(
      MODULE,
      requestId,
      safeResult,
    );

    response
      .status(200)
      .json(safeResult);
  } catch {
    // Deliberately do not log Error.message:
    // downstream provider/crypto errors must not risk exposing sensitive data.
    logger.error(
      "controlCenterBillingAdminBridge failed",
      {
        errorCode: "INTERNAL_ERROR",
      },
    );

    fail("INTERNAL_ERROR");
  }
}

export const controlCenterBillingAdminBridge =
  onRequest(
    {
      secrets: [
        BILLING_ADMIN_BRIDGE_SECRET,
        playServiceAccount,
        billingTokenVaultKey,
      ],
      timeoutSeconds: 30,
      memory: "256MiB",
      maxInstances: 3,
    },
    (request, response) =>
      handleBillingAdminRequest(
        request as unknown as BillingBridgeHttpRequest,
        response as unknown as BillingBridgeHttpResponse,
        BILLING_ADMIN_BRIDGE_SECRET.value(),
        playServiceAccount.value(),
        billingTokenVaultKey.value(),
      ),
  );