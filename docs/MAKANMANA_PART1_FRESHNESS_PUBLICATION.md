# MakanMana Part 1 — Phase 1.6
# Place Freshness, Business Status, Publication Eligibility & Versioning Engine

**Status: EMULATOR-ONLY. No production place was published, hidden, rolled back or exposed to the mobile app.**

This document specifies the deterministic engine built in Phase 1.6. It follows
Phase 1.1 (audit), 1.2 (canonical contracts), 1.3/1.3A (staging + provenance +
rules), 1.4 (dedup/merge) and 1.5 (tag taxonomy).

Everything here is **additive**. `functions/src/index.ts` does not import the
publication module, so the production path is untouched:

```
Google Places → places_cache / place_details → PlaceCandidate / PlaceSummary → Flutter cards
```

---

## 1. Freshness policy registry

Source: `functions/src/domain/places/publication/freshnessPolicy.ts`

Every field carries an **independent TTL**. All thresholds are named constants —
there are no magic numbers inside the evaluator.

Per-field policy fields:

| Field | Meaning |
| --- | --- |
| `fieldId` | canonical field identifier |
| `staleAfterSeconds` | age at which the field becomes aging/stale |
| `expiresAfterSeconds` | age at which the field becomes a dead fact |
| `criticality` | `low` \| `medium` \| `high` \| `critical` |
| `allowStaleDisplay` | may an expired value still be rendered (labelled)? |
| `blockPublicationWhenExpired` | does expiry block publication? |
| `requiresWarningWhenStale` | does stale mandate a warning? |
| `refreshPriority` | 1 = immediate … 5 = deferred |
| `version` | policy registry version (`freshness_policy_v1`) |

Default registry (13 fields):

| Field | Stale after | Expires after | Criticality | Stale display | Blocks publication | Priority |
| --- | --- | --- | --- | --- | --- | --- |
| `businessStatus` | 3 d | 30 d | critical | yes | **yes** | 1 immediate |
| `openingHours` | 7 d | 60 d | critical | **no** | **yes** | 1 immediate |
| `halalEvidence` | 90 d | 365 d | critical | **no** | **yes** | 2 high |
| `allergenEvidence` | 90 d | 365 d | critical | **no** | **yes** | 2 high |
| `dietaryEvidence` | 90 d | 365 d | high | yes | no | 2 high |
| `location` | 90 d | 365 d | high | yes | **yes** | 2 high |
| `address` | 90 d | 365 d | high | yes | no | 3 normal |
| `merchantData` | 30 d | 180 d | high | yes | no | 3 normal |
| `price` | 30 d | 180 d | medium | yes | no | 3 normal |
| `rating` | 14 d | 120 d | medium | yes | no | 3 normal |
| `reviewCount` | 14 d | 120 d | medium | yes | no | 3 normal |
| `tags` | 60 d | 365 d | medium | yes | no | 4 low |
| `images` | 90 d | 540 d | low | yes | no | 5 deferred |

Rationale for the four `critical` fields: a closed shop shown as open, an
`open_now` computed from dead hours, an expired halal certificate still shown as
"certified", and an expired allergen record implying "safe" are all user-harm
outcomes — not cosmetic staleness.

`withPolicyOverrides()` builds a modified registry for tests without mutating the
default (verified by test).

---

## 2. Field-level evaluation

Source: `publication/freshnessEvaluator.ts` → `evaluateFieldFreshness(input, policy, now)`

`now` is **always injected**; no helper calls `Date.now()`, so every test is
deterministic.

Returns: `state`, `ageSeconds`, `stale`, `expired`, `displayAllowed`,
`publicationBlocked`, `warningCode`, `refreshPriority`, `nextRefreshAt`.

States: `fresh` | `aging` | `stale` | `expired` | `unknown`.

Rules:

1. Neither `fetchedAt` nor `verifiedAt` → **`unknown`** (never `fresh`).
   `ageSeconds` stays `undefined` — we do not invent an age.
2. Reference time = **max(`fetchedAt`, `verifiedAt`)** — human/merchant
   verification refreshes a field.
3. Explicit `staleAfter` / `expiresAt` on the record **override** the policy TTL
   (e.g. a halal certificate with its own expiry date).
4. Past the stale threshold: first half of the stale→expiry window is `aging`,
   second half is `stale`.
5. Past expiry → `expired`; `publicationBlocked` is true only when the policy
   says `blockPublicationWhenExpired`.
6. `displayAllowed` is false for expired fields whose policy sets
   `allowStaleDisplay: false` (hours, halal, allergen).

---

## 3. Place-level freshness

`evaluatePlaceFreshness(inputs, now, registry)` returns `fieldResults`,
`overallFreshnessState`, `staleFieldIds`, `expiredFieldIds`,
`criticalExpiredFieldIds`, `publicationBlocked`, `requiredWarnings`,
`nextRefreshAt`, `refreshPriority`.

**Overall state rules (documented, not averaged):**

1. If **any** `critical` field is expired → overall is `expired`.
2. Otherwise take the **worst** field state, ordered
   `expired > stale > aging > unknown > fresh`.
3. A field with no input at all is `unknown`, never `fresh`.

We deliberately do **not** emit a 0..1 freshness score: an average would hide one
expired safety field behind nine fresh ones. The critical field stays visible in
`criticalExpiredFieldIds` and in `requiredWarnings`.

---

## 4. Business status transitions

Source: `publication/stateMachines.ts` → `canTransitionPlaceStatus`,
`checkPlaceStatusTransition`, `assertValidPlaceStatusTransition`.

Allowed without extra evidence:

- `pending_validation → active | permanently_closed | hidden_by_admin | community_unverified`
- `active → temporarily_closed | permanently_closed | moved | hidden_by_admin | stale_critical`
- `temporarily_closed → active | permanently_closed | hidden_by_admin | stale_critical`
- `community_unverified → active | temporarily_closed | permanently_closed | hidden_by_admin | stale_critical`
- `stale_critical → temporarily_closed | permanently_closed | hidden_by_admin`
- `permanently_closed → hidden_by_admin`
- `moved → permanently_closed | hidden_by_admin`

**Controlled transitions** (require `ControlledTransitionEvidence`, which only the
repository layer / Admin SDK may supply — never a client):

| Transition | Required evidence | Denial code |
| --- | --- | --- |
| `permanently_closed → active` | `reopenEvidence` **and** `trustedActor` | `reopen_requires_controlled_evidence` |
| `moved → active` | `locationReviewed` | `move_requires_location_review` |
| `hidden_by_admin → active` | `trustedRestore` | `unhide_requires_trusted_restore` |
| `stale_critical → active` | `revalidated` | `stale_critical_requires_revalidation` |

Partial evidence is rejected (tested). Same-state transitions are rejected
(`no_op_transition`). `hidden_by_admin` has an empty unconditional allow-list, so
nothing escapes it except the controlled restore.

---

## 5. Verification transitions

Rules:

- `community_reported → admin_verified` is **denied** without `trustedActor` —
  a community report can never silently become an admin verification.
- `→ merchant_verified` requires `merchantEvidence` from any source state.
- `→ admin_verified` requires `trustedActor`.
- `rejected` has an empty allow-list: leaving it always requires `revalidated`,
  and `trustedActor` alone is explicitly insufficient (tested).
- History remains auditable via `place_status_audit` (Part L).

---

## 6. Publication transitions

Allowed:

`draft → needs_review`, `needs_review → approved`, `approved → published`,
`published → stale | hidden | superseded`, `rejected → needs_review | draft`,
`approved/needs_review → rejected`, `needs_review → draft`.

**Absolute prohibitions** (no evidence can unlock them):

| Denied | Code |
| --- | --- |
| `draft → published` | `draft_cannot_publish_directly` |
| `needs_review → published` | `needs_review_cannot_publish_directly` |
| `rejected → published` | `rejected_cannot_publish` |
| `superseded → published` | `superseded_version_cannot_republish` |

**Controlled re-publication:**

| Transition | Required evidence |
| --- | --- |
| `stale → published` | `revalidated` **and** `newVersionCreated` |
| `hidden → published` | `trustedRestore` **and** `newVersionCreated` |

`approved` is not `published`: approval only makes a record *eligible*; the
publication itself is a separate immutable version (Part H).

---

## 7. Eligibility engine

Source: `publication/eligibilityEngine.ts` → `evaluatePublicationEligibility(place, ctx)`

Returns `eligible`, `blockingReasons[]`, `warnings[]`, `requiredActions[]`,
`completenessResult`, `freshnessResult`, `conflictResult`, `safetyResult`,
`statusResult`, `verificationResult`, `version`.

`eligible` is true **only** when `blockingReasons` is empty. Warnings never block —
they mandate honest labelling on the card (Phase 1.9).

Named thresholds live in `eligibilityConfig.ts`:

| Threshold | Default |
| --- | --- |
| `minCompleteness` | 0.60 |
| `standardCompleteness` | 0.80 |
| `minReviewCountForStrongEvidence` | 10 |
| `minTagConfidenceForApproved` | 0.50 |
| `unknownHoursBlocksPublication` | false (warn) |
| `unknownPriceBlocksPublication` | false (warn) |
| `requiredProvenanceFields` | `displayName`, `coordinates` |

`withEligibilityOverrides()` produces a modified config without mutating the
default — used to prove the configurable hours policy in both directions.

---

## 8. Blocking reasons

`not_approved`, `invalid_business_status`, `permanently_closed`,
`merged_or_superseded_alias`, `missing_stable_identity`, `invalid_location`,
`below_minimum_completeness`, `unresolved_duplicate`,
`unresolved_safety_conflict`, `expired_critical_freshness`,
`missing_required_provenance`, `invalid_or_unapproved_tags`,
`invalid_media_fallback_state`, `verification_rejected`,
`verification_not_allowed`.

Required actions surfaced alongside: `approve_record`, `resolve_duplicate`,
`resolve_safety_conflict`, `refresh_critical_fields`, `improve_completeness`,
`attach_provenance`, `fix_location`, `fix_identity`, `review_tags`,
`review_media`, `revalidate_verification`.

---

## 9. Warning reasons

`unknown_price`, `estimated_price`, `unknown_hours`, `stale_rating`,
`low_review_evidence`, `community_reported_status`, `incomplete_allergen_data`,
`inferred_tags`, `completeness_needs_labels`, `stale_non_critical_field`,
`halal_evidence_recheck`.

---

## 10. Honest display states

Source: `publication/displayState.ts`. Pure helpers, **not connected to Flutter**
(that is Phase 1.9). No helper may fabricate open/price/rating/safety.

| Helper | Guarantees |
| --- | --- |
| `deriveHoursDisplayState` | expired hours → `hours_expired` with `canComputeOpenNow: false`; missing hours → `hours_unknown`; `known` with empty `periods` → `hours_unknown`; closed statuses override |
| `derivePriceDisplayState` | `unknown` stays `price_unknown`; inferred → `estimated_price`; expired → `price_expired` and the old band/spend are **not** passed through |
| `deriveRatingDisplayState` | missing rating → hidden; missing `reviewCount` → hidden; expired → hidden; stale → shown with `rating_stale` |
| `deriveBusinessDisplayState` | permanently closed / hidden → `blocked` + `blockedFromPublic`; temporarily closed → not a primary suggestion; expired business status → `status_unknown` even when the stored status says `active` |
| `deriveSafetyWarningState` | expired halal evidence → `halal_recheck_required` (never `halal_certified`); `possible_non_halal` **persists** through expiry (fail-closed); missing or expired allergen evidence → `allergenUnknown` — never "safe" |

---

## 11. Publication versioning

Source: `publication/publicationVersion.ts`, `publication/publicationBuilder.ts`

`PlacePublicationVersion` fields: `publicationId`, `placeId`, `versionNumber`,
`sourceCanonicalVersion`, `snapshot`, `publicationStatus`, `publishedBy`,
`publishedAt`, `effectiveFrom`, `effectiveUntil?`, `supersedesPublicationId?`,
`rollbackOfPublicationId?`, `eligibilitySnapshot`, `warnings`, `changeSummary`,
`contentHash`, `algorithmVersion`, `configVersion`, `createdAt`.

Guarantees:

- **Immutable** — the repository returns the existing document instead of
  overwriting; the Firestore implementation uses `create()`, not `set()`.
- **Deterministic content hash** — canonical serialisation with recursively
  sorted keys.
- **Increasing `versionNumber`** for genuinely different content.
- **Full approved snapshot preserved**, including the derived honest display state.
- `buildPublicationVersion()` **throws** `PublicationNotEligibleError` when the
  record is not eligible — there is no code path that publishes while bypassing
  validation, completeness or conflict checks.

**Content hash excludes derivation metadata.** `displayState.derivedAt` is a
computation timestamp, not a published fact. It is stripped before hashing —
otherwise publishing identical content at two different moments would produce
different hashes and break idempotency. This was caught by test 33b.

---

## 12. Rollback behaviour

Source: `publication/publicationRollback.ts`

`PlacePublicationRollback` fields: `rollbackId`, `placeId`, `fromPublicationId`,
`targetPublicationId`, `requestedBy`, `approvedBy?`, `reasonCode`, `notes?`,
`requestedAt`, `executedAt?`, `status`, `auditEntries`, `resultingPublicationId?`.

Statuses: `requested` → `approved` → `executed_in_emulator`; plus `rejected`,
`cancelled`, `failed` (`failed` may be retried to `approved`). `requested`
cannot jump straight to `executed_in_emulator`.

Execution semantics:

1. A **new** version is created carrying the target's snapshot, with
   `rollbackOfPublicationId` and `supersedesPublicationId` set.
2. The previously active version is marked `superseded` with an `effectiveUntil`
   stamp — **it is never deleted**.
3. The emulator active pointer moves to the new restored version.
4. Audit entries are appended at request, approve and execute.
5. A `rollback_executed` cache-invalidation event is appended.
6. Re-executing the same rollback is **idempotent** — no additional version.

---

## 13. Cache invalidation events

Source: `publication/cacheInvalidation.ts`. **Contract + emulator storage only —
no live cache is invalidated in this phase.**

Reasons: `publication_created`, `publication_superseded`, `rollback_executed`,
`business_status_changed`, `critical_freshness_expired`, `merge_executed`,
`tag_set_changed`, `media_changed`, `location_moved`.

Scopes: `place_card`, `place_detail`, `coverage_pool`, `area_feed`,
`search_index`, `suggestion_pool`. `coverage_pool` / `area_feed` are declared for
Phase 1.7 but not wired.

Event fields: `eventId`, `placeId`, `reason`, `affectedScopes`,
`publicationVersion?`, `coveragePoolVersion?`, `createdAt`, `algorithmVersion`.
`eventId` is deterministic, so appending the same event twice is idempotent.

---

## 14. Repository design

Interfaces (`publication/publicationRepository.ts`):
`PlacePublicationRepository`, `PlaceRollbackRepository`,
`PlaceStatusAuditRepository`, `PlaceCacheInvalidationRepository`.

Implementations: `InMemoryPublicationStore` (unit tests) and
`FirestorePublicationStore` (emulator tests only; **not** exported from the
module barrel so pure unit tests stay Firestore-free).

Emulator-only collections:

```
place_publications/{publicationId}
place_publication_heads/{placeId}
place_publication_rollbacks/{rollbackId}
place_status_audit/{auditId}
place_cache_invalidations/{eventId}
```

Deliberately **absent** operations: production mobile reads, live
`place_registry` writes, real cache invalidation, browser-admin direct writes,
and hard delete. A test asserts none of these method names exist and that the
source contains no `place_registry` reference. All list operations are bounded by
`MAX_PUBLICATION_PAGE_LIMIT = 100`.

---

## 15. Security boundary

`firestore.rules` gains explicit `allow read, write: if false` for all five
collections above (plus the rollback `audit` subcollection). These denies are
equivalent to the existing catch-all but make intent auditable, and they do not
loosen anything. **No browser-admin direct access was added** — these collections
are Admin SDK only.

Verified with `@firebase/rules-unit-testing` from a real client perspective:
normal authenticated users and unauthenticated users cannot read, write, query,
publish, roll back or move the active pointer. A regression test also confirms
the pre-existing production path (`places_cache` readable when signed in, not
writable) is unchanged.

---

## 16. Golden scenarios

| # | Scenario | Result |
| --- | --- | --- |
| A | Active, complete, fresh | eligible |
| B | Active, unknown price | eligible + `unknown_price` warning; display `price_unknown`, no band invented |
| C | Active, expired hours | `canComputeOpenNow: false`; blocked by default policy (`expired_critical_freshness`) |
| D | Permanently closed | blocked; display `blocked`, `blockedFromPublic` |
| E | Unresolved duplicate | blocked (`unresolved_duplicate`) |
| F | Halal evidence expired | never `halal_certified` → `halal_recheck_required`; also blocks publication |
| G | Existing publication rolled back | history preserved (3 versions), pointer moved, nothing deleted |
| H | Same publication submitted twice | one version, version number not incremented, one invalidation event |

---

## 17. Emulator-only status

No production integration occurred. `functions/src/index.ts` does not import the
publication module. No Cloud Function, callable or trigger references it. No
`place_registry` document was created. No data was published to the mobile app.
No deployment was performed.

---

## 18. Future dependency — Phase 1.7 (Shared Place Database)

Phase 1.7 will consume: `PlacePublicationHead` as the read pointer, the
`coverage_pool` / `area_feed` invalidation scopes declared here, and
`PlaceLocation.canonicalCellId` (still unfilled). The publication version is the
intended unit of area-level caching.

## 19. Future dependency — Phase 1.8 (admin publication)

Phase 1.8 will drive `evaluatePublicationEligibility` → `buildPublicationVersion`
→ repository through an admin surface, supplying `TrustedActor` and
`ControlledTransitionEvidence` server-side. `requiredActions[]` is designed to be
rendered directly as an admin to-do list.

## 20. Future dependency — Phase 1.9 (card display)

Phase 1.9 will map `HonestDisplayState` onto the Flutter card and localise the
canonical warning codes. The invariant to carry forward: the card renders the
derived state and never recomputes `open_now`, price or rating from raw fields.

---

## 21. Explicit statement

> **No production place was published, hidden, rolled back or exposed to the
> mobile app.**

---

## Phase 1.14C.1 update — location freshness
Trusted location enrichment stamps `providerFetchedAt` + `locationVerifiedAt` and
sets `locationFreshUntil = fetchedAt + 30 days` (coordinates are stable; kedai
rarely move). A record is "fresh" when it has valid coordinates and
`locationFreshUntil > now`; fresh records are **not** re-fetched or re-written
(idempotency). Each enriched snapshot carries `locationResponseChecksum` for
change detection.
