# Keluaran Play Store dengan peta data sendiri

Status 25 Disember 2026: **belum sedia dipasang**. Tiada apa-apa dipasang ke Firebase.

## Jangan jalankan

- `firebase deploy` tanpa `--only`, atau `--only functions` untuk semua fungsi.
  `createFeedPoll`, `voteFeedPoll`, `closeFeedPoll` dan `controlCenterUserAdminBridge`
  wujud dalam kod tetapi tidak dieksport oleh `functions/src/index.ts`. Jika fungsi itu
  sedang hidup, pemasangan penuh akan menawarkan untuk memadamnya.
- `--only firestore:rules` menggunakan `firestore.rules` di akar repo. Fail itu tidak
  sama dengan ruleset yang direkodkan hidup pada 8 September
  (`ops/wave4-wave5/baseline/deployed-fetchback.rules`), dan ujian poll serta ujian
  `directWriteSuspension` gagal padanya tetapi lulus pada ruleset September itu.
- Jika CLI meminta nilai rahsia baharu, **berhenti**. Jangan cipta nilai.

## Urutan yang selamat

1. Ambil ruleset yang sedang hidup dari Firebase Console. Tambah hanya blok
   `saved_outlets`, `visited_outlets`, `saved_links`, `place_vouches` dan
   `place_vouch_stats` (serta dua fungsi pembantunya) sebelum blok penutup.
   Uji pada emulator, kemudian pasang fail gabungan itu.
2. Bandingkan senarai fungsi hidup dengan `functions/src/index.ts`.
3. Pasang `functions:setPlaceVouch`. Ia baharu dan tidak menyentuh fungsi lain.
4. Pasang `functions:getSuggestions,functions:getNearbyPlaces,functions:searchCheckinPlaces`
   **hanya selepas** bekalan kedai mencukupi. Fungsi baharu ini hanya memulangkan kedai
   yang diterbitkan, dan ia berkuat kuasa serta-merta untuk pengguna aplikasi lama juga.
   Kedai sumber "Belum disahkan" setakat ini hanya ada pada peta Explore.
5. Naikkan nombor versi, kemudian bina mengikut `scripts/release_provenance/README.md`.
