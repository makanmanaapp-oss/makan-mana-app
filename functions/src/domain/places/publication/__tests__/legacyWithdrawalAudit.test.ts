/** Step13.1 — read-only legacy withdrawal audit: only fully matching identities are eligible. */
import test from "node:test";
import assert from "node:assert/strict";

import {classifyLegacyWithdrawal, summarizeLegacyWithdrawals, type AppPublicationState} from "../legacyWithdrawalAudit";

const REG = "6781201b-26f6-4fe9-8425-0cea8a0984d7";
const row = {registryId: REG, canonicalPlaceId: "CCM-aaaa", headActive: false, displayName: "QA outlet"};
const app = (over: Partial<AppPublicationState> = {}): AppPublicationState => ({
  registryExists: true, registryOwnerId: REG, provenanceSource: "makanmana_master_registry",
  activePublicationId: "CCMASTER-1", publicationExists: true, publicationStatus: "published", publicationOwnerId: REG, ...over,
});

test("withdrawn in own-data, published in the app by the same registry record: eligible", () => {
  const r = classifyLegacyWithdrawal(row, app());
  assert.equal(r.decision, "eligible_for_app_withdrawal");
  assert.equal(r.proposedAction, "enqueue place.withdraw_master_registry");
  assert.deepEqual(r.checks, {ownDataWithdrawn: true, canonicalInApp: true, registryOwnerMatches: true,
    publicationOwnerMatches: true, publicationStatus: "published"});
});

test("an outlet still public in own-data is never a candidate", () => {
  assert.equal(classifyLegacyWithdrawal({...row, headActive: true}, app()).decision, "still_public_in_own_data");
});

test("already withdrawn in the app needs no action", () => {
  const r = classifyLegacyWithdrawal(row, app({publicationStatus: "withdrawn"}));
  assert.equal(r.decision, "already_withdrawn_in_app");
  assert.equal(r.proposedAction, null);
});

test("a canonical id absent from Firestore is reported, not acted on", () => {
  assert.equal(classifyLegacyWithdrawal(row, null).decision, "not_in_app");
  assert.equal(classifyLegacyWithdrawal(row, app({registryExists: false})).decision, "not_in_app");
  assert.equal(classifyLegacyWithdrawal({...row, canonicalPlaceId: null}, app()).decision, "missing_canonical_id");
});

test("another registry record owning the Firestore registry or the active publication blocks any action", () => {
  assert.equal(classifyLegacyWithdrawal(row, app({registryOwnerId: "other-registry"})).decision, "owner_mismatch");
  assert.equal(classifyLegacyWithdrawal(row, app({publicationOwnerId: "other-registry"})).decision, "owner_mismatch");
  assert.equal(classifyLegacyWithdrawal(row, app({registryOwnerId: null})).decision, "owner_mismatch");
  assert.equal(classifyLegacyWithdrawal(row, app({publicationOwnerId: "other-registry"})).proposedAction, null);
});

test("a registry without an active publication is reported", () => {
  assert.equal(classifyLegacyWithdrawal(row, app({activePublicationId: null, publicationExists: false})).decision, "no_active_publication");
});

test("summary counts every decision", () => {
  const s = summarizeLegacyWithdrawals([classifyLegacyWithdrawal(row, app()), classifyLegacyWithdrawal(row, null),
    classifyLegacyWithdrawal(row, app({publicationStatus: "withdrawn"}))]);
  assert.equal(s.eligible_for_app_withdrawal, 1);
  assert.equal(s.not_in_app, 1);
  assert.equal(s.already_withdrawn_in_app, 1);
  assert.equal(s.owner_mismatch, 0);
});
