# MakanMana — PART 1 / Phase 1.14D
## Controlled first-batch migration (approved executor) + trusted callable readiness

Status: **PARTIAL PASS.** The locked 25-SAFE batch migrated correctly,
idempotently, with proven rollback through the **approved (emulator-only)
executor**; the trusted callable is **deploy-ready but not deployed** (owner chose
PARTIAL PASS). Production canonical collections stay **0**; global production stays
`legacyOnly`. No live deploy, no IAM change, no restore, no Play upload.

> IDs masked. No secrets/tokens/UIDs/raw user data.

## Architectural constraint (governs this phase)
The canonical migration system is **emulator-only by Phase 1.12 design**; there is
no production canonical executor or read adapter, and building one was forbidden
("do not invent a new unsafe migration path"). The "controlled first batch" was
therefore executed on the only approved target — the pure/emulator executor — which
fully validates correctness, idempotency, and rollback without writing production
canonical data. See `MAKANMANA_PART1_FINAL_CLOSEOUT.md`.

## 1. Pre-write snapshot (read-only)
Production canonical/migration/publication/marker collections: **all 0**. Deployed
functions: getNearbyPlaces, getSuggestions (+ others); `submitPlaceCorrection` NOT
deployed. Flags: `legacyOnly`, all canonical/correction OFF.

## 2. Batch execution (approved executor)
`executeMigrationPlanInEmulator` — plan `targetCollectionMode=emulator_only`,
status `approved_for_emulator`, scoped to the 25-record manifest only.
- **Attempted 25 · migrated 25 · failed 0 · held 0.**
- Aliases created: **125** (per-candidate legacy/provider/deep-link/internal sets).
- Checkpoint: `completed`; operation ID = checkpoint ID.
- Every canonical record: `emulatorOnly:true`, `published:false`, coordinates present.
- Completion marker: **`emulator_complete`** (production markers forbidden by design).
- `wroteProductionData:false`, `deletedLegacyData:false` (type-level guarantees).

## 3. Post-migration verification ✅
- canonical count == batch (25) · all have coordinates · all emulator-only/unpublished.
- **Idempotent**: rerun skipped 25, created 0 new canonical, no duplicate aliases.
- Completion marker OK. Rollback rehearsal deactivated 25 (non-destructive).
- **Production canonical collections unchanged (0 before == 0 after).**
- Legacy `place_details` untouched; unknown non-location fields stay unknown.

## 4. Reference resolution
Batch aliases map legacy provider IDs → canonical IDs, so legacy references would
resolve after a (future) production migration. No reference rewritten now; 0 blocking.

## 5. Trusted callable — deploy-ready, HELD
- `submitPlaceCorrection` wired in `index.ts`; region asia-southeast1; App Check
  monitoring (enforceAppCheck OFF); server-derived snapshot/idempotency/rate-limit;
  claims/ADMIN_UIDS authorization; `place_details` fallback (canonical pubs empty).
- **Not deployed.** Preconditions for a future deploy: (1) set `serviceAccount`
  = `makanmana-correction-runtime@…` in the onCall options; (2) grant
  `roles/iam.serviceAccountUser` on that SA (its IAM policy is currently empty).
- Exact command if approved:
  `firebase deploy --only functions:submitPlaceCorrection --project makanmana-c59f3`.

## 6. Rules deploy decision
No rules change made. Repo ruleset is the tested **147/147** set; a rules deploy is
only warranted if production differs, and no correction-specific rule needs to go
live while the callable is undeployed and correction UI is OFF.

## 7. Not executed (HELD by owner PARTIAL PASS + emulator-only architecture)
Smoke tests (no live deploy), production shadow comparison (adapter is a stub;
canonical pubs = 0), internal cohort (flags are compile-time; none enabled),
observability window (nothing new live to observe). Reports record these honestly
— no metrics invented.

## 8. Rollback
Proven: emulator batch rollback deactivated 25 (non-destructive); legacy fallback
immediate (production never left legacyOnly, all flags OFF). Callable rollback
(`functions:delete`) n/a — not deployed.

## 9. Regression
Backend tsc 0 · unit 533 · emulator 44 · rules 147. Flutter + Control Center: see
final report. No Flutter/Dart source changed this phase.

## 10. Final state → see `MAKANMANA_PART1_FINAL_CLOSEOUT.md`
Production `legacyOnly`; canonical collections 0; global completion false; 601
records unmigrated; first cohort validated in the approved environment; **Part 1 =
PARTIAL PASS**, safely paused at the controlled boundary.

---

## SUPERSEDED by Phase 1.14E (production enablement)
The emulator-only limitation is resolved: a production-safe canonical executor + read adapter were built and the first 25-SAFE cohort was migrated to REAL production canonical storage (place_registry/publications/heads/aliases + batch checkpoint), verified and idempotent. submitPlaceCorrection is deployed with the dedicated runtime SA (minimal actAs IAM). Rules unchanged (server-only). Public/global stays legacyOnly; global completion false; 601 unmigrated. Status PARTIAL PASS (live device/authenticated-cohort QA env-limited). See MAKANMANA_PART1_PHASE_1_14E_PRODUCTION_ENABLEMENT.md + MAKANMANA_PART1_FINAL_PRODUCTION_CLOSEOUT.md.
