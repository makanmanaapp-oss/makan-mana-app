# Phase 2.15A-D — scan_saves Rules Security

## The record
`users/{uid}/scan_saves/{actionId}` is the Calorie Scan idempotency lock. It is an **internal
server implementation detail** written only by the `saveScanMeal` callable via the Admin SDK
(which bypasses Firestore rules). No client ever needs to touch it.

## Rule
```
match /users/{uid} {
  ...
  match /scan_saves/{actionId} {
    allow read, write: if false;   // create/read/update/delete/list all denied
  }
}
```
This sits inside `users/{uid}` alongside `suggestions`, `meals`, `saved_posts` (which keep their
existing `isOwner(uid)` access). A catch-all `match /{document=**} { allow read, write: if false }`
already default-denies unmatched paths; the explicit rule makes the intent auditable and adds
defense-in-depth (parity with `algorithm_rollout_members`, `algo_configs`, etc.).

## Why deny even the UID owner
If a client could pre-create its **own** `scan_saves/{actionId}` with a fake `mealId`, the
transaction would see `lock.exists` and return an `idempotentReplay` pointing at a non-existent
meal — the user's real save would silently no-op (self-DoS). UID-scoped and self-affecting only
(no cross-user impact, no data leak), but denied outright to remove the foothold.

## Proven (rules-emulator, real firestore.rules)
`npm run test:rules:calorieScan` — 4/4 PASS:
1. unauthenticated client cannot read or write scan_saves
2. the UID owner cannot create / read / update / delete / **list** scan_saves
3. a different authenticated UID cannot access another user's scan_saves
4. existing `users/{uid}/meals` still works for its owner (and not for others) — no regression

The Admin SDK path (the callable) is unaffected by these rules — proven separately by the
idempotency emulator tests (4/4) which write through the same Firestore transaction.

## Deployed
Released to `cloud.firestore` on **2026-08-04T16:26Z** (compiled successfully). The deployed rules
are byte-identical to the emulator-tested `firestore.rules`.

## Rollback note
Keep this deny **even if the client is rolled back** — no old client needs direct scan_saves access.
