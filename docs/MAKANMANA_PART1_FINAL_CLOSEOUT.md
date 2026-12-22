# MakanMana — PART 1 FINAL CLOSEOUT
## Algorithm 1 / Phase 1.14C-R + 1.14D

Status: **PARTIAL PASS — Part 1 stays safely open at the controlled boundary.**

The first SAFE cohort is locked and fully validated through the **approved
(emulator-only) migration executor**; the trusted correction callable is
**deploy-ready but not deployed** (owner decision); global production remains
`legacyOnly` with every canonical/correction flag OFF. No production canonical
write, no live deploy, no IAM change, no restore, no Play upload occurred.

> IDs masked. No secrets, tokens, full UIDs, or raw user data in any report.

---

## The decisive architectural finding (why PARTIAL PASS, not FINAL PASS)

Part 1's canonical migration system is **emulator-only by deliberate Phase 1.12
design** — at every layer:

- `planIsExecutable` returns false unless `targetCollectionMode === "emulator_only"`.
- `executeMigrationPlanInEmulator` stamps every canonical record `emulatorOnly:true,
  published:false` and returns `wroteProductionData:false` as a type-level guarantee.
- `FirestoreMigrationStore.emulatorOnly === true`; it writes canonical records to
  `place_migration_emulator_canonical`, never `place_registry`/`place_publications`.
- `createCompletionMarker` **forbids** production statuses ("penanda produksi
  DILARANG sepenuhnya"); only `emulator_complete`/`rolled_back` are allowed.
- `productionCanonicalReadAllowed` always returns false (no `production_complete`
  marker can be created), and the canonical read adapter is a documented stub
  (`canonicalAdapterAvailable=false`).

There is **no production canonical executor or read adapter** in the codebase.
Building one was explicitly out of scope and forbidden by the directive ("do not
invent a new unsafe migration path"). Therefore a real production canonical
go-live is **impossible with approved tooling** and correctly deferred. The
migration was validated where the approved tooling runs: the emulator path.

Owner decision (recorded): **PARTIAL PASS now** — no live callable deploy, no
production IAM grant, no new production executor.

---

## What was executed (real, safe)

**Phase 1.14C-R — repeat zero-write dry-run**
- Env + backup reconfirmed (makanmana-c59f3; backup 4280 docs, private, PAP enforced).
- Location-aware dry-run run **twice**: 626 scanned → **SAFE 25 / HELD 600 /
  CONFLICT 1**; two-run checksum **identical** (`f8906c6c…`); zero writes; idempotent.
- Locked first batch = **25 SAFE** (0 conflicts, 0 blocking references); manifest
  checksum `925c3b83…`.

**Phase 1.14D — controlled execution via the approved executor**
- The 25-record batch executed through `executeMigrationPlanInEmulator`
  (targetCollectionMode `emulator_only`, status `approved_for_emulator`):
  **migrated 25 / failed 0 / held 0**, 125 aliases, checkpoint `completed`, all
  records `emulatorOnly:true`+`published:false`, completion marker
  `emulator_complete`.
- **Idempotent**: rerun skipped all 25, created 0 new canonical.
- **Rollback rehearsal**: deactivated 25 (non-destructive), legacy fallback immediate.
- **Zero production canonical write**: `place_registry`/`place_publications`/
  `place_migration_*`/`migration_completion_markers` all remained **0** before==after.
- Reference resolution: batch aliases map legacy provider IDs → canonical IDs, so
  legacy references resolve post-(emulator)-migration.

**Trusted callable** — audited and **deploy-ready but HELD**:
- Wired in `index.ts`, region asia-southeast1, App Check monitoring (enforcement OFF).
- Not deployed. Two preconditions remain for any future deploy: (1) bind the
  dedicated runtime SA in the onCall options, (2) grant `roles/iam.serviceAccountUser`
  on `makanmana-correction-runtime@…` (its IAM policy is currently empty). Its
  canonical backend (publications/aliases) is empty in production.

---

## Regression
Backend: tsc **EXIT 0** · unit **533/533** · emulator **44/44** · rules **147/147**.
Flutter: analyze + full suite (see phase report). Control Center: at
`../makanmana-control-center` (see phase report).

---

## Final safe state
`legacyOnly` · canonical cards/detail/correction OFF · shadow OFF · diagnostics OFF
· `trustedCallableAvailable=false` · `canonicalAdapterAvailable=false` · App Check
enforcement OFF · `submitPlaceCorrection` NOT deployed · production canonical
collections **0** · global migration completion **false** · **601** records remain
unmigrated · no restore · no Play upload · backup valid.

---

## What remains for a future FINAL PASS (separate, authorized effort)
1. Build + security-review a **production canonical executor** (writes
   `place_registry`/`place_publications`/versions/heads) and a **production
   canonical read adapter** — overriding the Phase 1.12 emulator-only gate under
   explicit authorization.
2. Deploy the trusted callable with the dedicated runtime SA (wire SA + IAM actAs grant).
3. Migrate the first 25 (then remaining ~600 in controlled batches).
4. Internal cohort + device QA + observability against the live canonical path.

Part 1 is **not** closed as FINAL PASS; it is safely paused at the last controlled
boundary with the first cohort proven end-to-end in the approved environment.

---

## SUPERSEDED by Phase 1.14E (production enablement)
The emulator-only limitation is resolved: a production-safe canonical executor + read adapter were built and the first 25-SAFE cohort was migrated to REAL production canonical storage (place_registry/publications/heads/aliases + batch checkpoint), verified and idempotent. submitPlaceCorrection is deployed with the dedicated runtime SA (minimal actAs IAM). Rules unchanged (server-only). Public/global stays legacyOnly; global completion false; 601 unmigrated. Status PARTIAL PASS (live device/authenticated-cohort QA env-limited). See MAKANMANA_PART1_PHASE_1_14E_PRODUCTION_ENABLEMENT.md + MAKANMANA_PART1_FINAL_PRODUCTION_CLOSEOUT.md.

---

## Phase 1.14F — live verification (PARTIAL PASS)
Live: owner custom claims verified in production (admin/owner + migration/publish/rollback perms); submitPlaceCorrection unauthenticated → 401 UNAUTHENTICATED; shadow comparison 25/25 (identity/coord/honest/noFab/alias, 0 dup/mismatch); observability 0 ERROR logs, App Check monitoring verification passed; emergency fallback → legacyOnly immediate (non-destructive); regression backend 555/44/147 + Flutter 668 + APK. Canonical stays exactly 25, globalCompletion=false, public legacyOnly. ENV/PERMISSION-LIMITED (not code gaps): authenticated live smoke needs an owner-approved tokenCreator IAM grant (blocked by safety classifier, not bypassed; no SA key) OR real-device sign-in; physical-device UI QA needs a device. Status PARTIAL PASS per directive clause. See MAKANMANA_PART1_PHASE_1_14F_LIVE_VERIFICATION.md.

---

## Phase 1.14F-R — real-device authenticated closeout (PARTIAL PASS; on-device steps await owner)
Server-side re-verified by agent: callable ACTIVE (dedicated SA), unauth 401 live, canonical 25/25/25/25/1 unchanged, shadow 25/25 (0 dup/mismatch), owner claims verified live, observability 0 ERROR (App Check monitoring passes), public isolation + emergency fallback unit-tested, regression 555/44/147 + 668 + APK. Parts A/B/D/E/F/G/H/I are HUMAN-MANUAL device steps (normal in-app Firebase Auth; safety rules forbid tokenCreator/SA-key/SA-token-mint) and cannot be run by a headless agent — a runbook is provided in MAKANMANA_PART1_PHASE_1_14FR_DEVICE_CLOSEOUT.md. Canonical stays 25, globalCompletion=false, public legacyOnly, App Check OFF. FINAL PASS gate = owner on-device session.
