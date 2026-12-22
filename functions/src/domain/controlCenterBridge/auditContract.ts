/**
 * Phase 1C-A1 — Unified admin-bridge audit event contract (PURE).
 *
 * The canonical shape every trusted admin-bridge action must emit. Append-only
 * from normal clients (see firestore.rules). NEVER contains passwords, tokens,
 * bridge secrets, private keys, or raw authorization headers — `redactMetadata`
 * defensively strips anything that looks sensitive before persistence.
 */
export type AuditStatus = "OK" | "IDEMPOTENT" | "ERROR";

export interface AdminAuditEvent {
  eventId: string;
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
  metadata: Record<string, unknown>;
  source: string;
  createdAt: number;
}

const FORBIDDEN_KEY_RE =
  /(secret|token|authorization|auth[_-]?header|password|passwd|api[_-]?key|private[_-]?key|bearer|credential)/i;

/** Strip sensitive-looking keys and bound string sizes. Pure. */
export function redactMetadata(
  meta: Record<string, unknown> | undefined,
): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(meta ?? {})) {
    if (FORBIDDEN_KEY_RE.test(key)) {
      out[key] = "[redacted]";
      continue;
    }
    out[key] =
      typeof value === "string" && value.length > 500 ? value.slice(0, 500) : value;
  }
  return out;
}

/** Build a fully-formed, redacted audit event. Pure (caller supplies id + clock). */
export function buildAuditEvent(input: {
  eventId: string;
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
  createdAt: number;
}): AdminAuditEvent {
  return {
    eventId: input.eventId,
    requestId: input.requestId,
    module: input.module,
    action: input.action,
    actor: input.actor || "control_center",
    targetType: input.targetType,
    targetId: input.targetId,
    before: input.before ?? null,
    after: input.after ?? null,
    status: input.status,
    errorCode: input.errorCode ?? null,
    metadata: redactMetadata(input.metadata),
    source: input.source,
    createdAt: input.createdAt,
  };
}
