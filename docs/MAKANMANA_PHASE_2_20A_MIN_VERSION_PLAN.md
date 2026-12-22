# Phase 2.20A — Minimum-Version Gate Design (NOT activated)

Design only — no gate deployed/activated.

- **Minimum supported version:** the first version that ships App Check activation (≥ 0.1.5+6, the
  build family that has `FirebaseAppCheckBootstrap`). Older versions may not send valid tokens.
- **Recommended version:** latest metrics build (0.1.6+7) / future Play build.
- **Force-update threshold:** set ONLY at/after enforcement, so pre-App-Check clients are not
  hard-blocked without a path. Before enforcement: no gate.
- **Grace period:** allow N days after enforcement announcement before force-update.
- **Internal bypass:** owner/admin (ADMIN_UIDS) may be exempted from force-update for QA.
- **Rollback:** the gate is a remote-configurable min-version check; setting min-version below the
  installed base disables it instantly.
- **Localized messaging:** reuse `appCheckErr*` + add an "update required" string set (ms/en/zh/ta)
  in a later phase.
- **Offline / unsupported device:** never hard-crash; show honest "update/att unavailable" and keep
  legacy-safe behavior; unsupported Play-Integrity devices need a fallback (or exemption) so they
  are not permanently locked out.

**Version distribution is NOT_TRACKED authoritatively** (no in-app version-analytics pipeline
verified); the gate must be informed by real distribution data before force-update is chosen.
