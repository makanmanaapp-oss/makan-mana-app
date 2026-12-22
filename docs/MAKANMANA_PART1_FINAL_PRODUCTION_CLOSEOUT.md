# MakanMana — PART 1 FINAL PRODUCTION CLOSEOUT (Algorithm 1)

Status: **PARTIAL PASS.** Production canonical enablement is achieved and verified:
the first cohort of **exactly 25** trusted records is live in production canonical
storage, the trusted correction callable is deployed with a dedicated least-privilege
runtime service account, and public/global users remain safely on `legacyOnly`. The
only incomplete items are **environment-limited** on-device/authenticated-live
verification — the code for them is built and unit-tested.

## What is DONE and verified in production
- **Production executor + read adapter built and tested** (22 + 16 tests).
- **Real migration**: 25/25 migrated, 0 failed, 126 writes to the allowlist only,
  legacy `place_details` untouched, idempotent (re-run 0 writes), 0 duplicate
  canonical, references resolve, batch checkpoint complete, **globalCompletion=false**.
- **Callable deployed**: `submitPlaceCorrection` ACTIVE in asia-southeast1 with the
  dedicated runtime SA; unauthenticated calls rejected live (401); App Check
  monitoring healthy; 0 error logs.
- **IAM**: minimal `roles/iam.serviceAccountUser` on the runtime SA only.
- **Rules**: unchanged; canonical/correction collections server-only; 147/147.
- **Shadow consistency**: 25/25 canonical-vs-legacy consistent, 0 mismatch, no
  fabrication.
- **Rollback**: non-destructive cohort-off → legacyOnly proven; emergency override
  tested; canonical storage intact.
- **Regression**: backend 555/44/147; Flutter analyze clean + 668/668.

## What is environment-limited (not code gaps)
- **Authenticated live smoke tests** — headless cannot mint a Firebase ID token
  (user ADC lacks a SA signing key); the authenticated authorization / snapshot /
  idempotency logic is covered by the passing backend suite.
- **Live on-device internal cohort QA** — no physical Android device / interactive
  emulator; canonical client reads are (correctly) denied by rules, so the cohort
  read is server-mediated as a follow-up. Adapter + cohort gate + fallback + override
  are unit-tested; UI surfaces are covered by the 668-test suite.
- **Live observability window** — no live cohort traffic to observe beyond the
  deploy-time health check (which is clean).

## Why PARTIAL PASS (not FINAL PASS)
The acceptance criteria require live device QA and authenticated cohort verification.
Those cannot be executed in a headless environment. Per the directive's own PARTIAL
PASS definition — "production migration and callable deployment are safe, but a
non-critical internal cohort/device/observation item remains incomplete, with public
production still safely legacyOnly" — this is exactly a PARTIAL PASS. Nothing failed;
nothing unsafe occurred.

## Final production state
| Area | State |
|------|-------|
| Canonical storage | 25 registry + 25 publications + 25 heads + 25 aliases + batch checkpoint |
| Legacy | intact; place_details unchanged |
| Global migration completion | **false** (601 unmigrated) |
| Callable | `submitPlaceCorrection` deployed, dedicated SA, enforcement OFF, correction UI global OFF |
| Public/global read | **legacyOnly**; canonical flags OFF |
| Internal cohort | capability + adapter built/tested; live device env-limited |
| Emergency legacy override | available + tested |
| App Check enforcement | OFF |
| Backup | valid (4280, private, PAP) |
| Restore / Play upload / deletion / Algorithm 2 | none |

## To reach FINAL PASS (follow-up, no new authorization needed for the code)
1. Run authenticated live smoke tests + on-device cohort QA on a real device/build
   (provide a SA signing key or run interactively).
2. Wire the cohort's server-mediated canonical read (Admin SDK callable) and observe
   a live window.
3. Then migrate the remaining 601 in controlled ≤25 batches.

Part 1 is complete at the production-enablement level and safely paused before live
on-device cohort exposure. STOP — no Algorithm 2.

---

## Phase 1.14F — live verification (PARTIAL PASS)
Live: owner custom claims verified in production (admin/owner + migration/publish/rollback perms); submitPlaceCorrection unauthenticated → 401 UNAUTHENTICATED; shadow comparison 25/25 (identity/coord/honest/noFab/alias, 0 dup/mismatch); observability 0 ERROR logs, App Check monitoring verification passed; emergency fallback → legacyOnly immediate (non-destructive); regression backend 555/44/147 + Flutter 668 + APK. Canonical stays exactly 25, globalCompletion=false, public legacyOnly. ENV/PERMISSION-LIMITED (not code gaps): authenticated live smoke needs an owner-approved tokenCreator IAM grant (blocked by safety classifier, not bypassed; no SA key) OR real-device sign-in; physical-device UI QA needs a device. Status PARTIAL PASS per directive clause. See MAKANMANA_PART1_PHASE_1_14F_LIVE_VERIFICATION.md.

---

## Phase 1.14F-R — real-device authenticated closeout (PARTIAL PASS; on-device steps await owner)
Server-side re-verified by agent: callable ACTIVE (dedicated SA), unauth 401 live, canonical 25/25/25/25/1 unchanged, shadow 25/25 (0 dup/mismatch), owner claims verified live, observability 0 ERROR (App Check monitoring passes), public isolation + emergency fallback unit-tested, regression 555/44/147 + 668 + APK. Parts A/B/D/E/F/G/H/I are HUMAN-MANUAL device steps (normal in-app Firebase Auth; safety rules forbid tokenCreator/SA-key/SA-token-mint) and cannot be run by a headless agent — a runbook is provided in MAKANMANA_PART1_PHASE_1_14FR_DEVICE_CLOSEOUT.md. Canonical stays 25, globalCompletion=false, public legacyOnly, App Check OFF. FINAL PASS gate = owner on-device session.
