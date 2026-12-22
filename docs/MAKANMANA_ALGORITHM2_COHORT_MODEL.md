# Algorithm 2 — Cohort Model (Phase 2.5)

## Modes (only these)
1. `legacy` — public default; legacy recommendation flow.
2. `owner_internal` — owner/admin (claims admin/owner OR ADMIN_UIDS); Algorithm 2 + diagnostics.
3. `beta_allowlist` — server allow-list member (cohort=beta_live); Algorithm 2, no diagnostics.
4. `percentage_shadow` — shadow (legacy output + shadow compare); no user change.
5. `percentage_live` — deterministic bucket < livePercent (0 by default → none).
6. `emergency_legacy` — global emergency or invalid config; overrides all.

## Stable assignment
- `stableBucket(uid, salt) = sha256(uid|salt|bucket) → int → % 100`. Deterministic; same user → same bucket.
- `cohortId = sha256(uid|salt|cohort)[:10]` — anonymous stable id, **never the UID**.
- Assignment does not use device ID / advertising ID / email.
- Salt/version change is intentional (env). Logout/login does not reassign (uid stable).
- Assignment cannot change mid-session: the client sends the opaque `contextHash` (which is tied to the session); the decision is recomputed per request but for the same user+config the mode is stable.

## Permitted production state
owner_internal active; beta_allowlist empty unless explicitly approved; percentage_shadow allowed for approved test accounts; percentage_live 0%; emergency_legacy available.

## Owner override
Owner/admin (claims or ADMIN_UIDS) always resolves to owner_internal (unless emergency). Client cannot claim owner (claims are server-verified).
