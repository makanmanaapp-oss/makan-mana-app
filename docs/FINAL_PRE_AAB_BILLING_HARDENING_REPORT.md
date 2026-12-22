# MAKANMANA FINAL PRE-AAB BILLING HARDENING REPORT

## Files audited

`docs/FINAL_PRE_AAB_REPORT.md`, `docs/PLAY_SUBSCRIPTIONS_OWNER_SETUP.md`,
`functions/src/callable/verifyGooglePlaySubscription.ts`, billing domain and
service files, `purchase_service.dart`, plan/entitlement code, Rules, and
existing billing tests.

## Files changed

Billing callable/service/domain/RTDN handler/tests, Flutter purchase service
and billing tests, dependency manifest/lockfile, owner guide, and this report.

## Current acknowledgement implementation before change

Verification was server-authoritative but Android client `completePurchase`
performed acknowledgement; no RTDN handler existed.

## Final acknowledgement architecture

Play verification, account/product/ownership checks, durable token binding and
entitlement write happen before server acknowledgement. Outcome is persisted.

## Backend acknowledgement endpoint/API used

`purchases.subscriptions.acknowledge` with existing Play service-account auth.

## acknowledgementState handling

Pending is acknowledged only for trusted entitled subscriptions. Acknowledged
is success without another call; all other cases are not acknowledged.

## Pending acknowledgement behaviour

Payment `PENDING` remains non-entitled and is never acknowledged. A failed
post-entitlement acknowledgement is stored as `pending_retry`.

## Already-acknowledged behaviour

No second request. After a timeout, a fresh Play read treats acknowledged as
successful.

## Renewal acknowledgement behaviour

Acknowledged renewals do not create acknowledgement requests.

## Acknowledgement failure behaviour

Valid persisted entitlement remains. Safe retry metadata and audit event are
written; RTDN throws so Pub/Sub retries.

## Client completePurchase final responsibility

Local Android queue completion only, after `localCompletionAllowed=true`; never
plan/entitlement mutation.

## RTDN function name

`handleGooglePlayRtdn`.

## RTDN Pub/Sub architecture

Pub/Sub base64 envelope → validation/dedup → `subscriptionsv2.get` → trusted
uid resolution → shared lifecycle mapper/entitlement workflow → safe audit.

## RTDN validation

Requires base64 JSON, outer/nested version `1.0`, exactly one notification,
supported integer subscription type, frozen package, and purchase token.

## Package validation

Only `com.makanmana.apps`; wrong package and malformed/unknown payloads are
ignored and audited before Play lookup or entitlement mutation.

## RTDN deduplication

`google_play_rtdn_messages/{sha256(messageId)}` is the completed-delivery
record. Duplicate delivery returns before Play/API/entitlement work and audits
`rtdn_duplicate`.

## User-resolution architecture

Only token hash, linked/expired token hash, or server-owned opaque-account link
can resolve uid. No user scans, emails, or client uid trust.

## tokenHash mapping

`subscription_verifications/{sha256(purchaseToken)}` is idempotency/ownership.

## linkedPurchaseToken handling

Hash-only trusted continuity; old record gets supersession marker; cross-account
links are rejected.

## unresolved-user behaviour

Audit `rtdn_unresolved_user`; do not grant, revoke, overwrite, or acknowledge.
Authenticated purchase/restore may reconcile later.

## Test notification behaviour

Connectivity audit/dedup only. No Play call, entitlement, plan, or lifecycle
change.

## ACTIVE lifecycle result

`active`, entitled.

## GRACE lifecycle result

`grace_period`, entitled.

## CANCELLED-active result

`cancelled_but_active`, entitled until expiry.

## ON_HOLD result

`on_hold`, not entitled from Play.

## PAUSED result

`paused`, not entitled from Play.

## EXPIRED result

`expired`, not entitled from Play.

## PENDING result

`pending`, not entitled and never acknowledged.

## Coupon/trial precedence

Inactive/expired Play never overwrites active coupon, Pro trial, or other
non-Google source; Play result is still audited.

## Subscription replacement safety

Linked-token continuity protects current ownership without new upgrade UX.

## Raw-token protection

Firestore, audit events, docs, and logs use hashes only; no raw token, secret,
OAuth/Firebase token, or payment data is written.

## Audit event architecture

`subscription_events` captures verification, acknowledgement success/failure,
RTDN received/processed/duplicate/test/ignored/unresolved and safe metadata.

## Structured logging safety

Only message hashes and result/reason codes are logged.

## Firestore rules result

Existing protected plan/subscription fields stay locked. New root metadata is
covered by the default catch-all deny.

## Backend acknowledgement tests

Deterministic tests cover valid pending acknowledgement policy, already
acknowledged renewal, pending payment, and invalid product refusal.

## RTDN tests

Deterministic tests cover valid base64 subscription input, malformed base64,
wrong package, test notification, unknown type, and lifecycle mapper states.

## Client regression tests

Token forwarding, no client plan write, pending/cancel/error semantics, restore,
manage subscription, opaque account binding, queue gating, coupon refresh, and
Rules guards are covered.

## Flutter analyze result

Exit 0. One pre-existing informational lint remains at
`test/location_consistency_test.dart:135`; it is unrelated and unmodified.

## Functions TypeScript result

PASS — `npm run build` exits 0.

## Full relevant test result

PASS — Functions unit suite: 819 passed; Rules emulator: 158 passed; Flutter
billing regression: 20 passed.

## Owner setup documentation updated?

YES. Guide separates implemented code, owner setup, and deploy targets.

## Exact owner actions still required

Create/activate frozen products/monthly plans, add license testers, authorize
Play API service account, configure secret/Pub/Sub/RTDN, deploy, then collect
Internal Testing purchase and RTDN evidence.

## Exact secrets required

`PLAY_SERVICE_ACCOUNT_JSON`.

## Exact Pub/Sub setup required

Topic `play-rtdn` (or `GOOGLE_PLAY_RTDN_TOPIC`), Google Play notifications
service account as Publisher, and topic registration in Play Console RTDN.

## Exact future deploy targets

`functions:verifyGooglePlaySubscription`, `functions:handleGooglePlayRtdn`,
and `firestore:rules`.

## Was anything deployed? MUST BE NO

NO.

## Was any AAB built? MUST BE NO

NO.

## Remaining implementation blockers

None for local implementation gate.

## Remaining owner-config blockers

Play products/base plans, license testers, API authorization/secret, Pub/Sub
topic/publisher permission/registration, deployment, and live Internal Testing.

## READY FOR OWNER PLAY CONFIG: YES/NO

YES.

## FINAL STATUS

**IMPLEMENTATION PASS / READY FOR OWNER PLAY CONFIG**

Not a public-release pass. Real Google Play Internal Testing evidence remains
mandatory before the Final AAB Release Gate.
