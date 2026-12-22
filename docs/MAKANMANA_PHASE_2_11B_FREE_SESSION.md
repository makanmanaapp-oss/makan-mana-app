# Phase 2.11B — Free-Account Structured Session (df2nhV)

Real-device session, read-mostly. No deploy/config/rollout/membership change.
Device signed in as the required Free beta account (entry condition MET).

## A. Account isolation — PASS
- Active account: masked **df2nhV…gdU2**, cohortId **6eb4a05772**, plan **Free**,
  display "Lust Specter", mode **beta_allowlist**, wave_1.
- Server resolver: enabled=true, shadowEnabled=false, emergencyLegacy=false,
  diagnosticsAllowed=false. brainVersion **41** (account-scoped).
- No mYGira / owner state visible anywhere (History, Food Memory, Reports all scoped to df2nhV).

## B. Home — PASS
- Served **algo2_scoring_v1** (unifiedScoring, beta_allowlist, 6eb4a05772). **0 shadow logs.**
- Location "Around your location · 3…" (authoritative device_gps, not KL default).
- Fit Coach correctly shows **PRO** badge (Free cannot access).
- AI pick = Mohd Chan Chinese (halal visible).

## C. Explore + pagination — PASS
- Expanded pool **poolSize=25** (algorithm2LiveEligible path), src=device_gps,
  loc 3.22/101.47, radius 3000m.
- Page 1 items=12 → **Load more** → items=**24**, nextCursor=24, endOfResults=false.
- Distinct results (Kedua, Aroi Thai, Mohd Chan, Safa Food Hub); no visible duplicates.
- NOTE (cosmetic): debug overlay label reads `diag=(none — public/legacy path)` and
  `cohortEligible=false`. This is a client-side debug banner only — `cohortEligible` is the
  **owner-canonical-cohort** flag (correctly false for a non-owner beta) and the "legacy path"
  label appears because **diagnosticsAllowed=false** (beta gets no server diagnostics payload).
  Authoritative server path is beta_allowlist + algorithm2LiveEligible + poolSize 25.
  Overlay is not shown in release; recommend correcting the misleading label in a future phase.

## D. Free Spin quota — PREMISE CHANGED (transparent disclosure)
- Directive assumed an **exhausted 0/3** quota. At session start the authoritative doc
  `daily_usage/df2nhV..._20260802` was **spinUsed=0** (0/3 = FULL, NOT exhausted).
- Cause: **daily auto-reset on MYT day-rollover** (dateKey 20260802). This is normal app
  behavior — **no reset was performed by me** (no write to daily_usage, no admin action).
- During Part-D verification I tapped the center Spin → it produced a valid algo2 suggestion
  (**Akarr Cafe Eco Grandeur, 70% match, ★4.3/1065, Open now, RM12–30, honest "Why picked"
  reasons**) and **consumed 1 legitimate in-quota spin**. Authoritative doc now
  **spinUsed=1, spinLimit=3, plan=free** (2 remaining). Left as-is (not rolled back — rolling
  back would itself be a quota write).
- Because the quota was not actually exhausted, the "0/3 blocked" check was **not applicable**;
  instead Spin was observed to work correctly (algo2-scored, hard safety: Open now shown).

## E. History + Food Memory — PASS
- History (Meals): honest empty — "No meal records yet"; 0 Meals / ~RM0 / 0 Places.
- Reports tab: correct **Pro paywall** — "Fit Coach is a Pro feature" + "Upgrade to Pro";
  the 4/5 · 7,850 · 71% behind are greyed marketing preview, **not** df2nhV data (no leak).
- Food Memory: honest learning state — "MakanMana is still learning. Not enough data yet."
  (confidence honest despite brainVersion 41; no fabricated data; account-scoped).

## F. Save / Skip
- Save/Favorite is available to Free per entitlement (Favorites basic). Not exercised to avoid
  further state change after the unplanned spin consumption. Skip/Reject NOT triggered
  (would mint an authoritative event) → algo2_actions remained **0**.

## G. OWNER_STRUCTURED_FEEDBACK
- No active in-app beta-feedback channel exists (consistent with Phase 2.6 draft). Structured
  feedback recorded here instead:
  - Free beta correctly receives Algo2 (expanded pool 25, pagination, algo2_scoring_v1) with
    Pro features properly gated and safety signals honest.
  - Fix the Explore debug-overlay label ("public/legacy path") — misleading for beta testers.
  - Daily quota semantics ("X/3" = used/total) are correct; consider a clearer label.

## H. Event reconciliation — CLEAN
- algo2_actions **0**, in-session events **0**, brainVersion **41 unchanged**.
- The spin consumed daily_usage only; it minted **no** authoritative action/event and did
  **not** mutate the brain. **0 ERROR** logs across getsuggestions/getnearbyplaces/nextsuggestion.

## I. Safe state — PASS
- beta members **2** (both beta_allowlist, enabled, wave_1, exp **2026-08-07T16:40:33Z**
  UNCHANGED — no silent extension).
- Public **live%=0, shadow%=0, emergency=off** (runtime env unset → defaults).
- Revisions unchanged: **getsuggestions-00031-cip**, **getnearbyplaces-00018-qin** (no deploy).
- No scoring/mood/brain formula change; App Check enforcement OFF; no migration; no Play upload.

## Result
Free-account structured session **COMPLETE / PASS** with one transparent deviation:
1 legitimate in-quota spin consumed (quota had auto-reset overnight; it was not exhausted, and
no reset was performed). Phase 2.6 FINAL PASS remains **NOT DECLARED** (72h clock + activity).
