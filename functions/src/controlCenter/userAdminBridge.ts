/**
 * Phase 1C-A1 / 1C-A1.1 — controlCenterUserAdminBridge (server-only HTTP receiver).
 *
 * The ONLY Firebase entry point by which Control Center performs narrow,
 * server-authoritative USER ACCOUNT status changes (SUSPEND_USER / UNSUSPEND_USER).
 * NOT a client callable. Reuses the shared trusted-bridge security foundation
 * (constant-time secret auth, requestId, idempotency, bounded rate, unified
 * audit, safe errors). Writes ONLY canonical `accountStatus*` via the Admin SDK.
 *
 * The request logic is exported as `handleUserAdminRequest(req, res, secret)` so
 * the REAL receiver path (method/secret/parse/Firestore/audit/response) can be
 * exercised end-to-end against the Firestore emulator with fake req/res objects.
 *
 * Firebase Auth `disabled` is intentionally NOT toggled here (accountStatus is
 * authoritative for suspension this phase). No secret or token is ever logged.
 */
import {defineSecret} from "firebase-functions/params";
import {onRequest} from "firebase-functions/v2/https";
import {logger} from "firebase-functions";

import {db} from "../config/firebase";
import {
  BridgeErrorCode,
  httpStatusFor,
  isValidRequestId,
  verifyBridgeSecret,
} from "../domain/controlCenterBridge/bridgeSecurity";
import {
  computeTransition,
  parseUserAdminCommand,
} from "../domain/userAdmin/userAccountStatus";
import {writeAdminAuditEvent} from "./bridge/auditStore";
import {claimRequest, completeRequest} from "./bridge/idempotency";
import {checkBridgeRate} from "./bridge/rateLimit";

const USER_ADMIN_BRIDGE_SECRET = defineSecret("USER_ADMIN_BRIDGE_SECRET");
const MODULE = "user_admin";
const SOURCE = "control_center";
const TARGET_TYPE = "user";

/** Minimal HTTP shapes — decoupled from express so tests can fake them. */
export interface BridgeHttpRequest {
  method: string;
  header(name: string): string | undefined;
  body: unknown;
}
export interface BridgeHttpResponse {
  status(code: number): {json(body: unknown): void};
}

/** The real receiver logic. Emulator-testable with fake req/res + a test secret. */
export async function handleUserAdminRequest(
  request: BridgeHttpRequest,
  response: BridgeHttpResponse,
  configuredSecret: string,
): Promise<void> {
  const fail = (code: BridgeErrorCode, detail?: string) =>
    response
      .status(httpStatusFor(code))
      .json({status: "ERROR", errorCode: code, ...(detail ? {detail} : {})});

  if (request.method !== "POST") {
    response
      .status(405)
      .json({status: "ERROR", errorCode: "INVALID_ACTION", detail: "POST required."});
    return;
  }

  // 1) Trusted secret auth (constant-time). Never log the secret or token.
  if (!verifyBridgeSecret(request.header("authorization"), configuredSecret)) {
    fail("UNAUTHENTICATED");
    return;
  }

  try {
    // Reject non-object / invalid JSON bodies safely.
    const body =
      request.body && typeof request.body === "object"
        ? (request.body as Record<string, unknown>)
        : {};
    const requestId =
      typeof body.requestId === "string" ? body.requestId.trim() : "";
    if (!isValidRequestId(requestId)) {
      fail("INVALID_ACTION", "A valid requestId is required.");
      return;
    }

    // 2) Bounded, bridge-only rate protection (does not affect app traffic).
    if (!(await checkBridgeRate(MODULE))) {
      fail("RATE_LIMITED");
      return;
    }

    // 3) Validate the command (action allowlist / target / reason).
    const parsed = parseUserAdminCommand({
      action: body.action,
      targetUid: body.targetUid,
      reason: body.reason,
      actor: body.actor,
    });
    if (!parsed.ok) {
      fail(parsed.code);
      return;
    }
    const cmd = parsed.command;

    // 4) Idempotency / replay protection — retry returns the stored result.
    const claim = await claimRequest(MODULE, requestId);
    if (!claim.fresh) {
      response
        .status(200)
        .json({status: "OK", idempotent: true, ...(claim.storedResult ?? {})});
      return;
    }

    // 5) Target must exist.
    const userRef = db.collection("users").doc(cmd.targetUid);
    const snap = await userRef.get();
    if (!snap.exists) {
      await writeAdminAuditEvent({
        requestId,
        module: MODULE,
        action: cmd.action,
        actor: cmd.actorRef || SOURCE,
        targetType: TARGET_TYPE,
        targetId: cmd.targetUid,
        before: null,
        after: null,
        status: "ERROR",
        errorCode: "NOT_FOUND",
        metadata: {reason: cmd.reason},
        source: SOURCE,
      });
      await completeRequest(MODULE, requestId, {
        status: "ERROR",
        errorCode: "NOT_FOUND",
      });
      fail("NOT_FOUND");
      return;
    }

    // 6) Idempotent transition + authoritative Admin SDK write of accountStatus.
    const transition = computeTransition(snap.data()?.accountStatus, cmd.action);
    const now = Date.now();
    if (transition.changed) {
      await userRef.set(
        {
          accountStatus: transition.after,
          accountStatusReason: cmd.reason,
          accountStatusChangedAt: now,
          accountStatusChangedBy: cmd.actorRef || SOURCE,
          accountStatusSource: SOURCE,
        },
        {merge: true},
      );
    }

    const result: Record<string, unknown> = {
      status: "OK",
      action: cmd.action,
      targetUid: cmd.targetUid,
      before: transition.before,
      after: transition.after,
      changed: transition.changed,
      requestId,
    };

    await writeAdminAuditEvent({
      requestId,
      module: MODULE,
      action: cmd.action,
      actor: cmd.actorRef || SOURCE,
      targetType: TARGET_TYPE,
      targetId: cmd.targetUid,
      before: {accountStatus: transition.before},
      after: {accountStatus: transition.after},
      status: transition.changed ? "OK" : "IDEMPOTENT",
      errorCode: null,
      metadata: {reason: cmd.reason},
      source: SOURCE,
    });
    await completeRequest(MODULE, requestId, result);

    response.status(200).json(result);
  } catch (error) {
    logger.error("controlCenterUserAdminBridge failed", {
      message: error instanceof Error ? error.message.slice(0, 300) : "unknown",
    });
    fail("INTERNAL_ERROR");
  }
}

export const controlCenterUserAdminBridge = onRequest(
  {
    secrets: [USER_ADMIN_BRIDGE_SECRET],
    timeoutSeconds: 30,
    memory: "256MiB",
    maxInstances: 3,
  },
  (request, response) =>
    handleUserAdminRequest(
      request as unknown as BridgeHttpRequest,
      response as unknown as BridgeHttpResponse,
      USER_ADMIN_BRIDGE_SECRET.value(),
    ),
);
