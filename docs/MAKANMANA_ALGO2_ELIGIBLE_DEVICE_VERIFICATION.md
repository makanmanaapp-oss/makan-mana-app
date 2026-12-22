# MAKANMANA — Algorithm 2 Eligible-Account Device Verification (Beta Pro)

**Tarikh:** 2026-08-06 (MYT ~14:35–14:44) · **Peranti:** SM-A055F (R93W904ASMH), Android 14
**Pakej:** com.makanmana.apps · **Build:** debug 0.1.6+7 · **Projek:** makanmana-c59f3 · **Region:** asia-southeast1
**Akaun:** beta Pro mYGira…JAC3 · **App Check:** enforcement OFF (tidak disentuh)

> Bukti peranti sebenar + log backend + kod. **TIADA deploy, TIADA perubahan kod** dilakukan.
> Defek sebenar TERBUKTI → fix minimal dicadangkan (menunggu kebenaran owner).

---

## Ringkasan eksekutif

Akaun eligible disahkan (Pro, Spin ∞, `algorithm2LiveEligible=true`, mode=beta_allowlist,
cohortId=4e5a9f33bd). `getSuggestions` **memang** jalankan Algorithm 2 (`algo2_scoring_v1`).
**TETAPI Reject/Next authoritative GAGAL untuk akaun beta:** callable `nextSuggestion`
memulangkan **`responseSource=legacy_local`** → klien jatuh ke fallback tempatan → kerana kolam
spin guna laluan reuse-awal (candidates=0), fallback tempatan mengambil dari **dummy service** →
**tempat DUMMY dipaparkan** selepas Reject (cth. "Nasi Lemak Bonda, Jalan Merah 3, Taman Sentosa").

**Punca (defek sebenar):** `nextSuggestion` mengehadkan kelayakan pada **`canonicalCohortEligible`
(owner-sahaja, `isTrustedOwner`)**, BUKAN `algorithm2LiveEligible` (rollout: owner + **beta** +
percentage) yang digunakan `getSuggestions`. Jadi akaun **beta** dapat spin Algorithm 2 tetapi
Reject-nya ditolak → legasi. Terbukti **berulang 2/2 sesi**. **FINAL_STATUS = FAILED_ALGO2_DEVICE_REGRESSION.**

---

## Langkah 1 — Pengesahan akaun (LULUS)

| Medan | Nilai | Bukti |
|---|---|---|
| plan tier | **Pro** | Home "Spin ∞"; getSuggestions plan |
| Spin unlimited | **true** | pil "Spin ∞" |
| algorithm2LiveEligible | **true** | `getSuggestions.rollout enabled=True` |
| resolved rollout mode | **beta_allowlist** (eligible) | log backend |
| cohortId | **4e5a9f33bd** ✓ (jangka) | log backend |
| scoringVersion | **algo2_scoring_v1** ✓ | `getSuggestions.unifiedScoring` (preview 06:35Z) |

## Langkah 2–4 — Dua sesi Spin + Reject (peranti)

### Sesi 1 (06:37Z)
```
MM-LOC spin: src=device_gps 3.22/101.47
MM-A2 spin.remote: contextHash=SET(24) candidates=0 source=google_places
```
| Kad | Tempat | placeId (masked) | Nota |
|---|---|---|---|
| Card 1 | Saddam Nasi Kandar (64%) | `ChIJv5F6…EbU` | REAL algo2 (skor unified; "Allergy incomplete", "Hours not verified") |
| Reject too_far → Card 2 | **Nasi Lemak Bonda** "Jalan Merah 3, Taman Sentosa" | (dummy id) | **DUMMY/offline place** — bukan alternatif algo2 sebenar |
```
MM-A2 reject: isSpin=true contextHash=SET(24) reason=too_far place=ChIJv5F6…EbU
MM-A2 reject.server: responseSource=legacy_local providerQueryCount=null rankingExecuted=null
                     alternativesRemaining=null poolExhausted=null nextPlace=null
MM-A2 reject: FALLBACK TEMPATAN (spinController.reject)
```

### Sesi 2 (06:43Z) — REPRODUKSI
```
MM-A2 spin.remote: contextHash=SET(24) candidates=0 source=google_places
```
| Kad | Tempat | placeId (masked) | Nota |
|---|---|---|---|
| Card 1 | Nasi Kandar Pelita (63%) | `ChIJ-ZWQ…B-3w` | REAL algo2 (primary BERBEZA dari sesi 1 → variety primary ADA) |
| Reject too_expensive | → `legacy_local` → FALLBACK TEMPATAN | — | sama seperti sesi 1 |
```
MM-A2 reject.server: responseSource=legacy_local … nextPlace=null
MM-A2 reject: FALLBACK TEMPATAN
```

## Langkah 5 — Log backend (masa tepat)

```
06:35:46Z [getsuggestions]  rollout mode=beta_allowlist enabled=True cohortId=4e5a9f33bd
06:35:46Z [getsuggestions]  unifiedScoring scoringVersion=algo2_scoring_v1        (preview Home)
06:37:03Z [getsuggestions]  rollout mode=beta_allowlist enabled=True cohortId=4e5a9f33bd   (Sesi1 spin — TIADA unifiedScoring → laluan reuse-awal algo2_session_alternative, candidates=0)
06:38:14Z [nextsuggestion]  "Callable request verification passed"  — TIADA nextSuggestion.authoritative  (→ legacy_local return di line 49)
06:43:xx  (Sesi2 — corak sama)
```
- `getSuggestions.unifiedScoring`: **YA** (eligible, preview) — Algorithm 2 aktif untuk spin/preview.
- Expanded pool / eligible resolution: **YA** untuk getSuggestions.
- **`nextSuggestion.authoritative`: TIDAK PERNAH dilog** → nextSuggestion pulang `legacy_local`.
- **Legacy fallback: YA** (reject). **Dummy fallback: YA** (Card 2 sesi 1 = dummy).

## Punca terbukti (kod)

- Klien Reject → `nextSuggestion` (bukan getSuggestions). [nextSuggestion.ts:47-50] memulangkan
  `{actionAccepted:false, responseSource:"legacy_local", nextPlace:null}` bila
  `algorithm2FlagActive("alternativeReuse", cohort.canonicalCohortEligible)` = false.
- `canonicalCohortEligible` = `isTrustedOwner(ctx, {ownerAllowlist: ADMIN_UIDS})`
  ([canonicalReadResolver.ts:38], [trustedAuthorizationPolicy.ts:37-42]) = **owner claim / ADMIN_UIDS SAHAJA**.
  **Beta_allowlist TIDAK termasuk.**
- Sebaliknya `getSuggestions` guna `algorithm2LiveEligible(resolveRolloutForRequest(...))`
  (owner + **beta** + percentage). → **Ketaksepadanan kelayakan**: spin=algo2, reject=legasi.
- Kesan: kolam spin guna reuse-awal (candidates=0) → fallback `spinController.reject` →
  `_remoteCandidates.length<=1` → `dummySuggestionService.nearby()` → **tempat DUMMY**.
- Klasifikasi: **ROLLOUT_RESOLVER_MISMATCH** (nextSuggestion owner-only) → **FALLBACK_TO_DUMMY_OR_LEGACY**.
- Nota sejarah: "authoritative Reject PROVEN" (Phase 2.2D) kemungkinan diuji dgn akaun **owner**
  (lulus isTrustedOwner); senyap gagal untuk **beta** — sebab itu tak tertangkap.

## Fix minimal DICADANGKAN (BELUM dilaksana — menunggu kebenaran)

Dalam `functions/src/callable/nextSuggestion.ts`, selaraskan kelayakan dengan `getSuggestions`:
gunakan `resolveRolloutForRequest(uid, token)` → `algorithm2LiveEligible(rollout)` untuk gate
`alternativeReuse` (dan flags `rejectMemory`/`sessionRotation`) — GANTI `canonicalCohortEligible`.

- Tidak memberi algo2 kepada sesiapa yang **belum** eligible di getSuggestions (awam 0% tetap
  `legacy_local`). Bukan perubahan polisi rollout/scoring/entitlement/kuota/App Check.
- Perlu: perubahan kod + ujian unit (beta → authoritative, bukan legacy_local) + build functions
  + **deploy (kebenaran owner)** + ulang verify peranti.

> **TIDAK dilaksana dalam pusingan ini** kerana arahan atas: "Do not change code, rollout,
> entitlement, quota or App Check", dan deploy fungsi produksi = tindakan luaran/sukar-balik.
> Menunggu kebenaran eksplisit owner untuk apply + deploy + re-verify.

---

## Laporan akhir

```
PLAN_TIER=Pro
SPIN_UNLIMITED=true
ALGORITHM2_LIVE_ELIGIBLE=true
COHORT_ID=4e5a9f33bd
RESOLVED_MODE=beta_allowlist (eligible)
CONTEXT_HASH_PRESENT=true (SET length 24)
SCORING_VERSION=algo2_scoring_v1 (getSuggestions/unifiedScoring; spin used algo2_session_alternative reuse)
SESSION_1_UNIQUE_CARDS=1 real (Saddam) then DUMMY fallback (Nasi Lemak Bonda) after Reject
SESSION_2_UNIQUE_CARDS=1 real (Nasi Kandar Pelita, differs from S1) then legacy_local fallback after Reject
REJECT_AUTHORITATIVE=false (nextSuggestion returned legacy_local; nextSuggestion.authoritative never logged) — 2/2 sessions
NEARBY_SEARCH_DURING_ALTERNATIVES=false (reject fell to local, no searchNearby)
SUPPRESSION_SENT=true (client sent placeId+reason to nextSuggestion)
SUPPRESSION_APPLIED=false (server returned legacy_local BEFORE writing reject-memory/session suppression)
LEGACY_FALLBACK=true (reject path) + DUMMY_FALLBACK=true (Card 2 session 1)
DEVICE_QA=FAILED (authoritative Reject broken for beta; dummy place shown post-Reject)
ROOT_CAUSE=ROLLOUT_RESOLVER_MISMATCH (nextSuggestion uses owner-only canonicalCohortEligible, not rollout algorithm2LiveEligible) -> FALLBACK_TO_DUMMY_OR_LEGACY
FIX_IMPLEMENTED=none (defect proven; minimal fix proposed; NOT applied/deployed — awaiting owner authorization)
FINAL_STATUS=FAILED_ALGO2_DEVICE_REGRESSION
```

Keadaan selamat: App Check OFF; getsuggestions-00031-cip; live%/shadow%=0; beta 2; tiada deploy /
tiada perubahan kod/rollout/entitlement/kuota/scoring/AI-Brain/Fit/App Check; kuota Spin tidak di-reset.
