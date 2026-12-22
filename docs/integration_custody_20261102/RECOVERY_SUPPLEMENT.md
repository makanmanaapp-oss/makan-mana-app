# Recovery completeness correction

Step 1 verified every included byte, not every original Git path. The recovery exporter accidentally treated `functions/src/domain/places/coverage/` as build coverage and omitted all 26 source/test files. It also excluded the explicit `dummyPlaces.ts` test fixture. This caused three missing production imports and two missing test imports during the first real build.

Restored these 27 files from accessible common ancestor `413878937406aed44c1bc75331dc84aa634531da`, with independent Git blob verification. The original Android commit is unavailable on the connected remote. These are documented source supplements, not a claim that their bytes match the inaccessible Android commit. No existing snapshot file was overwritten by this recovery supplement. The dummy fixture is used by truthfulness/QA tests, and does not re-enable fake production recommendations.

The remaining recovery-excluded tests and credentials/configuration are not silently declared recovered. See the original recovery EXCLUDED_FILES.csv. Do not use this reconstructed Git root to force-push or replace original history.

A relative Dart import audit additionally found missing `lib/core/data/makanmana_user_context_repository.dart` and `lib/core/qa/qa_isolation_bootstrap.dart`. Both were restored from the same common ancestor and have identical blobs at the PR reference base. The first contains repository code, not user records. The second contains only an explicitly non-production demo emulator API-key fixture, not a live credential. Original `firebase_options.dart` remains intentionally excluded. Total supplemented files: 29.
