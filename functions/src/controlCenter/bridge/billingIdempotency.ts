/**
 * Phase 2C Billing Admin idempotency.
 *
 * Uses the existing server-only admin_bridge_requests collection but adds
 * a lease for subscription_admin so an interrupted force-sync cannot remain
 * permanently stuck as a fake successful replay.
 *
 * Shared Phase 1C idempotency semantics are intentionally untouched.
 */
import {db} from "../../config/firebase";

const REQUESTS_COLLECTION = "admin_bridge_requests";

export const BILLING_REQUEST_LEASE_MS = 45_000;

function docId(
  module: string,
  requestId: string,
): string {
  return `${module}__${requestId}`;
}

export type BillingRequestClaim =
  | {
      state: "fresh";
    }
  | {
      state: "in_progress";
    }
  | {
      state: "done";
      storedResult: Record<string, unknown> | null;
    };

/**
 * First request gets a lease.
 * Retry during an active lease must wait.
 * A stale pending request can be reclaimed safely.
 * A completed request returns its stored result.
 */
export async function claimBillingRequest(
  module: string,
  requestId: string,
  nowMs = Date.now(),
  leaseMs = BILLING_REQUEST_LEASE_MS,
): Promise<BillingRequestClaim> {
  const ref =
    db.collection(REQUESTS_COLLECTION)
      .doc(docId(module, requestId));

  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);

    if (!snap.exists) {
      tx.set(ref, {
        module,
        requestId,
        status: "pending",
        createdAt: nowMs,
        claimedAt: nowMs,
        leaseUntil: nowMs + leaseMs,
        attemptCount: 1,
      });

      return {
        state: "fresh",
      };
    }

    const data = snap.data() ?? {};

    if (data.status === "done") {
      const storedResult =
        data.result &&
        typeof data.result === "object" &&
        !Array.isArray(data.result)
          ? data.result as Record<string, unknown>
          : null;

      return {
        state: "done",
        storedResult,
      };
    }

    const leaseUntil =
      typeof data.leaseUntil === "number"
        ? data.leaseUntil
        : 0;

    if (
      data.status === "pending" &&
      leaseUntil > nowMs
    ) {
      return {
        state: "in_progress",
      };
    }

    // Stale/missing legacy lease: transactionally reclaim.
    const previousAttempts =
      typeof data.attemptCount === "number"
        ? data.attemptCount
        : 0;

    tx.set(
      ref,
      {
        module,
        requestId,
        status: "pending",
        claimedAt: nowMs,
        leaseUntil: nowMs + leaseMs,
        attemptCount: previousAttempts + 1,
        reclaimedAt: nowMs,
      },
      {
        merge: true,
      },
    );

    return {
      state: "fresh",
    };
  });
}

/**
 * Cache final result so a completed retry never repeats Google Play work.
 */
export async function completeBillingRequest(
  module: string,
  requestId: string,
  result: Record<string, unknown>,
): Promise<void> {
  const ref =
    db.collection(REQUESTS_COLLECTION)
      .doc(docId(module, requestId));

  await ref.set(
    {
      status: "done",
      result,
      completedAt: Date.now(),
      leaseUntil: 0,
    },
    {
      merge: true,
    },
  );
}