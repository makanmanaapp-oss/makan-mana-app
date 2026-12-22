# Next work after Step 6

Start from the full Step 6 source checkpoint. Read docs/UPGRADE_STATUS.md and
own-data/README.md before changing runtime authority. The master specification
remains the product target, not an implementation status report.

1. The complete 55-file SQL baseline has been pinned and replayed in PGlite.
   Obtain the original Control Center Git checkout for native integration. Reconcile this additive SQL overlay into that history. Do not
   force-push the reconstructed Android root or run supabase db reset against a
   live project. Source archives contain a newer website-admin snapshot as well
   as an older Control Center snapshot; establish provenance before selection.
2. Run the prepared test:native command or native-concurrency CI job against
   isolated native PostgreSQL, then rehearse with the real Supabase platform. Verify
   existing trigger interactions and exact service grants. Test simultaneous
   publish-withdraw, competing reviews, repeated and cross-outlet request IDs,
   and alias/history-preserving identity changes with independent connections.
3. Verify area/detail and deny-write permissions through actual PostgREST with
   public credentials. Measure area query plans with realistic active/history
   volumes. Implement a request budget before broad rollout.
4. Connect Control Center authenticated review/publish UI using the existing
   account, claim and membership workflows. Derive admin identity server-side.
   Enforce explicit evidence/rights review; do not backfill provider data just
   because a record exists in master. Include private drafts in duplicate review.
5. The Flutter own-data read adapter and Explore map are implemented behind a
   default-off flag. Run OWN_DATA_STEP6_PC_WORK_PROMPT.md. Keep rollout disabled until
   native and device checks pass. Reconcile unknown hours, menu, halal evidence
   and media contracts rather than inferring unsupported values.
6. Migrate recommendation issuance and its 26-hour/permanent memory as one
   authority. Never run independent old/new issuers or reset history. Retire each
   Google/Firebase capability only after its replacement and rollback are tested.

Keep existing cost constraints: use existing infrastructure; do not provision
paid branches, new paid services, deploy to production, or change billing as a
side effect of preparing source. Preserve previous source custody limitations.
