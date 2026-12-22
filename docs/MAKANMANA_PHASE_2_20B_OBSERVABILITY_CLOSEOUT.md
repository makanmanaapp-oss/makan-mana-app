# Phase 2.20B — Observability Quality (closeout)

Can current monitoring answer each question? (with enforcement OFF, SDK active)

| Question | Source | Class |
|---|---|---|
| How many requests verified? | Firebase App Check console (aggregate) | **AGGREGATE_ONLY** |
| How many invalid? | console + Cloud Logging "invalid AppCheck token" warnings | **AGGREGATE_ONLY / PARTIAL** |
| How many missing? | console aggregate | **AGGREGATE_ONLY** |
| Which app version sent them? | not in App Check logs | **NOT_TRACKED** |
| Debug vs release channel distinguishable? | provider differs, but not in a single metric | **PARTIAL** |
| Which functions affected? | per-function App Check metric events | **NOT_TRACKED** (custom events not implemented) |
| Did users experience failures? | app QA + crash-free (2.20A) | **PARTIAL** |
| Latency regressed? | no per-request App Check latency field | **NOT_TRACKED** |
| Privacy-sensitive data logged? | verified sanitized (no token/UID/GPS/image) | **AUTHORITATIVE** (negative) |

**Summary:** observability is sufficient for a **coarse metrics-only** window (verified vs unverified
via console + monitoring warnings), but **per-function / per-version App Check telemetry is
NOT_TRACKED**. A future non-blocking enhancement would emit structured, privacy-safe App Check metric
events (function/version/channel/classification) as designed in 2.20A. No historical enforced metrics
are fabricated (App Check was never enforced).
