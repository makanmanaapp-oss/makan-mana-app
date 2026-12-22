# Phase 2.15A — Calorie Scan Save Idempotency Design

## Goal
Guarantee that saving a scanned meal is **exactly-once** on the server, independent of UI state,
so retries / double-taps / network re-sends never create a second meal, event, metric or report total.

## actionId
- Generated **once per scan result** on the client: `'${microsecondsSinceEpoch}_scan'`, stored as
  `CalorieScanResult.scanId`.
- **Reused** across retries of the same result (Save re-taps, re-sends). A new scan → new actionId.
- Passed to the server as `actionId`; scoped to the authenticated UID (never trusted from another user).

## Server lock (create-as-lock in a transaction)
Path: `users/{uid}/scan_saves/{actionId}`.

```
runTransaction:
  lock = get(users/{uid}/scan_saves/{actionId})
  if lock.exists: return { idempotentReplay, mealId: lock.mealId }   # loser / retry
  mealId = newMealId()
  create  meal_logs/{mealId}                       # the meal
  set     fitness_metrics/{uid}_{date} (+increments) # downstream totals
  create  users/{uid}/scan_saves/{actionId} {mealId} # the lock
  return { created, mealId }
```

- `create()` conflicts surface at commit; Firestore serializes conflicting transactions, so two
  concurrent same-actionId requests resolve to exactly one `created` and one `idempotentReplay`
  with the **same** mealId.
- The lock stores only idempotency metadata (`actionId`, `uid`, `mealId`, `calories`, `createdAt`)
  — **never image content**.

## UID isolation
The lock path embeds the caller's UID (`users/{uid}/…`). A different user with the same actionId
string writes to a different path → creates its own meal and can never read or replay another
user's lock/mealId.

## Event / quota / metric integrity (Part G)
- The `meal_logged` event is logged **only** when the transaction returns `created` → at most one
  event per actionId; retries do not re-log.
- `fitness_metrics` increments happen **inside** the transaction, once per actionId.
- Editing the estimate mutates only local state → **no event, no metric, no scan** until Save.
- There is no separate scan/save quota (Calorie Scan is Pro/unlimited); no quota is double-charged.

## Why not the old approach
`_logged` bool + `meal_logs.add()` (auto-ID) proved only UI de-dup: a bypassed button, a retry or a
re-send would create duplicates. Server create-lock is deterministic regardless of client state.

## Proof (tests)
- **In-memory model** (`idempotentSave.test.ts`, `node --test`): first-save-one-meal, retry-replay,
  metric-not-duplicated, concurrent-same-actionId→one, different-actionIds→separate, UID-scoping,
  null-macro-not-zero.
- **Firestore emulator** (`saveScanMeal.emulator.test.ts`, `npm run test:emulator:calorieScan`):
  the same guarantees against a real Firestore transaction — **4/4 passing**.

## Recommended companion hardening (pre-deploy, RECOMMENDED not blocking)
Add a `firestore.rules` deny for client writes to `users/{uid}/scan_saves/**` (the lock is
Admin-written). Without it, a client could pre-create its **own** lock and self-DoS its own save
(UID-scoped; cannot affect other users or leak data). Ship as a small, separately-tested rules pass.
