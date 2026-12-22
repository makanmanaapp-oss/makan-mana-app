# Step 5: Control Center baseline integration

Step 5 adds full-baseline SQL verification to the Step 4 source checkpoint
`fe26f7d8cb4eb50657f3e8ef2c03ef92a5bc16da`. Runtime code and the publication overlay
remain unchanged. This checkpoint expands evidence, not the active product flow.

All 55 migration files were fetched from `makanmanaapp-oss/makanmana-control-center`
commit `d729f5e4c54d0362098cb1b2da680578034899f2`, the commit identified in the
November 2 source audit. Each file matches its original Git blob and byte count.
The files are stored under `own-data/test/baseline/` only, with a pinned manifest.
The old recovery ZIP contains only the older 27-migration Control Center snapshot;
it was not treated as the complete baseline for this test.

The complete baseline plus Step 4 overlay replays successfully with PGlite 0.5.14
and pgcrypto. Minimal compatibility tables/functions stand in for platform Auth
and Storage. The registry, merchant tables, constraints, triggers and RPC bodies
come from the original migrations and are not stubbed. Broad browser table grants
are deliberately configured so the tests exercise RLS and explicit revocations.

Verified using synthetic records:

- Existing registry-save RPC creates a real audit entry and immutable version.
- Account registration and pending claim create no active membership.
- Admin approval creates membership for the existing registry ID, with no second
  canonical outlet and no automatic new publication.
- Actual merchant submit/review/apply updates master. The old approved public
  snapshot stays visible until a separately reviewed publication is requested.
- The earlier publication SHA-256 fails after that master edit.
- Archiving through the original registry-save RPC immediately hides the public
  snapshot while preserving the registry version history.
- Consumer roles cannot execute merchant writes. Private master rows remain
  invisible under RLS even when table SELECT privileges are present.
- New projection tables retain RLS and the new public functions remain invokers.
  Private schema usage and publication execution remain denied to consumer roles.

The complete isolated suite contains 40 tests, zero failures and zero skips on
Node 22.23.4. Machine-readable results and test-input hashes are recorded in
OWN_DATA_STEP5_VALIDATION.json. Step 4 validation remains historical.

## Native and HTTP limits

Native PostgreSQL cannot start through a normal non-root user in this workspace:
UID switching failed and user-namespace mapping was denied. No privilege bypass,
paid branch or live database mutation was used to work around this limitation.
The prepared native test command and PostgreSQL CI service have not run. The
native harness tests three races with separate connections and explicit observed
lock waits. A guard rejects remote/non-disposable databases and nonempty schemas.
It does not wipe data or turn unavailable native tests into passing skipped tests.

No Auth token validation, Storage object operations, PostgREST HTTP calls,
realistic-volume query profiling or device E2E has been performed. No Flutter
direct adapter, map UI or production publication UI has been added in Step 5.
Google/Firebase remain active. No production deployment, schema/record/billing
change or new paid resource was made.

## Continue

Run `npm ci && npm test` in `own-data/` for isolated verification. To perform the
native gate, use a fresh disposable local PostgreSQL cluster with pgcrypto and
set `MM_TEST_DATABASE_URL` before `npm run test:native`. The prepared workflow is
`.github/workflows/own-data.yml`. It needs to run from a reconciled Git branch;
the reconstructed Android root must not be force-pushed over original history.
After native races and actual PostgREST pass, connect Control Center publication
review and Flutter map reads, then migrate recommendation authority and history
atomically before retiring any Google/Firebase capability.
