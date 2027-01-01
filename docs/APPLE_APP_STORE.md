# MakanMana di App Store: langkah, teks dan jawapan

Untuk versi **0.5.0 (115)**, iPhone atau iPad dengan **iOS 16 ke atas**, app App Store Connect `6817102237`, bundle `com.makanmana.apps`. Kod sudah siap dan
disemak pada Mac oleh `ios-compile-check.yml` (binaan iOS dan semua ujian). Baki kerja memerlukan akaun Apple,
Firebase dan Codemagic pemilik. **Jangan letak kunci, kata laluan atau fail `.p8` dalam repo atau chat.**

## Langkah pemilik, ikut urutan

1. **Perjanjian.** App Store Connect → Business: terima *Paid Apps Agreement*, isi bank dan cukai. Tanpa ini
   langganan tidak keluar.
2. **Langganan.** App Store Connect → Monetization → Subscriptions, satu kumpulan "MakanMana":
   `makanmana_pro_monthly` (tahap 1) dan `makanmana_plus_monthly` (tahap 2), 1 bulan. Isi nama, penerangan (di bawah),
   harga Malaysia, dan gambar skrin langganan daripada TestFlight. App memaparkan harga App Store yang sebenar.
3. **Pelayan langganan (Firebase).** Isi lima rahsia `APPLE_IAP_*`, `APPLE_ROOT_CERTIFICATES`, `APPLE_APP_APPLE_ID`
   (lihat `MAKANMANA_IOS_REQUIRED_CONFIGURATION.md`), kemudian pasang fungsi `prepareAppleBilling`,
   `verifyAppleSubscription` dan `appStoreServerNotifications`. Kemudian isi URL fungsi notifikasi itu di App Store
   Connect → App Information → App Store Server Notifications (Version 2).
4. **Log masuk.** Firebase → Authentication: hidupkan Apple, dan isi Team ID, Key ID dan kunci dalam *OAuth code flow
   configuration*. Bahagian itu diperlukan supaya pautan Apple diputuskan apabila pengguna memadam akaun. Google kekal.
5. **Notifikasi.** Firebase → Cloud Messaging: muat naik kunci APNs. App Check: daftar app iOS dengan App Attest.
6. **Laman privasi.** Pasang `public/` yang baharu (`firebase deploy --only hosting`). Laman yang hidup sekarang masih
   versi lama.
   **Sebelum hantar untuk semakan:** pastikan Cloud Functions hidup. Panggilan tanpa log masuk ke `followUser` mesti
   menjawab 401, bukan 500. Pada 31 Disember 2026 semua fungsi menjawab 500, dan pengesahan langganan bergantung
   padanya.
7. **Codemagic, sekali sahaja.**
   - App `makan-mana-app` → tab *codemagic.yaml* → Branch `claude/hopeful-shannon-tx3whv` → *Check for configuration
     files*. Branch asal tiada fail itu.
   - Kunci API: App Store Connect → Users and Access → Integrations → App Store Connect API → Team Keys. Fail `.p8`
     hanya boleh dimuat turun sekali. Masukkan di Codemagic → Settings → Integrations → Developer Portal dengan nama
     tepat `makanmana-ios-owner`.
   - Sijil dan profil: Codemagic → Settings → codemagic.yaml settings → Code signing identities. *iOS certificates*:
     jana atau muat naik sijil Apple Distribution. *iOS provisioning profiles*: Fetch profiles, pilih profil App Store
     bagi `com.makanmana.apps`. Profil itu dibuat di developer.apple.com dengan sijil yang sama, dan App ID mesti ada
     Push, Sign in with Apple dan App Attest.
   - Tab *Environment variables* (tandakan Secret): `IOS_FIREBASE_PLIST_BASE64` dalam kumpulan
     `makanmana_ios_production`, dan `OWN_DATA_PROD_JSON_BASE64` dalam kumpulan `makanmana_own_data`.
8. **Binaan.** Start new build → branch di atas → *Makan Mana first iOS archive (manual)*:
   - `ios_version`: mesti lebih tinggi daripada versi terakhir yang diluluskan di App Store. Kekalkan 0.5.0 jika belum
     pernah ada versi yang lebih tinggi.
   - `ios_build_number`: 115, naikkan satu setiap kali.
   - `upload_to_testflight`: true. Ia masuk terus ke App Store Connect; tiada fail perlu dimuat turun.
9. **Uji di TestFlight** pada iPhone sebenar: log masuk Apple dan Google, peta dan lokasi, notifikasi, kamera, beli dan
   pulihkan langganan, padam akaun. Langganan TestFlight ialah Sandbox, dan pelayan menolaknya sehingga langkah 10.
10. **Akaun penyemak.** Cipta satu akaun ujian. Di Firestore, cipta dokumen `billing_runtime/testflight_sandbox`:
    `enabled: true`, `expiresAt` (tarikh akan datang), `allowedUids: [UID akaun ujian]`. Penyemak Apple membeli dalam
    Sandbox; tanpa dokumen ini pembelian mereka gagal dan app ditolak. Padam dokumen itu selepas lulus.
11. **Hantar.** Lampirkan binaan, kedua-dua langganan dan kumpulannya dalam penghantaran yang sama. Langganan pertama
    mesti dihantar bersama versi baharu app.

## Maklumat app

| | Bahasa Melayu | English |
|---|---|---|
| Name (30) | MakanMana: Cari Kedai Makan | MakanMana: Where to Eat |
| Subtitle (30) | Leret, pilih, terus makan | Swipe, pick, go eat |
| Keywords (100) | makan,kedai,restoran,mamak,burger,kopi,tengah malam,lunch,sarapan,halal,peta,gerai,warung | food,restaurant,malaysia,mamak,burger,coffee,late night,lunch,breakfast,halal,map,nearby |
| Promotional text (170) | Tak tahu nak makan mana? Pusing, leret dan jumpa kedai dekat dengan anda. | Can't decide where to eat? Spin, swipe and find a place near you. |

- Category: Food & Drink; kedua: Health & Fitness.
- Privacy Policy URL: `https://makanmana-c59f3.web.app/privacy.html`
- Support URL: `https://makanmana-c59f3.web.app/support.html`
- License Agreement: Apple's Standard EULA (pautannya sudah ada dalam penerangan di bawah; Apple memerlukannya).
- Content Rights: app memaparkan data pihak ketiga (OpenStreetMap, Overture Maps, laman rasmi rangkaian) dengan
  lesennya: jawab **Yes**, kami mempunyai hak.
- Export Compliance: sudah dijawab dalam app (`ITSAppUsesNonExemptEncryption = false`).

### Penerangan (BM)

> Nak makan mana hari ini? MakanMana tolong anda pilih.
>
> • Pusing dan leret: kad kedai ikut selera anda. Leret kiri untuk yang lain, kanan untuk terus ke kedai.
> • Lebih 80,000 kedai makan di Malaysia, dari restoran, mamak dan francais hingga gerai tepi jalan.
> • Peta yang ikut pergerakan anda, dengan jumlah kedai di kawasan yang dilihat.
> • Sarapan, tengah hari dan tengah malam: kedai yang biasanya buka pada waktunya.
> • Check-in dan ulas kedai yang benar-benar anda pergi.
> • Status halal bersama siapa yang mengatakannya, apabila diketahui.
> • Kumpulan, undian dan kira bil Tong-Tong bersama kawan.
> • Badge untuk cara anda makan.
>
> MakanMana Pro menambah Fit Coach, kiraan kalori makanan Malaysia, imbasan gambar makanan, pelan makan dan menu 90 hari ikut sukan. Kiraan ialah anggaran untuk gaya hidup sihat, bukan nasihat perubatan.
>
> Kedai bertanda "Belum disahkan" datang daripada data terbuka dan belum disemak oleh kami. Sila sahkan status halal dan waktu dengan kedai.
>
> Langganan: Plus dan Pro diperbaharui sendiri setiap bulan sehingga dibatalkan. Bayaran dicaj pada akaun App Store anda. Batalkan dalam tetapan langganan App Store, selewat-lewatnya 24 jam sebelum tarikh pembaharuan.
>
> Terma: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
> Privasi: https://makanmana-c59f3.web.app/privacy.html

### Description (EN)

> Not sure where to eat? MakanMana helps you decide.
>
> • Spin and swipe: shop cards that follow your taste. Swipe left for another, right to open the shop.
> • Over 80,000 places to eat in Malaysia, from restaurants, mamak and chains to roadside stalls.
> • A map that moves with you and shows how many places are in view.
> • Breakfast, lunch and midnight: places that are usually open at that time.
> • Check in and review the places you have really been to.
> • Halal status together with who says so, when it is known.
> • Groups, votes and bill splitting with friends.
> • Badges for the way you eat.
>
> MakanMana Pro adds Fit Coach, calorie counting for Malaysian food, food photo scans, meal plans and a 90-day menu for your sport. Figures are estimates for a healthy lifestyle, not medical advice.
>
> Places marked "Not verified" come from open data and have not been checked by us. Please confirm halal status and opening hours with the shop.
>
> Subscriptions: Plus and Pro renew every month until cancelled. Payment is charged to your App Store account. Cancel in your App Store subscription settings at least 24 hours before the renewal date.
>
> Terms: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
> Privacy: https://makanmana-c59f3.web.app/privacy.html

### Langganan

| Produk | Nama paparan | Penerangan BM (55) | Description EN (55) |
|---|---|---|---|
| `makanmana_plus_monthly` | MakanMana Plus | Spin tanpa had, semua mood dan penapis | Unlimited spins, all moods and filters |
| `makanmana_pro_monthly` | MakanMana Pro | Semua dalam Plus, Fit Coach dan kiraan kalori | All of Plus, with Fit Coach and calorie counting |

## Gambar skrin

Tujuh gambar iPhone 6.9" (1320×2868) dan tujuh iPad 13" (2064×2752), BM dan English, dilukis daripada app 0.4.0
sebenar. Tidak disimpan dalam repo. iPad diperlukan kerana app menyokong iPad.

## App Privacy

Tracking: **No**. Jadual jenis data ada dalam `BAHAN_STOR_0.2.0.md`, bahagian "App Store: App Privacy", dan sama dengan
`ios/Runner/PrivacyInfo.xcprivacy`.

## Penarafan umur

Jawab mengikut apa yang ada dalam app:

| Soalan | Jawapan |
|---|---|
| User-generated content | Yes (post, komen, ulasan, gambar) |
| Messaging and chat | Yes (mesej dan kumpulan) |
| Advertising | No (tempat banner berbayar masih ditutup) |
| Parental controls, age assurance | No |
| Medical or treatment information | No |
| Health or wellness topics | Yes (kalori, latihan, diet) |
| Violence, sexual content, profanity, horror, gambling, contests, loot boxes | None / No |
| Unrestricted web access | No |

Jika hasilnya lebih rendah daripada 13+, pilih 13+: terma kami menetapkan umur minimum 13.

## App Review notes (salin, kemudian isi akaun ujian)

> MakanMana helps people in Malaysia decide where to eat. Please sign in with the test account in the Sign-In Information section. The app also offers Sign in with Apple, Google and phone number.
>
> Location: please allow location, or choose an area on the map ("Pilih kawasan" / "Choose area", for example Shah Alam). Shops are in Malaysia only, so results outside Malaysia are empty.
>
> Subscriptions: Settings > Plan > Upgrade. The products are makanmana_plus_monthly and makanmana_pro_monthly. The test account is allowed to buy in Sandbox. Restore Purchase, Terms and Privacy are on the same screen.
>
> User content: obscene and abusive words are stopped before a post, comment, review, message or profile is sent. Every post, comment, review and conversation can be reported, and users can be blocked. Reports are reviewed by our team. Settings > Legal & Support has the Community Guidelines and our contact.
>
> Account deletion: Settings > Legal & Support > Delete Account. Saved places, reviews and similar records are removed at once; the rest of the account is deleted by our team. Sign in with Apple is revoked in the same step.
>
> Photo calorie scan (Pro): the dish is recognised by a model inside the app. The photo never leaves the device and no outside service is used.
>
> Health: calorie and training figures are estimates, not medical advice. Sources are listed in the app: Fit > Today > "How it is worked out".

## Yang berbeza pada iPhone

- Tiada kod kupon, tiada banner "Jimat 60%", tiada sebutan Google Play: App Store tidak membenarkan kod membuka ciri
  berbayar (3.1.1) atau tuntutan harga yang tidak boleh dibuktikan. Android tidak berubah.
- iPhone menegak sahaja; iPad semua arah.
- `test/app_store_rules_test.dart` menjaga semua ini.
