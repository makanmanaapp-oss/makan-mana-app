/**
 * Phase 1C-A1 — Firestore-backed admin-bridge audit writer.
 * Persists the unified audit event contract to `admin_audit_events` (server-only,
 * append-only from clients per firestore.rules). Secrets are never included.
 */
import {db} from "../../config/firebase";
import {
  AuditStatus,
  buildAuditEvent,
} from "../../domain/controlCenterBridge/auditContract";

const AUDIT_COLLECTION = "admin_audit_events";

export async function writeAdminAuditEvent(input: {
  requestId: string;
  module: string;
  action: string;
  actor: string;
  targetType: string;
  targetId: string;
  before: unknown;
  after: unknown;
  status: AuditStatus;
  errorCode: string | null;
  metadata?: Record<string, unknown>;
  source: string;
}): Promise<string> {
  const ref = db.collection(AUDIT_COLLECTION).doc();
  const event = buildAuditEvent({
    ...input,
    eventId: ref.id,
    createdAt: Date.now(),
  });
  await ref.set(event);
  return ref.id;
}
