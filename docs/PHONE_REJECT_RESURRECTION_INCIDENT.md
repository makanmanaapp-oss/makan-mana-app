# MAKANMANA — REAL PHONE REJECT RESURRECTION INCIDENT

FINAL_STATUS = **FINAL_PASS** (resolved on physical SM-A055F — see "RESOLUTION" at bottom)

> The BLOCKED_DEVICE section below is the earlier (locked-device) forensic pass.
> The phone was later unlocked; the live UI trace was completed and the root
> cause proven + fixed + retested on the device. Jump to **RESOLUTION**.

---

## (earlier pass, device was locked)
FINAL_STATUS(then) = BLOCKED_DEVICE

The mandatory live Android-UI reject trace could NOT be completed: the physical
SM-A055F is **locked** and I have no unlock credential. No speculative fix was
implemented or deployed (per the incident rules: trace via the real UI first,
do not guess, do not deploy speculative fixes). What follows is the evidence
gathered WITHOUT the UI, the leading (UNCONFIRMED) hypothesis, and the exact
steps to finish the trace once the phone is unlocked.

Device lock proof: `isKeyguardShowing=true`, `deviceLocked=1`,
`mDreamingLockscreen=true`, `mScreenLocked=true` (user "Muhammad Idris Farhan").
Every dismiss attempt (HOME/BACK/statusbar collapse/dismiss-keyguard/swipe) left
`mCurrentFocus=NotificationShade`. Screencaps of the app returned black (locked).

---

## WHY THE PREVIOUS FINAL_PASS WAS INVALID (important)

The prior QA drove the **deployed callables directly** with a valid `contextHash`
(`nextSuggestion(action:reject, contextHash, placeId)`). That proves the BACKEND
persists + suppresses rejects correctly — and it does. But it **structurally
cannot** catch a client-side failure where the reject never REACHES
`nextSuggestion`. The reject dispatch is gated in the client:

`lib/features/suggestions/suggestion_action_controller.dart:348`
```dart
if (s.isSpin && s.contextHash != null) {
  ... nextSuggestion(action:'reject', contextHash: s.contextHash!, placeId: place.placeId ...)
} else {
  ... // LOCAL fallback only — reject is NOT persisted server-side
}
```
If `isSpin==false` (card came from a non-Spin origin, e.g. Home "AI Pick"
preview) OR `contextHash==null` (spin returned no contextHash — not eligible at
that moment / local fallback / getSuggestions failed), the reject is handled
**locally only** and never written to `place_reject_memory`. The next Spin then
re-ranks from a fresh provider pool and A can return. This is exactly the class
of bug the owner reproduced, and exactly what callable QA masks. Hence the
incident's rule against callable-script substitute evidence is correct.

---

## EVIDENCE GATHERED (no UI required — backend + Firestore, phone account)

Phone account (from device Firebase Auth store): UID `eF5G…3Rf2`.

```
SERVER_PLAN            = pro (planSource=coupon)
ALLOWLIST              = algorithm_rollout_members/eF5G…3Rf2 enabled=true cohort=beta_live
                         → resolver SHOULD return beta_allowlist (Algo2 LIVE)
cohortId (salt="")     = a08e48657a   (deployed env has ONLY ALGO2_FLAGS=all → salt="")
place_reject_memory    = 0 documents   ← REJECT NEVER PERSISTED for this account
algo2_sessions         = 0 documents   ← no active/there-was-no Algo2 session state
suggestion_sessions    = 0 documents   ← no completed spin-mode session ever recorded
getSuggestions.rollout logs for cohort a08e48657a, last 24h = NONE
events(userId=eF5G…)   = app_open, home_view, MANY suggestion_preview_shown
                         (candidateCount=5), one spin_started, suggestion_viewed
```

Interpretation of the funnel ordering in `getSuggestions`:
- `spin_started` is logged (line ~146) BEFORE `reserveSpin` + the paywall return
  (line ~161), which is BEFORE `getSuggestions.rollout` (line ~189). A spin that
  is paywalled logs `spin_started` but never logs `.rollout` and never creates a
  session — consistent with `suggestion_sessions=0` + no rollout logs.
- The heavy `suggestion_preview_shown` (Home AI Pick, mode=preview) events show
  the phone mostly renders PREVIEW cards. Preview cards have origin≠Spin →
  `isSpin=false` → a reject on them takes the LOCAL branch above (not persisted).

Client plan state (mechanism for the observed "Spin 7/3" gate):
- `userPlanProvider` (providers.dart:363-369) streams `users/{uid}.plan` but
  **defaults to `'free'` while the stream is loading** (line 366). During that
  window `spinControllerspin()` uses the FREE limit (3). `_startSpin` gates on
  `canSpin` client-side and shows the paywall when it thinks the quota is spent —
  even though the server treats the account as pro/unlimited. This routes the
  user toward preview cards / paywall rather than authoritative Spin cards.

---

## STEP-BY-STEP REPORT (template)

```
ACCOUNT_UID_MASKED       = eF5G…3Rf2
CLIENT_PLAN              = free (observed; userPlanProvider load-default + "Spin 7/3")
SERVER_PLAN              = pro (planSource=coupon)
PHONE_ALGO_MODE          = UNCONFIRMED via UI  (allowlist enabled ⇒ should be beta_allowlist;
                           but 0 rollout logs for cohort a08e48657a in 24h ⇒ phone's
                           getSuggestions is not reaching rollout resolution recently —
                           likely paywalled/preview/legacy-at-that-moment)
SCORING_VERSION          = UNCONFIRMED via UI  (backend returns algo2_scoring_v1 when called eligible)

REJECTED_PLACE_HASH      = BLOCKED (needs unlocked UI)
REJECT_CLIENT_ID         = BLOCKED
REJECT_CANONICAL_ID      = BLOCKED

REJECT_CALL_RECEIVED     = false  (no nextSuggestion.suppressionWritten for this account)
REJECT_MEMORY_WRITTEN    = false  (place_reject_memory = 0 docs)
SUPPRESSED_UNTIL         = n/a

R_IN_NEW_SPIN_RAW_POOL   = BLOCKED
R_REJECT_MEMORY_FOUND    = false (nothing persisted to find)
R_AFTER_SUPPRESSION      = BLOCKED
R_IN_RANKED_POOL         = BLOCKED
R_RETURNED_BY_BACKEND    = BLOCKED
R_RENDERED_BY_CLIENT     = (owner reproduced: A re-rendered)

BACKEND_PRIMARY_PLACE_HASH = BLOCKED
CLIENT_RENDERED_PLACE_HASH = BLOCKED

ROOT_CAUSE = UNCONFIRMED (device locked). LEADING HYPOTHESIS, ranked:
  1) CLIENT_REJECT_NOT_SENT — reject took the local branch (isSpin=false from a
     preview/AI-Pick card, or contextHash=null), so it was never persisted.
     Strongly supported by place_reject_memory=0.
  2) PLAN_GATE_ROUTES_WRONG_PATH — client transiently sees plan=free (stream
     load default) → spin gated to paywall → user interacts with preview cards
     whose rejects are not authoritative.
  (BACKEND suppression itself is proven CORRECT and is NOT the suspected cause.)

FILES_CHANGED     = NONE (no speculative fix; awaiting proven root cause)
FUNCTIONS_CHANGED = NONE
CLIENT_FILES_CHANGED = NONE

DEVICE_QA = BLOCKED_DEVICE (phone locked; keyguard showing; cannot unlock)
FINAL_STATUS = BLOCKED_DEVICE
```

Safety state unchanged: PUBLIC_LIVE_PERCENT=0, PUBLIC_SHADOW_PERCENT=0,
APP_CHECK_ENFORCEMENT=OFF. Backend revisions unchanged
(getsuggestions-00037-nis, nextsuggestion-00007-xit). The owner-approved beta
enablement for eF5G… remains in place.

---

## EXACT STEPS TO FINISH THE TRACE (when phone is UNLOCKED)

Prereq: unlock the SM-A055F and keep it awake/unlocked for ~3 min.

1. `adb logcat -c && adb logcat -v time flutter:V *:S > logcat.txt &`
2. Open app → Home. Tap the center **Spin** FAB.
   - If it shows the **paywall** ("spins used up"): the CLIENT PLAN GATE is
     firing → primary cause is the client seeing free. Capture the Home "Spin
     x/y" pill + confirm `userPlanProvider` value. (Then fix is client-side plan
     state, NOT ranking.)
   - If it shows a **place card A**: note A's name.
3. Press **Reject** on A. In `logcat.txt` read the line:
   `MM-A2 reject: isSpin=<?> contextHash=<NULL|SET(n)> reason=<?> place=<id>`
   - `isSpin=false` OR `contextHash=NULL` ⇒ CLIENT_REJECT_NOT_SENT confirmed
     (reject never dispatched to nextSuggestion). Root cause = client origin/
     contextHash. **This is the most likely outcome.**
   - `isSpin=true, contextHash=SET` ⇒ reject WAS dispatched; then check backend:
     `gcloud logging read 'jsonPayload.message="nextSuggestion.suppressionWritten"'`
     and Firestore `users/eF5G…/place_reject_memory/<A>` — if absent, the write
     failed (different classification).
4. Verify Firestore BEFORE next spin: `place_reject_memory/<A>` exists +
   `expiresAt>now`.
5. Spin again; capture the new getSuggestions.rollout (cohort a08e48657a) →
   `mode`, `enabled`, `scoringVersion`; check whether A is the primary and
   whether `excludedRejectMemoryCount>=1`.
6. Classify from the FIRST incorrect transition, then implement ONLY that fix
   (client reject-dispatch / origin / contextHash / plan-state — most likely a
   CLIENT change, given the backend suppression is already proven correct).

Do NOT change scoring, pool size, mood weights, or coverage. Do NOT deploy until
the UI trace names the exact failing transition.

---

# RESOLUTION — LIVE UI TRACE + FIX + RETEST (device unlocked)

## Live UI trace (real SM-A055F, real logged-in account)

Pre-fix spin + reject (captured from device logcat):
```
MM-A2 spin.remote:  contextHash=NULL candidates=4 source=google_places
MM-A2 reject:       isSpin=true contextHash=NULL reason=not_mood place=ChIJLw1wOO…
MM-A2 reject:       FALLBACK TEMPATAN (spinController.reject) — sesi legasi (contextHash null)
```
Backend, same instant (timestamp-correlated): `getSuggestions.rollout mode=legacy enabled=False`.

## The real account (decisive)

The phone's cached `profileJson` uid was **stale**: `eF5G…3Rf2`. The phone's
ACTUAL authenticated uid — proven by matching the spin's exact timestamp
(09:55:21Z) to the `daily_usage` doc updated at that second — is
**`bLGKMVwZ0OOMlQwGhPTBdZDRZ8i2`** (plan=pro, displayName "Sidana Rebulan",
matching the on-screen greeting "Good evening, Sidana"). The earlier owner-
approved enablement had been applied to the stale `eF5G…` uid, so the REAL
account was never eligible → legacy → `contextHash=NULL` → client reject fell to
the local branch and was never persisted (`place_reject_memory`=0).

## ROOT_CAUSE = CLIENT_CONTEXT_HASH_MISSING (underlying: wrong/stale account enabled)

Server returned `contextHash=NULL` because `bLGKM…` was not Algo2-eligible
(legacy). The client correctly (by design) only dispatches the authoritative
`nextSuggestion` reject when `isSpin && contextHash != null`
(suggestion_action_controller.dart:348); with a null contextHash it takes the
LOCAL fallback → reject not persisted → next Spin re-ranks a fresh pool → A
returns. Not a backend suppression bug (that path was already proven correct);
not a client dispatch-logic bug — the account was simply on the legacy path.

## MINIMAL FIX (no code, no deploy)

Enabled Algo2 for the **correct** account via the sanctioned beta mechanism:
`algorithm_rollout_members/bLGKMVwZ0OOMlQwGhPTBdZDRZ8i2 = {cohort:"beta_live", enabled:true}`.
No client change (no APK rebuild). No function deploy. Public rollout unchanged
(0/0). App Check unchanged (OFF). The reason-scoped reject-TTL + relaxation
reject-safety code fixed earlier were already deployed
(getsuggestions-00037-nis / nextsuggestion-00007-xit) and are exercised below.

## RETEST on the physical phone (post-fix)

```
Spin:   MM-A2 spin.remote: contextHash=SET(24) candidates=28 source=google_places
A =     "Richeese Factory Eco Grandeur" (ChIJ1zW_d6tbzD…)
Reject: MM-A2 reject: isSpin=true contextHash=SET(24) reason=not_mood place=ChIJ1zW_d6tbzD…
        MM-A2 reject.server: responseSource=session_alternative nextPlace=ChIJBSCdutR… alternativesRemaining=27
reject_memory: ChIJ1zW_d6tbzD reason=not_mood ttl=6.0h   ← WRITTEN (was 0)
New Spin: primary = McDonald's  (≠ A)                      ← A did NOT return
Reject B (ChIJBSCdutR, too_far) → authoritative → reject_memory ttl=24.0h
New Spin: primary = "Andra by Gula Cakery" (≠ A, ≠ B)      ← neither returned
```

## Required report

```
CLIENT_PLAN              = pro (Home shows "Spin ∞"; earlier "Spin 7/3" was the
                           userPlanProvider load-default 'free' before the stream resolved)
SERVER_PLAN              = pro
SUGGESTION_ORIGIN        = spin
IS_SPIN                  = true
CONTEXT_HASH             = NULL (pre-fix, legacy) → SET(24) (post-fix, beta_allowlist)
SUGGESTION_ID/SESSION    = present post-fix (session_alternative queue)
REJECT_PLACE_HASH        = ChIJ1zW_d6tbzD… (Richeese, A)
NEXTSUGGESTION_CALLED    = false (pre-fix) → TRUE (post-fix; MM-A2 reject.server)
REJECT_MEMORY_WRITTEN    = false (pre-fix) → TRUE (post-fix; 2 entries, reason-scoped TTL)
NEW_SPIN_REJECT_REPEAT   = false (McDonald's, then Andra — never Richeese/B)
ROOT_CAUSE               = CLIENT_CONTEXT_HASH_MISSING (real account bLGKM… was on
                           legacy → server returned contextHash=NULL → reject local-only.
                           Underlying: stale profileJson uid → wrong account enabled earlier.)

FILES_CHANGED       = none (code)
FUNCTIONS_CHANGED   = none (already-deployed 00037/00007 exercised)
CLIENT_FILES_CHANGED= none
DATA_CHANGE         = algorithm_rollout_members/bLGKM… enabled=true (reversible)

PUBLIC_LIVE_PERCENT=0 ; PUBLIC_SHADOW_PERCENT=0 ; APP_CHECK_ENFORCEMENT=OFF
DEVICE_QA = PASS on SM-A055F
FINAL_STATUS = FINAL_PASS
```

## Honest follow-ups (not blocking this reject fix)
- **Stale client profile uid**: the app cached `profileJson.uid=eF5G…` while the
  authenticated user is `bLGKM…`. Harmless to the reject fix but worth a client
  cleanup (clear/refresh cached profile on account change) to avoid future
  mis-targeting and possibly the "Sidana vs Superem" name drift.
- **Legacy reject-persistence**: any account still on the legacy path (public,
  since Algo2 is 0%) has client-local-only reject that does not survive a new
  Spin. If public launches on legacy, reject persistence must also exist there —
  a separate product decision, out of scope here.
- **Empty first spin** right after enabling was a stale early-reuse session;
  clearing it produced a full 28-candidate pool. Benign.
