# MAKANMANA SOCIAL TIMESTAMP V2 REPORT

## Status

**Code verification: PASS.**

**Release status: BLOCKED** — the physical Android-device QA and authorized
production legacy inventory have not been run in this workspace. No production
data was read, migrated, or deployed.

## Root cause and repair

The previous social formatter had no complete social-age ladder: it stopped at
short units and did not reliably transition older posts to days, weeks, and
calendar dates. The repaired single formatter now makes 24 hours the hard end
of the hour bucket, so `37h` cannot be rendered.

`createdAt` is the authoritative publication field. New feed posts are written
with `FieldValue.serverTimestamp()` exactly once. `updatedAt` records document
changes, while `editedAt` records visible-content edits. Neither is considered
by timestamp resolution.

## Code paths audited

| Activity | Code path |
|---|---|
| Create post | `functions/src/callable/createFeedPost.ts` |
| Create repost | `functions/src/callable/repostFeedPost.ts` |
| Create review feed post | `functions/src/callable/submitReview.ts`, `functions/src/triggers/onReviewApproved.ts` |
| Parse / legacy fallback | `lib/features/social/social_time.dart` |
| Render post age and exact time | `lib/features/social/post_card.dart` |
| Render comment/reply age | `lib/features/social/comment_sheet.dart`, `lib/features/social/food_profile_screen.dart` |
| Like | `functions/src/callable/toggleLike.ts` |
| Edit/delete | `functions/src/callable/userContentControl.ts` |
| Comment aggregate | `functions/src/triggers/onCommentChanged.ts` |

## Behaviour

- `Sekarang` → minutes → `j`/hours → days → weeks → localized calendar date.
- 24–47 hours is `1 hari`; 48 hours is `2 hari`; 7 days is `1 minggu`; 28+
  days is a date. English, Mandarin, and Tamil use the same localization path.
- Tapping a post timestamp exposes the exact local publication date and time.
- A shared Riverpod clock refreshes active labels roughly once per minute; no
  `PostCard` owns a timer.
- Legacy `postedAt`, `publishedAt`, and `timestamp` are accepted only when
  `createdAt` is absent or malformed. `updatedAt`, `editedAt`, and the current
  time are never used as a publication-time fallback.

## Integrity and rules

Firestore client rules already deny all direct `feed_posts` creates and
updates. This is stronger than a client-update equality check: a user cannot
rewrite `createdAt` at all. Server callables were audited and now update only
`updatedAt`/`editedAt` after creation. No Firestore-rule change is required.

## Verification

- `flutter test test/social_timestamp_test.dart`: **10 passing**
- `flutter test test/feed_performance_test.dart`: **7 passing**
- targeted `flutter analyze`: **No issues found**
- `npm run build` in `functions`: **passing**

The timestamp tests cover the required minute/hour/day/week boundaries,
37h/52h/15d regressions, current-year and prior-year dates, null/malformed
legacy values, future clock skew, alternate legacy timestamps, and ordering.

## Deployment and remaining gates

**Deployment required: YES** — deploy the changed Cloud Functions. Firestore
rules do not need deployment for this hotfix.

Run the controlled production legacy inventory before migration; the remaining
`legacy_unknown_timestamp` count is currently **not measured**. Do not write a
timestamp for documents without a trusted historical source. Then run the
physical-device matrix (5 min, 15 h, 37 h, 3 d, 8 d, 16 d, 35 d, previous year),
including cold restart and like/comment non-reset checks.

---

# PRODUCTION CLOSEOUT REPORT — 14 August 2026

## 1–4. Deployed scope

Production project: `makanmana-c59f3` · region: `asia-southeast1`.

The following source files changed and the following exported Functions were
deployed, with no unrelated function or Firestore-rule deployment:

| Source file | Function(s) | Ready revision |
|---|---|---|
| `callable/createFeedPost.ts` | `createFeedPost` | `createfeedpost-00012-yir` |
| `callable/repostFeedPost.ts` | `repostFeedPost` | `repostfeedpost-00004-jib` |
| `callable/submitReview.ts` | `submitReview` | `submitreview-00007-nay` |
| `callable/toggleLike.ts` | `toggleLike` | `togglelike-00007-buz` |
| `callable/userContentControl.ts` | `editUserPost`, `deleteUserPost`, `editUserComment`, `deleteUserComment` | `edituserpost-00003-zuc`, `deleteuserpost-00003-rix`, `editusercomment-00003-keg`, `deleteusercomment-00003-wul` |
| `triggers/onCommentChanged.ts` | `onCommentChanged` | `oncommentchanged-00006-sog` |
| `triggers/onReviewApproved.ts` | `onReviewApproved` | `onreviewapproved-00008-hod` |

Deploy command:

```text
firebase deploy --only "functions:createFeedPost,functions:repostFeedPost,functions:submitReview,functions:toggleLike,functions:editUserPost,functions:deleteUserPost,functions:editUserComment,functions:deleteUserComment,functions:onCommentChanged,functions:onReviewApproved" --project makanmana-c59f3
```

Result: **success for all 10 targets**. Firestore rules deployment: **NO**.
Firebase reported one non-blocking maintenance warning that `firebase-functions`
is behind the latest version; no upgrade was made as part of this hotfix.

## 5–8. Read-only legacy inventory

| Measure | Count |
|---|---:|
| Total posts inspected | 56 |
| Valid `createdAt` | 56 |
| Trusted legacy fallback (`postedAt`/`publishedAt`/`timestamp`) | 0 |
| Malformed timestamp | 0 |
| `legacy_unknown_timestamp` | 0 |

The inventory read only timestamp fields. No production document was modified or
migrated.

## 9–24. Android QA

Device: Samsung SM-A055F · Android 14 · package `com.makanmana.apps` · build
`0.1.7+9` · debug APK installed successfully.

| Check | Result |
|---|---|
| Existing ~16-hour post | PASS — `16h` |
| Existing week/day-to-date transitions | PASS — observed `1 week`, `2 weeks`, `3 weeks`, then calendar dates |
| 5 min / exact 15h / 37h / exact 3d / exact 8d / previous-year matrix item | NOT AVAILABLE — no legitimate matching production post was present; no artificial historical post was created |
| 35-day calendar-date rule | PASS for an existing older post (calendar date shown); exact 35-day sample unavailable |
| `37h` visible anywhere in scanned feed | PASS — not observed |
| Like then unlike | PASS — `createdAt` stayed `2026-08-13T16:36:21.514Z`; only `updatedAt` and count changed |
| Add then delete comment | PASS — same `createdAt` remained identical; comment count returned to zero and no QA comment remained |
| Edit-caption non-reset | NOT RUN — selected legitimate post was not used for a caption edit; no unrelated content was modified |
| Cold restart | PASS — same post returned as `16h` after force-close/relaunch |
| Exact-date tap | PASS — showed local full publication time and returned to feed |
| Fast feed scroll / shared clock | PASS — repeated fast scrolling completed without app crash or timestamp reset |
| Production logs after deploy | PASS — zero ERROR entries for all ten deployed functions after `2026-08-14T08:34:00Z` |

## 25–26. Remaining issue and final status

**Remaining issue:** the production feed does not currently contain legitimate
posts matching every requested controlled age, especially 37 hours and a prior
year. The task explicitly prohibits fabricating those timestamps, so these rows
cannot be represented as completed physical-device observations.

**FINAL STATUS: BLOCKED** — deployment, inventory, available-device checks, and
non-reset regression passed; the full required real-device age matrix remains
incomplete until suitable legitimate posts exist or an owner-approved controlled
QA dataset is supplied.
