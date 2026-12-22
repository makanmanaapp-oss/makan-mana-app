/**
 * Phase 1C-A1 — Firestore-backed idempotency / replay protection for admin
 * bridges. Keyed by (module, requestId) in `admin_bridge_requests` (server-only).
 * A retry with the same requestId returns the stored result instead of repeating
 * the mutation.
 */
import {db} from "../../config/firebase";

const REQUESTS_COLLECTION = "admin_bridge_requests";

function docId(module: string, requestId: string): string {
  return `${module}__${requestId}`;
}

export interface ClaimResult {
  fresh: boolean;
  storedResult: Record<string, unknown> | null;
}

/**
 * Atomically claim a requestId. First call => {fresh:true}. Subsequent calls for
 * the same id => {fresh:false, storedResult} (the previously stored response, or
 * null if the first attempt has not completed yet).
 */
export async function claimRequest(
  module: string,
  requestId: string,
): Promise<ClaimResult> {
  const ref = db.collection(REQUESTS_COLLECTION).doc(docId(module, requestId));
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) {
      const data = snap.data() ?? {};
      return {
        fresh: false,
        storedResult: (data.result ?? null) as Record<string, unknown> | null,
      };
    }
    tx.set(ref, {
      module,
      requestId,
      status: "pending",
      createdAt: Date.now(),
    });
    return {fresh: true, storedResult: null};
  });
}

/** Record the final result for a claimed requestId (retry-safe response cache). */
export async function completeRequest(
  module: string,
  requestId: string,
  result: Record<string, unknown>,
): Promise<void> {
  const ref = db.collection(REQUESTS_COLLECTION).doc(docId(module, requestId));
  await ref.set(
    {status: "done", result, completedAt: Date.now()},
    {merge: true},
  );
}
