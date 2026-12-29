# AI Brain Event Contract (Phase 2.4)

Events are append-only in `events/{eventId}` (Firestore rule: create if signedIn && userId==auth.uid; read/update/delete: false). Client `EventLogger` sanitizes sensitive fields; the brain CONSUMES events server-side and applies `realEventExclusionReason` — client totals are never authoritative.

## Canonical event names (consumed by the brain)
- Session/context: app_open, home_view, explore_view, mood_selected, radius_changed, spin_started
- Suggestion: suggestion_shown, suggestion_viewed, restaurant_detail_viewed, open_map, suggestion_accept, suggestion_reject, suggestion_skip, no_more_suggestions
- Meal: meal_logged, meal_rated, meal_repeat_feedback, manual_meal_added
- Profile: profile_updated, diet_context_updated, allergy_context_updated, halal_context_updated, budget_context_updated, fit_context_updated, sport_mood_updated

## Fields attached (EventLogger)
userId, eventType, timeSlot, dayOfWeek, languageCode, plan, mood, source=client, sourceScreen, radiusKm/radiusMeters, locationGrid (~2km, NEVER raw lat/lng or the finer search grid), sessionId, suggestionId, placeId, sourceMode, resultSource, isSample, isPreview, matchScore, negativeSignals, clientTimestampMs, metadata (allow-list sanitized).

## Sanitized-away keys (never stored raw)
allergies/allergyList (kept as allergyFlagCount only), dislikedFoods, medicalConditions, injury, bodyStats, weightKg/heightCm/bmi, phone, email, lat/lng/latitude/longitude, receipt/receiptText/ocrText.

## Idempotency (Part C)
- Authoritative Reject/Next: actionId (uid+actionId) + create() lock (2.2D) — retry/double-tap advance once.
- Accepted-suggestion meal: one meal per accept (spin controller guard).
- Reset: idempotent by actionId (server checks lastResetActionId).
- Brain recalc: per-user lock (recalcLockUntil, 60s) + throttle (30s) — no parallel double-count.

## isRealEvent (server, Part D)
Excludes: isSample=true, sourceMode=sample, resultSource in {mock_fallback, demo_preview, offline_fallback}, malformed eventType, bad timestamp. Excluded events are counted in diagnostics (excludedByReason) but never learned.
