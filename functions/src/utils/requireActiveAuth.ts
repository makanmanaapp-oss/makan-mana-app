/**
 * Phase 1C-A1.1 — central authenticated-AND-active account guard.
 *
 * One reusable server-side enforcement point so a SUSPENDED account
 * (users/{uid}.accountStatus === "suspended") cannot continue using authenticated
 * mutation/cost-generating callables. Replaces the inline
 * `const uid = request.auth?.uid; if (!uid) throw ...` pattern.
 *
 * - Requires Firebase Auth (same as before) and resolves the AUTHORITATIVE uid
 *   from the auth context — never a client-supplied uid.
 * - Rejects ONLY an explicit "suspended". Legacy users with no accountStatus are
 *   treated as ACTIVE (backward-compatible; missing => active).
 * - Uses a distinct, stable application-state error: HttpsError code
 *   "permission-denied" with message + details `ACCOUNT_SUSPENDED` (NOT a generic
 *   UNAUTHORIZED). The admin reason/internal metadata is never leaked.
 */
import {HttpsError, CallableRequest} from "firebase-functions/v2/https";

import {db} from "../config/firebase";
import {normaliseStatus} from "../domain/userAdmin/userAccountStatus";

/** Stable client-facing application-state code for a suspended account. */
export const ACCOUNT_SUSPENDED_CODE = "ACCOUNT_SUSPENDED";

/**
 * Assert the caller is authenticated AND not suspended. Returns the authoritative
 * uid. Optionally accepts an already-loaded user document snapshot data to avoid
 * a duplicate read when a callable has just loaded users/{uid} itself.
 */
export async function requireActiveAuth(
  request: CallableRequest,
  preloadedUserData?: Record<string, unknown> | undefined,
): Promise<string> {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sila log masuk dahulu.");
  }

  const status =
    preloadedUserData !== undefined
      ? normaliseStatus(preloadedUserData.accountStatus)
      : normaliseStatus((await db.collection("users").doc(uid).get()).data()?.accountStatus);

  if (status === "suspended") {
    // Distinct application-state error. No admin reason is exposed.
    throw new HttpsError("permission-denied", ACCOUNT_SUSPENDED_CODE, {
      appError: ACCOUNT_SUSPENDED_CODE,
    });
  }
  return uid;
}
