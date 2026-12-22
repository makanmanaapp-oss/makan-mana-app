# Android integration baseline custody

Historical Step 1 record at `a4c8be6`. Statements below about no code or
dependency changes apply to that checkpoint only. For the subsequent source
supplements and 26-hour integration, see `RECOVERY_SUPPLEMENT.md` and
`../RECOMMENDATION_26H_QA.md`. The latest verification is
`../FLUTTER_ANDROID_VALIDATION.md`, with product scope in `../UPGRADE_STATUS.md`.

Prepared 2 November 2026. This branch imports 1,075 shareable tracked source files from the supplied recovery archive. SHA-256 values were checked against its payload manifest and Git index bytes.

The reported original commit is ceeee5cecb472f8ecdf40b6833b554d65d302edb, version 0.1.9+18. Original Git objects and parent history were not included. The imported baseline is a NEW root commit with its own SHA; this repository must not be presented as an original-history checkout of ceeee5c.

Original snapshot files are unchanged. This branch adds custody documentation only. No PR31 patch, dependencies, runtime code, SDK setup, app build, release or production operation was executed. Secret/config/signing exclusions from the recovery remain; this is not a turnkey credentialed build.

Keep Android and iOS histories separate. Future PR31 integration must reconcile its five known Android conflicts manually and preserve v18 restaurant/location/notification behavior. Live Play and deployed backend equivalence remain unverified.

Do not push this reconstructed root over the existing consumer branch. When original Git history becomes accessible, create an integration branch in that history and transfer reviewed code changes as patches or selective commits. Retain this import for evidence.
