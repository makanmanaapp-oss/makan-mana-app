/**
 * Phase 1C-A1 — Shared trusted Control Center → Firebase admin-bridge security
 * foundation (PURE). Reusable across narrow domain receivers; user administration
 * is the first consumer. Firestore-backed pieces (idempotency / rate / audit
 * write) live under src/controlCenter/bridge; the pure, unit-tested primitives
 * live here.
 *
 * TRUST MODEL (identical to the proven notification admin bridge):
 *  - The caller is the Control Center SERVER, authenticated by a shared bridge
 *    secret compared in CONSTANT TIME (never logged).
 *  - Control Center has already enforced its own Supabase RBAC. This bridge NEVER
 *    trusts users/{uid}.isAdmin, request-body role/owner claims, or any
 *    client-writable field for authorization. The admin actor identity carried in
 *    the payload is recorded for AUDIT ONLY, never for authorization.
 */
import {timingSafeEqual} from "node:crypto";

/** Stable, safe error codes returned to Control Center (never a stack/secret). */
export type BridgeErrorCode =
  | "UNAUTHENTICATED"
  | "UNAUTHORIZED"
  | "INVALID_ACTION"
  | "INVALID_TARGET"
  | "INVALID_REASON"
  | "NOT_FOUND"
  | "CONFLICT"
  | "RATE_LIMITED"
  | "REPLAY_REJECTED"
  | "INTERNAL_ERROR";

const HTTP_FOR: Record<BridgeErrorCode, number> = {
  UNAUTHENTICATED: 401,
  UNAUTHORIZED: 403,
  INVALID_ACTION: 400,
  INVALID_TARGET: 400,
  INVALID_REASON: 400,
  NOT_FOUND: 404,
  CONFLICT: 409,
  RATE_LIMITED: 429,
  REPLAY_REJECTED: 409,
  INTERNAL_ERROR: 500,
};

export function httpStatusFor(code: BridgeErrorCode): number {
  return HTTP_FOR[code];
}

/** Extract a `Bearer <token>` value; "" when absent/malformed. */
export function bearerToken(header: string | undefined): string {
  if (!header || !header.startsWith("Bearer ")) return "";
  return header.slice(7).trim();
}

/** Constant-time comparison; false on any empty/length/format mismatch. */
export function constantTimeEqual(left: string, right: string): boolean {
  if (!left || !right) return false;
  const a = Buffer.from(left);
  const b = Buffer.from(right);
  if (a.length !== b.length) return false;
  return timingSafeEqual(a, b);
}

/** Verify the presented Authorization header against the configured secret. */
export function verifyBridgeSecret(
  authorizationHeader: string | undefined,
  configuredSecret: string,
): boolean {
  const presented = bearerToken(authorizationHeader);
  return constantTimeEqual(presented, configuredSecret);
}

const REQUEST_ID_RE = /^[A-Za-z0-9_-]{8,120}$/;

/** Correlation / replay id: 8..120 url-safe chars. */
export function isValidRequestId(value: unknown): value is string {
  return typeof value === "string" && REQUEST_ID_RE.test(value);
}

/** Deterministic fixed-window key for bounded, bridge-only rate protection. */
export function rateWindowKey(nowMs: number, windowMs: number): number {
  return Math.floor(nowMs / windowMs);
}
