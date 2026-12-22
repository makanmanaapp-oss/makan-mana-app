# MakanMana — PART 1 / Production Canonical Read Adapter (Phase 1.14E)

`lib/features/place_migration/production_canonical_adapter.dart` — the production
canonical read path for the **owner/internal cohort only**, with immediate legacy
fallback. Pure and fully unit-tested (16 tests).

## Behaviour
`ProductionCanonicalReadAdapter.read(placeId, uid)`:
1. **Emergency override** (`emergencyLegacyOverride` or that mode) → legacy immediately.
2. Not eligible (mode ≠ cohort, capability OFF, or uid not in cohort) → legacy.
3. Resolve alias (legacy → canonical); `notFound`/`circular` → legacy.
4. Blocked canonical → legacy.
5. Read active publication; `null`/timeout/error → legacy.
6. Valid canonical → serve canonical, **preserving the requested placeId**.

## Guarantees
- **Never writes.** **Never fabricates** unknown values (states pass through).
- **`places_cache` is never** per-place truth.
- **Never blocks legacy** because canonical is missing.
- **Cohort-gated**: `CanonicalCohortGate` (owner/internal UIDs). Non-cohort stays legacy.
- **No public/global canonical mode** in this phase.

## Capability flags (`PlaceMigrationFeatureFlags`, safe defaults OFF)
`productionCanonicalReadAllowed`, `canonicalAdapterAvailable`,
`emergencyLegacyOverride` (+ existing `trustedCorrectionCallableAvailable`).
`enableInternalCohortCanonical()` turns on the capability for the cohort only;
`resetToSafeDefaults()` and `setEmergencyLegacyOverride(true)` force legacyOnly.

## Modes
`legacyOnly`, `shadowRead`, `canonicalForInternalCohort`, `emergencyLegacyOverride`.

## Production read path note
Firestore rules keep `place_registry`/`place_publications` **server-only**
(default-deny / `allow read,write:if false`). The cohort's canonical read is
therefore **server-mediated** (Admin SDK), never a direct client read — the adapter
takes an injected `ProductionCanonicalSource` so the live source is a server call.
Live device cohort reads are an environment-limited follow-up; the adapter logic,
cohort gate, fallback, and override are all unit-tested.

## Tests
16 tests (`test/production_canonical_adapter_test.dart`): alias resolution, direct
canonical, all fallback reasons, cohort in/out, emergency override, honest unknowns,
capability gating, no-write contract.
