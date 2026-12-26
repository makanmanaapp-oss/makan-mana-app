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

## Empat fungsi kedai Supabase

Sejak migrasi `20270103100000_own_data_taste.sql`, Home, senarai berdekatan, pusingan dan kad
seterusnya membaca Supabase terus dari telefon dan **tidak lagi** menggunakan fungsi ini.
Migrasi itu mesti dipasang sebelum aplikasi baharu diterbitkan (sudah dipasang pada pangkalan data
sebenar pada 26 Disember 2026).

Yang masih memanggil fungsi ialah carian kedai semasa check-in (`searchCheckinPlacesOwn`).
`getSuggestionsOwn`, `nextSuggestionOwn` dan `getNearbyPlacesOwn` kekal untuk APK ujian yang lama.
Aplikasi tanpa `own_data_prod.json` terus memanggil fungsi lama dan tidak berubah.

Pasang dengan skrip ini sahaja. Ia menggunakan codebase Firebase berasingan
(`own-shops`), jadi ia tidak boleh mengubah atau memadam fungsi lain, dan tidak
meminta rahsia:

```bash
scripts/pasang_kedai_supabase.sh own_data_prod.json --cuba     # semak, tidak memasang
scripts/pasang_kedai_supabase.sh own_data_prod.json --pasang
```

Jangan ganti dengan `firebase deploy --only functions:getSuggestionsOwn`. Cara itu
memuatkan `functions/src/index.ts`, dan CLI meminta nilai bagi setiap rahsia yang belum
wujud walaupun fungsinya tidak dipasang.

Pasang fungsi ini **sebelum** aplikasi baharu diterbitkan. Tanpanya, carian kedai semasa
check-in akan gagal; Home dan pusingan tetap berfungsi.

Untuk berpatah balik: `firebase functions:delete` bagi empat nama itu, selepas tiada lagi
aplikasi yang menggunakannya.

## Urutan yang selamat

1. Pasang empat fungsi kedai Supabase seperti di atas.
2. Ambil ruleset yang sedang hidup dari Firebase Console. Tambah hanya blok
   `saved_outlets`, `visited_outlets`, `saved_links`, `place_vouches` dan
   `place_vouch_stats` (serta dua fungsi pembantunya) sebelum blok penutup.
   Uji pada emulator, kemudian pasang fail gabungan itu.
3. Bandingkan senarai fungsi hidup dengan `functions/src/index.ts`, kemudian pasang
   `functions:setPlaceVouch`. Ia baharu dan tidak menyentuh fungsi lain.
4. Jangan pasang semula `getSuggestions`, `getNearbyPlaces` atau `searchCheckinPlaces`.
   Aplikasi lama masih menggunakannya, dan versi baharunya hanya memulangkan kedai yang
   sudah diterbitkan dalam Firestore.
5. Naikkan nombor versi, kemudian bina mengikut `scripts/release_provenance/README.md`.
