# MAKANMANA — LAPORAN FINAL PRE-AAB (47 item)

**Status akhir: IMPLEMENTATION PASS / PRODUCTION PURCHASE ACTIVATION PENDING OWNER CONFIG**
Tiada AAB dibina. Tiada deploy dilakukan. Package `com.makanmana.apps` (BEKU).

---

## A. HOME — HERO + GREETING (Part 2–8, 36–37)

1. **Hero diperbesar ~+20%** — `HomeFoodHeroCarousel`: 412dp `164×146 → 197×175`,
   `<360dp 140×124 → 168×149`. Nisbah aspek dikekalkan; kedudukan kanan-atas kekal.
   [home_screen.dart:1609](../lib/features/home/home_screen.dart#L1609)
2. **cacheWidth dinaikkan** selari saiz baharu (`clamp(220, 840)`) — dekod tajam,
   bukan imej regang. [home_screen.dart:1613](../lib/features/home/home_screen.dart#L1613)
3. **Greeting dua-lapis premium** — frasa masa (w600, `palette.subtext`, lebih lembut)
   + nama sebenar (w800, `palette.text`, ditonjol). [home_screen.dart:552](../lib/features/home/home_screen.dart#L552)
4. **Nama DINAMIK sebenar** — `ctx.displayName` (perkataan pertama). TIADA "Superem"
   dikodkeras; "Superem" pada skrin = nama akaun ujian sebenar.
5. **Selamat nama-kosong** — bila `displayName` kosong, hanya frasa masa dipapar
   (tiada koma, tiada baris nama) — tiada pil gergasi.
6. **Selamat nama-panjang** — kedua lapisan `maxLines: 1` + `TextOverflow.ellipsis`.
7. **Setempat 4 bahasa** — frasa guna `_greetingKey()` (BM/EN/ZH/TA sedia ada).
8. **Skop terkawal** — HANYA hero + greeting berubah; tiada reka bentuk semula
   Home yang luas. Gaya lembut/premium/hangat + token merah `#E83A32` dikekalkan.
9. **Golden dijana semula** — `home_redesign_viewport_test.dart` (hero berubah
   sengaja) → **10/10 PASS**, termasuk semak tiada-overflow 360@1.3.
10. **QA peranti SM-A055F (Android 14)** — build debug dipasang, dilancarkan:
    - Bright, skala 1.0: greeting dua-lapis "Good morning," + **Superem**; hero besar. ✔
    - Skala 1.5: greeting bertingkat kemas, **tiada overflow**; hero + tajuk seiring. ✔
    - `font_scale` dipulihkan ke 1.0 selepas QA. ✔
    - (Skrinsyot disimpan dalam scratchpad sesi.)
11. **Dark mode** — greeting/hero guna `palette.*` (theme-aware) — dilindungi golden
    variasi. Tangkapan gelap peranti dilangkau untuk elak konflik penggunaan
    serentak owner (nota memori ADB); tiada warna dikodkeras diperkenalkan.

## B. KESELAMATAN BILLING (Part 13–19, 28–30) — SERVER-AUTHORITATIVE

12. **Kecacatan lama dihapus** — dulu `purchase_service.dart` menulis `plan` TERUS
    ke Firestore dari klien pada callback beli. **Dibuang sepenuhnya.**
13. **Klien tidak sentuh Firestore** untuk plan — import `cloud_firestore` dibuang
    dari `purchase_service.dart` (dikuatkuasa ujian sumber).
14. **Callable baharu `verifyGooglePlaySubscription`** — WAJIB Firebase Auth;
    tolak tanpa-auth (`unauthenticated`).
15. **Allowlist produk sisi-pelayan** — hanya `makanmana_plus_monthly` /
    `makanmana_pro_monthly`; produk lain ditolak. Klien tak boleh minta plan
    sembarangan.
16. **Tidak percaya klien** — plan/harga/tarikh-luput/boolean-jaya dari klien
    DIABAIKAN; sumber kebenaran = Google Play Developer API
    (`purchases.subscriptionsv2.get`).
17. **purchaseToken = pengenal autoritatif** — di-hash sha256 sebagai kunci
    idempotensi (`subscription_verifications/{tokenHash}`).
18. **Anti-replay / duplicate** — token terikat pada satu uid; guna-semula pada
    akaun lain → `permission-denied`.
19. **Token tidak dilog/disimpan penuh** — hanya hash. `obfuscatedAccountId`
    (sha256, 32 hex) mengaitkan aliran tanpa dedah UID mentah.
20. **Selamat tukar akaun** — pengesahan guna `request.auth.uid` (bukan uid
    dihantar klien) → tiada salah-atribut semasa tukar akaun.
21. **Idempoten** — verifikasi berulang token sama tidak menduplikat kelayakan
    (transaksi + merge).
22. **Pemetaan kitaran hayat** (domain tulen):
    ACTIVE→active(entitled), IN_GRACE_PERIOD→grace_period(entitled),
    CANCELED+belum-luput→cancelled_but_active(entitled),
    CANCELED+luput→expired, ON_HOLD→on_hold, PAUSED→paused,
    PENDING→pending, EXPIRED→expired, tak-dikenali→fail-safe (tiada plan).
23. **Turun taraf jujur** — bila tidak entitled, `plan=free` tetapi `planStatus`
    sebenar dikekalkan (UI boleh jujur). Kupon/trial aktif tidak dipadam oleh
    downgrade Play (hormati `planSource`).
24. **Jejak audit** — setiap verifikasi tulis `subscription_events` (tanpa token
    penuh): uid, obfuscatedAccountId, productId, hash, entitled, planStatus, sebab.
25. **Nama medan kanonikal** — guna semula `plan/planStatus/planSource`
    (`google_play`); tambah `subscriptionProductId/ExpiryMillis/AutoRenewing` +
    `planUpdatedAt`. Tiada medan pesaing pendua.

## C. KLIEN (Part 12, 21–25, 31, 35)

26. **`PurchaseService` ditulis semula** — pada purchased/restored, hantar
    `{productId, purchaseToken}` (serverVerificationData) ke callable.
27. **Verifikasi sebelum acknowledge** — `completePurchase` hanya selepas cuba
    sahkan; status pending tidak di-acknowledge palsu.
28. **UX jujur** — aliran `results` (`PurchaseResult`): verifiedActive / verified
    NotEntitled / pending / cancelled / error. **pending ≠ jaya ≠ gagal.**
29. **Paywall didengar `purchaseResultsProvider`** → snackbar mesej sebenar
    (aktif/pending/grace/on-hold/batal/tak-tersedia).
30. **Restore (Part 22)** — butang "Pulihkan pembelian" → `restorePurchases()` →
    Play pancar semula → sahkan semula pelayan + `refreshMyPlanStatus`.
31. **Manage Subscription (Part 32)** — butang buka halaman langganan Google Play
    (`play.google.com/store/account/subscriptions?package=com.makanmana.apps`).
32. **Segar status** — kejayaan verifikasi cetus `refreshMyPlanStatus` (pelayan
    autoritatif) supaya UI kemas kini.
33. **L10n × 4** (BM/EN/ZH/TA) — subActiveThanks, subPending, subCancelled,
    subUnavailable, subVerifying, subNotEntitledYet, subGracePeriod, subOnHold,
    restorePurchase, refreshSubscription, manageSubscription, tryAgain.
34. **Serasi kupon/trial** — laluan `redeemCoupon` tak diusik; downgrade Play tak
    timpa `planSource=coupon` aktif.

## D. FIRESTORE RULES (Part 28)

35. **Audit** — `protectedUserFields()` sedia melindungi `plan/planStatus/
    planSource` (PAY-01). Klien memang tak boleh self-grant.
36. **Diperketat** — tambah `planUpdatedAt, subscriptionProductId,
    subscriptionExpiryMillis, subscriptionAutoRenewing` ke senarai dilindungi.
37. **Deploy diperlukan** — `firestore.rules` (untuk medan langganan baharu).
    Sasaran: `firebase deploy --only firestore:rules`. **Belum di-deploy.**

## E. UJIAN & GATE (Part 34, 35)

38. **Backend domain — 16/16 PASS** — `googlePlaySubscription.test.ts` (allowlist,
    setiap keadaan lifecycle, cancelled-vs-expired, fail-safe, medan users).
39. **Client/rules — 17/17 PASS** — `subscription_billing_test.dart` (klien tak
    tulis plan, guna callable, hantar token, lifecycle, restore/manage, rules).
40. **Home viewport golden — 10/10 PASS** (dijana semula).
41. **`functions` tsc — BERSIH** (`tsc -p tsconfig.json --noEmit` exit 0).
42. **`flutter analyze` (6 fail berubah) — No issues found.**
43. **`flutter analyze` (penuh projek)** — **No issues found** (3 lint
    `prefer_single_quotes` dalam ujian baharu telah dibetulkan). Suite
    billing+home+profile: **41/41 PASS**.

## F. OWNER-CONFIG (Part 11, 20, 33) — PENDING

44. **Produk Play** — cipta langganan `makanmana_plus_monthly` (RM9.99) &
    `makanmana_pro_monthly` (RM29.90), base plan bulanan auto-renew. ID SUDAH
    sepadan kod + allowlist pelayan (jangan cipta ID baharu).
45. **Play Developer API** — akaun perkhidmatan skop `androidpublisher`, pautkan
    di Play Console API access, simpan kunci sebagai secret Functions
    `PLAY_SERVICE_ACCOUNT_JSON`. Tanpa ini callable pulang `failed-precondition:
    play_verification_not_configured` (jujur, bukan jaya palsu).
46. **RTDN (disyorkan)** — topik Pub/Sub + handler latar untuk lifecycle tepat
    walau app tertutup. Handler belum dibina (didokumen sebagai kerja seterusnya);
    pembelian asas berfungsi tanpa ia kerana klien sahkan pada beli/restore/refresh.
    Panduan penuh: [`docs/PLAY_SUBSCRIPTIONS_OWNER_SETUP.md`](PLAY_SUBSCRIPTIONS_OWNER_SETUP.md).
47. **Deploy callable (bila owner sedia)** —
    `firebase deploy --only functions:verifyGooglePlaySubscription` (region
    `asia-southeast1`) + `firestore:rules`. **Tidak dilakukan oleh tugas ini.**
    QA pembelian sebenar (Part 38) hanya boleh melalui license testers Play (tiada
    caj kad) — TIDAK dipalsukan, TIDAK ditetapkan `plan=pro` manual.

---

### PEMBEKUAN DIHORMATI
Recommendation/Algo 1&2, getSuggestions scoring, Food Memory, AI Brain, kuota Spin
(kecuali sumber entitlement), AI Pick, Group Image V2, Smart Invite, Copy Invite,
Threads redesign, keselamatan/privasi grup, Tong-Tong, feed sosial, tukar akaun,
App Links, seni bina place kanonikal, projek Firebase, package/applicationId —
**semua tidak diubah.**
