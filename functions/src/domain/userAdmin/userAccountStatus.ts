/**
 * Phase 1C-A1 — User administration domain (PURE).
 *
 * Canonical account-status model + narrow, server-authoritative action set for
 * the Control Center user-admin bridge. Suspension is DISTINCT from the existing
 * `disabled`/`deletedAt` notification-terminal flags — `accountStatus` is the
 * moderation-lifecycle field and is written ONLY by the trusted server bridge
 * (see firestore.rules protectedUserFields).
 *
 * Phase 1C-A1 supports ONLY: SUSPEND_USER, UNSUSPEND_USER. No delete, no
 * admin/merchant grant, no plan/entitlement, no profile/email/password edits.
 */
export type AccountStatus = "active" | "suspended";

export type UserAdminAction = "SUSPEND_USER" | "UNSUSPEND_USER";

export const USER_ADMIN_ACTIONS: readonly UserAdminAction[] = [
  "SUSPEND_USER",
  "UNSUSPEND_USER",
];

/** Actions explicitly NOT permitted in this phase (defensive allowlist doc). */
export const FORBIDDEN_USER_ADMIN_ACTIONS: readonly string[] = [
  "DELETE_USER",
  "GRANT_ADMIN",
  "GRANT_MERCHANT",
  "EDIT_PLAN",
  "GRANT_PRO",
  "REVOKE_SUBSCRIPTION",
  "EDIT_PRIVATE_PROFILE",
  "PASSWORD_RESET",
  "EMAIL_CHANGE",
];

const UID_RE = /^[A-Za-z0-9_-]{1,128}$/;

export interface UserAdminCommand {
  action: UserAdminAction;
  targetUid: string;
  reason: string;
  /** Control Center admin identity — recorded for AUDIT ONLY, never trusted for authz. */
  actorRef: string;
}

export type ParseFailureCode = "INVALID_ACTION" | "INVALID_TARGET" | "INVALID_REASON";

/**
 * Validate the bridge envelope (secret auth already verified upstream). Enforces
 * the action allowlist, target uid format, and a present, bounded reason.
 */
export function parseUserAdminCommand(envelope: {
  action?: unknown;
  targetUid?: unknown;
  reason?: unknown;
  actor?: unknown;
}): {ok: true; command: UserAdminCommand} | {ok: false; code: ParseFailureCode} {
  const {action, targetUid, reason, actor} = envelope;

  if (
    typeof action !== "string" ||
    !USER_ADMIN_ACTIONS.includes(action as UserAdminAction)
  ) {
    return {ok: false, code: "INVALID_ACTION"};
  }
  if (typeof targetUid !== "string" || !UID_RE.test(targetUid)) {
    return {ok: false, code: "INVALID_TARGET"};
  }
  const trimmedReason = typeof reason === "string" ? reason.trim() : "";
  if (trimmedReason.length < 3 || trimmedReason.length > 500) {
    return {ok: false, code: "INVALID_REASON"};
  }
  const actorRef =
    typeof actor === "string" ? actor.trim().slice(0, 200) : "";

  return {
    ok: true,
    command: {
      action: action as UserAdminAction,
      targetUid,
      reason: trimmedReason,
      actorRef,
    },
  };
}

/** The canonical status an action targets. */
export function targetStatusFor(action: UserAdminAction): AccountStatus {
  return action === "SUSPEND_USER" ? "suspended" : "active";
}

/** Normalise any stored value to a known status (missing/unknown => active). */
export function normaliseStatus(raw: unknown): AccountStatus {
  return raw === "suspended" ? "suspended" : "active";
}

export interface StatusTransition {
  before: AccountStatus;
  after: AccountStatus;
  /** false when the account is already in the target state (idempotent no-op). */
  changed: boolean;
}

/**
 * Idempotent transition: applying an action to an account already in the target
 * state yields `changed: false` (a safe no-op success, never a repeated write).
 */
export function computeTransition(
  currentRaw: unknown,
  action: UserAdminAction,
): StatusTransition {
  const before = normaliseStatus(currentRaw);
  const after = targetStatusFor(action);
  return {before, after, changed: before !== after};
}
