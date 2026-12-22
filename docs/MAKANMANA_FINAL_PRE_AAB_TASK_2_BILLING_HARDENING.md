# MakanMana — Final Pre-AAB Task 2: Billing Backend Hardening

**Status:** Implementation complete; owner configuration, deployment, and live
Play QA remain pending. This task did **not** build an AAB, deploy Functions,
upload to Play Console, or change products, prices, package name, or Firebase
project.

## Audit record

| Item | Verified implementation |
|---|---|
| Callable path | `functions/src/callable/verifyGooglePlaySubscription.ts`, exported by `functions/src/index.ts` as `verifyGooglePlaySubscription` |
| Domain mapping | `functions/src/domain/billing/googlePlaySubscription.ts` → `mapSubscriptionToEntitlement()` and `entitlementToUserFields()` |
| Verification workflow | `functions/src/services/googlePlaySubscriptionService.ts` → `processGooglePlaySubscription()` |
| Google API client | `GoogleAuth` from `google-auth-library`, service-account secret `PLAY_SERVICE_ACCOUNT_JSON`, scope `https://www.googleapis.com/auth/androidpublisher`; verifies with `purchases.subscriptionsv2.get` |
| SubscriptionPurchaseV2 mapping | First allowlisted line item is mapped: ACTIVE → active, IN_GRACE_PERIOD → grace_period, CANCELED + future expiry → cancelled_but_active, ON_HOLD/PAUSED/PENDING/EXPIRED → not entitled; unknown states fail safe |
| Previous acknowledgement behaviour | `PurchaseService` called Android `completePurchase` after a verification attempt; on Android the installed `in_app_purchase_android` 0.5.1 maps that to `BillingClient.acknowledgePurchase` |
| Current acknowledgement behaviour | Backend calls `purchases.subscriptions.acknowledge` only after trusted entitlement/persistence and only for an entitled `ACKNOWLEDGEMENT_STATE_PENDING` token. Already acknowledged is success; pending payment is never acknowledged. |
| Verification record | `subscription_verifications/{sha256(purchaseToken)}`: uid, opaque account ID, product/lifecycle/expiry data, acknowledgement state/timestamps, linked-token hash and supersession hash. No raw purchase token is stored. |
| Audit record | `subscription_events/{autoId}`: uid where resolved, opaque account ID, product, token hash, entitlement/plan/status/reason, acknowledgement status, source, and RTDN message/notification metadata where applicable. No raw purchase token is stored. |
| `linkedPurchaseToken` | Hash-only. The old verification record receives `supersededByPurchaseTokenHash`; cross-account linkage is rejected. RTDN also uses a linked or expired token only to resolve the same durable owner. |
| Account association | Flutter passes `sha256("mm_obfuscated_account_v1:<uid>").substring(0, 32)` as `GooglePlayPurchaseParam.applicationUserName`. The backend derives the exact same value and requires `externalAccountIdentifiers.obfuscatedExternalAccountId` to match for callable verification. |

## Durable acknowledgement order

1. Verify the purchase through `purchases.subscriptionsv2.get`.
2. Validate allowed product, authoritative product match, lifecycle, opaque
   account association, token ownership, and linked-token ownership.
3. In a Firestore transaction, bind the token to its Firebase uid, update the
   authoritative entitlement, write the audit event, and mark acknowledgement
   `pending_retry` when it is required.
4. Invoke the server-side acknowledgement endpoint.
5. Store `acknowledged` plus timestamps on success, or persist
   `pending_retry`, attempt time, and a safe error code on failure.

Therefore Firestore cannot fail after Play is told the purchase was processed.
Retries are idempotent by purchase-token hash. If an acknowledgement response
times out, the backend reads the subscription again; an already-acknowledged
resource is treated as success.

An acknowledgement failure does not remove a valid entitlement or turn it into
a fake failed purchase. It remains visible in the verification record and, for
RTDN, causes Pub/Sub retry.

## Client versus server responsibility

**Server:** Google verification, uid/token ownership, entitlement writes,
Google acknowledgement, and RTDN lifecycle synchronisation.

**Client:** Google Play UI, forwarding the opaque purchase token, local
BillingClient queue completion, and UI refresh. `completePurchase` is invoked
only after the server returns `localCompletionAllowed=true`; it never writes a
plan and cannot turn a pending purchase into success.

## RTDN handler

`functions/src/triggers/handleGooglePlayRtdn.ts` exports
`handleGooglePlayRtdn`, an event-retry-enabled Functions v2 Pub/Sub handler.
It validates the Pub/Sub JSON and frozen package, deduplicates successful
messages in `google_play_rtdn_messages/{sha256(messageId)}`, fetches the
authoritative Play resource, resolves only a durable server-side account
binding, then reuses the exact entitlement/acknowledgement workflow. Ambiguous
or malformed messages are audited without entitlement or acknowledgement.

The default topic is `play-rtdn`; set `GOOGLE_PLAY_RTDN_TOPIC` in the Functions
deployment environment if the owner selects another topic. Deployment is an
owner-controlled future action.
