/**
 * Step13.1 — read-only audit for outlets withdrawn in Control Center (own-data public read off) before the app
 * withdrawal existed: they may still be "published" in Firestore and therefore still recommended.
 *
 * Pure: no I/O. The caller supplies one Control Center row (exported read-only from Supabase) and the Firestore
 * state read for its canonical id. An outlet is eligible for an app withdrawal ONLY when every identity check
 * passes: the canonical id exists in Firestore, the Firestore registry record and the active publication were both
 * published by THIS Control Center registry record (owner), and the active publication is still published.
 */

export interface OwnDataWithdrawnRow {
  registryId: string;
  canonicalPlaceId: string | null;
  /** own_data_publication_heads.active */
  headActive: boolean;
  displayName?: string | null;
}

export interface AppPublicationState {
  registryExists: boolean;
  /** place_registry.controlCenterMasterRegistryId */
  registryOwnerId: string | null;
  provenanceSource: string | null;
  activePublicationId: string | null;
  publicationExists: boolean;
  publicationStatus: string | null;
  /** place_publications.controlCenterMasterRegistryId of the active version */
  publicationOwnerId: string | null;
}

export type LegacyWithdrawalDecision =
  | "eligible_for_app_withdrawal"
  | "already_withdrawn_in_app"
  | "still_public_in_own_data"
  | "missing_canonical_id"
  | "not_in_app"
  | "no_active_publication"
  | "owner_mismatch";

export interface LegacyWithdrawalAuditRow {
  registryId: string;
  canonicalPlaceId: string | null;
  displayName: string | null;
  decision: LegacyWithdrawalDecision;
  checks: {
    ownDataWithdrawn: boolean;
    canonicalInApp: boolean;
    registryOwnerMatches: boolean;
    publicationOwnerMatches: boolean;
    publicationStatus: string | null;
  };
  /** Only for eligible rows: what an operator may do after review. Nothing is executed by the audit. */
  proposedAction: "enqueue place.withdraw_master_registry" | null;
}

export function classifyLegacyWithdrawal(row: OwnDataWithdrawnRow, app: AppPublicationState | null): LegacyWithdrawalAuditRow {
  const registryOwnerMatches = !!app?.registryExists && app.registryOwnerId === row.registryId;
  const publicationOwnerMatches = !!app?.publicationExists && app.publicationOwnerId === row.registryId;
  const checks = {
    ownDataWithdrawn: !row.headActive,
    canonicalInApp: !!app?.registryExists,
    registryOwnerMatches,
    publicationOwnerMatches,
    publicationStatus: app?.publicationStatus ?? null,
  };
  const decide = (): LegacyWithdrawalDecision => {
    if (row.headActive) return "still_public_in_own_data";
    if (!row.canonicalPlaceId) return "missing_canonical_id";
    if (!app?.registryExists) return "not_in_app";
    if (!registryOwnerMatches) return "owner_mismatch";
    if (!app.activePublicationId || !app.publicationExists) return "no_active_publication";
    if (!publicationOwnerMatches) return "owner_mismatch";
    if (app.publicationStatus !== "published") return "already_withdrawn_in_app";
    return "eligible_for_app_withdrawal";
  };
  const decision = decide();
  return {
    registryId: row.registryId,
    canonicalPlaceId: row.canonicalPlaceId,
    displayName: row.displayName ?? null,
    decision,
    checks,
    proposedAction: decision === "eligible_for_app_withdrawal" ? "enqueue place.withdraw_master_registry" : null,
  };
}

export function summarizeLegacyWithdrawals(rows: readonly LegacyWithdrawalAuditRow[]): Record<LegacyWithdrawalDecision, number> {
  const out = {
    eligible_for_app_withdrawal: 0, already_withdrawn_in_app: 0, still_public_in_own_data: 0,
    missing_canonical_id: 0, not_in_app: 0, no_active_publication: 0, owner_mismatch: 0,
  } as Record<LegacyWithdrawalDecision, number>;
  for (const row of rows) out[row.decision]++;
  return out;
}
