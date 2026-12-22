# MakanMana PART 1 — Phase 1.11: Place correction, user report, evidence submission and admin review

Status: **implemented, additive, behind a feature flag that defaults OFF.**
Scope: Flutter (mobile) + Cloud Functions domain (emulator only) + Control Center
(mock only). Nothing in this phase is deployed, published, or wired into a
production read path.

---

## 1. What this phase is

A user who sees wrong information about a place can now say so. The report is
carried through a strict pipeline:

```
user sees place  →  snapshot captured  →  category chosen  →  proposal + evidence
      →  client validation  →  submission (dedup + rate limit)
      →  trusted review queue  →  reviewer decision  →  staging (at most)
```

The last arrow is the important one. **Accepting a report routes it to staging.
It never publishes.** Publication remains the Phase 1.6 pipeline's job, with its
own eligibility engine and versioning.

## 2. Non-negotiables and where each is enforced

| Rule | Enforced by |
| --- | --- |
| User reports never write trusted place data directly | No production callable exists; `firestore.rules` denies all client access to `place_correction_*` |
| A user correction is a proposal, not verified fact | `CorrectionProposal.verified: false` (type-level), UI copy `reportProposalNotVerified` |
| Reports are private to trusted reviewers | `firestore.rules` deny block; `toReporterVisibleSubmission` throws for non-owners |
| Reporter identity is never shown publicly | `anonymizeReporter`; `containsForbiddenPublicField`; reviewer rows carry `reporterHandle` only |
| Admin review preserves the original submission | Decision writes status only; `verify-place-corrections` check 24 |
| Evidence retains provenance | `evidenceRetainsProvenance`; every mock item carries a provenance string |
| Halal certification cannot come from a report alone | `decisionGrantsVerifiedSafety() === false`; category rules force `minimumEvidence >= 1` and `allowsExactProposedValue: false` |
| Allergen safety cannot be inferred from a report | Same as above; detail panel 8 states it explicitly |
| Permanently-closed needs evidence or multiple trusted signals | `closureReportHasSufficientSignal`; `requiresObservationDate: true` |
| One user cannot spam the same report | `evaluateRateLimit` + `rateLimitKey` (backend), local dedup in `LocalPlaceCorrectionRepository` |
| The same report deduplicates | `proposalHash` / `dedupKeyFor` / `findOpenDuplicate` |
| Reports cannot delete source history | Audit is append-only (`create()` only); duplicate marking keeps both records |
| Trusted decisions require server-side actor identity | Decisions carry `actorRole`; browser repository is mock-only and writes nothing |
| Browser admin must not write trusted collections | Control Center imports zero Firebase modules in this module (`verify-place-corrections` check 30) |
| No automatic publication | No `published` status exists in the lifecycle; no publish permission exists in the module |
| No deployment | Nothing added to `functions/src/index.ts`; no `firebase deploy` run |

## 3. Backend domain — `functions/src/domain/places/corrections/`

Pure TypeScript, injected clock, no side effects. Not exported from
`functions/src/index.ts`, so production is untouched.

| File | Responsibility |
| --- | --- |
| `correctionTypes.ts` | 14 submission types, 23 categories, 17 correctable fields, 12 evidence types, 12 statuses, 18 audit actions, client-forbidden field list |
| `correctionCategories.ts` | `REPORT_CATEGORY_RULES` — required fields, minimum evidence, severity, safety flag, `adminReviewMandatory: true`, `automaticActionForbidden: true` |
| `correctionStateMachine.ts` | Separate trusted / reporter / reopen transition tables; 9 review decisions; `decisionGrantsVerifiedSafety(): false` |
| `correctionDedup.ts` | Canonical proposal hash, dedup keys, open-duplicate lookup, rate limits |
| `correctionValidation.ts` | Submission, proposal, evidence, snapshot and category-requirement validation |
| `correctionPrivacy.ts` | Reporter-visible vs reviewer-visible projections, deterministic anonymization, forbidden-key walker |
| `correctionRepository.ts` | Interfaces + `StagingProposalReference` (`published: false`) |
| `inMemoryCorrectionRepository.ts` | Test store; clones at the boundary so callers cannot mutate stored snapshots |
| `firestoreCorrectionRepository.ts` | Emulator-only store using `create()` for immutability |

Tests (as recorded at Phase 1.11): **45 unit**, **37 emulator**, **70 rules**
(correction-domain subset). Phase 1.14A later added callable-logic and
evidence/observability coverage in this domain. The current global backend unit
baseline is **480/480**, while correction emulator and rules coverage remain
included in the global **44/44** and **147/147** suites.

## 4. Flutter — `lib/features/place_corrections/`

| File | Responsibility |
| --- | --- |
| `place_correction_flags.dart` | `placeCorrectionEnabled` — **default OFF**, `resetToSafeDefault()` |
| `correction_models.dart` | Enums, `kCategoryRules`, `ReportOriginalSnapshot`, `CorrectionDraft`, `ReporterSubmissionView` |
| `correction_validation.dart` | Client mirror of backend rules (early feedback only — the backend always revalidates) |
| `correction_snapshot.dart` | `captureSnapshot()` from the canonical detail view model + FNV-1a content hash |
| `correction_repository.dart` | Abstract boundary + `LocalPlaceCorrectionRepository` (mock, with dedup, latency and failure injection) |
| `correction_providers.dart` | The single swap point when a trusted callable is approved later |
| `report_entry_sheet.dart` | Entry button + 8 quick actions, all funnelling into the same validated flow |
| `correction_form_screen.dart` | Category, current value, proposed value, description, evidence, errors, submit, confirmation with tracking ID |
| `submission_history_screen.dart` | Reporter-only history: status text + icon, tracking ID, withdraw, more-evidence prompt |

Entry points (all flag-gated):

- Canonical Restaurant Detail — `detail-report-entry` (hidden for sample data)
- Legacy detail screen — opens the same sheet via `showReportEntrySheet`
- Profile → "My reports" tile → `/profile/place-reports`

Localization: `lib/app/localization/correction_strings.dart`, **88 keys × 4
languages** (ms / en / zh / ta), spread into `AppLocalizations`. Total key count
moved 1388 → 1476 at Phase 1.11, locked by `test/typography_qa_test.dart`. The
current global l10n gate is **1486** (Phase 1.14A added callable error keys).

Tests: `test/place_corrections_test.dart` — **41 tests** covering flag ON/OFF,
sample suppression, current value (including unknown-stays-unknown), proposal
preview, privacy notice, safety notice, evidence gating, tracking ID, dedup,
loading / error / empty states, withdraw rules, 320 dp, text scale 1.6, Dark
mode, all four languages, semantic labels and snapshot hashing.

## 5. Control Center — `makanmana-control-center` (mock only)

Routes: `/place-data/corrections` and `/place-data/corrections/[submissionId]`
(SSG via `generateStaticParams`, both with `loading.tsx` and `error.tsx`).

The detail screen has 12 panels: summary, privacy-protected reporter, preserved
original submission, immutable snapshot, proposed change (unverified), category
rule, evidence with provenance, safety guard, duplicate & related, decision,
assignment, append-only audit.

Seven new permissions (spec name → Control Center identifier):

| Spec | Identifier |
| --- | --- |
| `reports.view` | `view_place_reports` |
| `reports.review` | `review_place_reports` |
| `reports.assign` | `assign_place_reports` |
| `reports.accept` | `accept_place_reports` |
| `reports.reject` | `reject_place_reports` |
| `reports.safety.escalate` | `escalate_place_report_safety` |
| `reports.audit` | `view_place_report_audit` |

There is deliberately **no publish or rollback permission** in this module.

Role separation: analyst views only; safety reviewer escalates but cannot accept
or reject; data reviewer triages and rejects but cannot accept into staging;
publisher sees context only; auditor is read-only including the audit trail.

Verification: `npm run verify:place-corrections` — **31 checks**.
E2E: `tests/e2e/place-corrections.spec.ts` — 9 tests.
A11y: `tests/accessibility/place-corrections-a11y.spec.ts` — 4 Axe scans.

### Accessibility fix found while doing this

The shared `MockModeBanner` secondary line used `text-amber-800/80`, which fails
the Axe colour-contrast threshold in light mode. It was never caught because
`ADMIN_ROUTES` (the a11y suite's source) covers top-level modules only, and the
Place Data sub-routes were never scanned. Changed to `text-amber-900`; this
fixes every Place Data screen, not just this module.

## 6. What this phase deliberately does NOT do

- No production callable, no `functions/src/index.ts` export, no deploy.
- No legacy data migration.
- No canonical production read enabled.
- No correction is published.
- No Control Center connection to Firebase production.
- Phase 1.12 is not started.

## 7. Rollback

Set `PlaceCorrectionFlags.placeCorrectionEnabled = false` (the default). Every
entry point disappears and the legacy layout is byte-identical — both paths are
covered by tests. The backend domain and the Control Center module are inert
until a later controlled phase wires them in.

---

## Phase 1.14C-R + 1.14D closeout (PARTIAL PASS)
Repeat zero-write dry-run: SAFE 25 / HELD 600 / CONFLICT 1, two-run checksum identical, zero writes. Locked 25-SAFE batch executed via the APPROVED emulator-only executor (25 migrated, idempotent, marker=emulator_complete, rollback proven); production canonical collections stayed 0. Canonical migration to production is impossible with approved tooling (emulator-only by Phase 1.12 design) and forbidden to rebuild here. Trusted callable is deploy-ready but NOT deployed (owner chose PARTIAL PASS; needs dedicated-SA wiring + IAM actAs grant). Production stays legacyOnly, all flags OFF, App Check enforcement OFF, no restore, no Play upload. See MAKANMANA_PART1_FINAL_CLOSEOUT.md.

---

## SUPERSEDED by Phase 1.14E (production enablement)
The emulator-only limitation is resolved: a production-safe canonical executor + read adapter were built and the first 25-SAFE cohort was migrated to REAL production canonical storage (place_registry/publications/heads/aliases + batch checkpoint), verified and idempotent. submitPlaceCorrection is deployed with the dedicated runtime SA (minimal actAs IAM). Rules unchanged (server-only). Public/global stays legacyOnly; global completion false; 601 unmigrated. Status PARTIAL PASS (live device/authenticated-cohort QA env-limited). See MAKANMANA_PART1_PHASE_1_14E_PRODUCTION_ENABLEMENT.md + MAKANMANA_PART1_FINAL_PRODUCTION_CLOSEOUT.md.

---

## Phase 1.14F — live verification (PARTIAL PASS)
Live: owner custom claims verified in production (admin/owner + migration/publish/rollback perms); submitPlaceCorrection unauthenticated → 401 UNAUTHENTICATED; shadow comparison 25/25 (identity/coord/honest/noFab/alias, 0 dup/mismatch); observability 0 ERROR logs, App Check monitoring verification passed; emergency fallback → legacyOnly immediate (non-destructive); regression backend 555/44/147 + Flutter 668 + APK. Canonical stays exactly 25, globalCompletion=false, public legacyOnly. ENV/PERMISSION-LIMITED (not code gaps): authenticated live smoke needs an owner-approved tokenCreator IAM grant (blocked by safety classifier, not bypassed; no SA key) OR real-device sign-in; physical-device UI QA needs a device. Status PARTIAL PASS per directive clause. See MAKANMANA_PART1_PHASE_1_14F_LIVE_VERIFICATION.md.

---

## Phase 1.14F-R — real-device authenticated closeout (PARTIAL PASS; on-device steps await owner)
Server-side re-verified by agent: callable ACTIVE (dedicated SA), unauth 401 live, canonical 25/25/25/25/1 unchanged, shadow 25/25 (0 dup/mismatch), owner claims verified live, observability 0 ERROR (App Check monitoring passes), public isolation + emergency fallback unit-tested, regression 555/44/147 + 668 + APK. Parts A/B/D/E/F/G/H/I are HUMAN-MANUAL device steps (normal in-app Firebase Auth; safety rules forbid tokenCreator/SA-key/SA-token-mint) and cannot be run by a headless agent — a runbook is provided in MAKANMANA_PART1_PHASE_1_14FR_DEVICE_CLOSEOUT.md. Canonical stays 25, globalCompletion=false, public legacyOnly, App Check OFF. FINAL PASS gate = owner on-device session.
