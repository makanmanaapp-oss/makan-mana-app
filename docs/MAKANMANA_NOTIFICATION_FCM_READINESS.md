# MakanMana Notification FCM Readiness — Prompt 1

| Capability | Status | Current implementation |
|---|---|---|
| `firebase_messaging` installed | Yes | Flutter dependency is present. |
| Device-token architecture | Yes, legacy single token | `NotificationService` writes `users/{uid}.fcmToken`; multi-device migration is deferred. |
| Firebase Admin Messaging | Yes | Backend `pushService.ts` uses Firebase Admin Messaging. |
| Token refresh | Yes | `FirebaseMessaging.onTokenRefresh` persists the replacement token. |
| Android notification permission | Yes | Android manifest declares `POST_NOTIFICATIONS`; app requests permission. |
| iOS readiness | Not verified | This workspace has no iOS project to audit. |
| Unified notification-to-push delivery | Not yet | Prompt 1 creates in-app records only; delivery analytics and push policy are later work. |

The V2 common backend service is intentionally not wired to broad push delivery
in Prompt 1. Its emulator fixture is production-refusing, and no production
notification was sent during this work.
