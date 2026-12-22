/**
 * Phase 1C-A1 — Bounded, bridge-ONLY abuse protection.
 *
 * A fixed-window counter in `admin_bridge_rate` (server-only), scoped per bridge
 * module. This deliberately does NOT touch normal app traffic — it only bounds
 * the trusted admin receiver operations. Default: 60 ops / 60s per module.
 */
import {db} from "../../config/firebase";
import {rateWindowKey} from "../../domain/controlCenterBridge/bridgeSecurity";

const RATE_COLLECTION = "admin_bridge_rate";

/** Returns true when the operation is within the bound; false when rate-limited. */
export async function checkBridgeRate(
  module: string,
  maxPerWindow = 60,
  windowMs = 60_000,
): Promise<boolean> {
  const window = rateWindowKey(Date.now(), windowMs);
  const ref = db.collection(RATE_COLLECTION).doc(`${module}__${window}`);
  const count = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const next = (((snap.data()?.count as number) ?? 0) + 1);
    tx.set(
      ref,
      {module, window, count: next, updatedAt: Date.now()},
      {merge: true},
    );
    return next;
  });
  return count <= maxPerWindow;
}
