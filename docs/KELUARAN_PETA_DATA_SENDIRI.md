# Keluaran Play Store dengan peta data sendiri

Dalam aplikasi yang dibina dengan `own_data_prod.json`, semua ciri kedai (jadual di bawah) menggunakan
Supabase dan **tidak memerlukan pemasangan baharu ke Firebase**. Firebase masih digunakan untuk log masuk,
suapan sosial, kumpulan dan notifikasi; bahagian itu belum disemak terhadap projek yang sedang hidup.

## Sebelum terbit

Migrasi dan fungsi Supabase ini mesti sudah dipasang. Jika tidak, bahagian di sebelahnya gagal
dengan mesej "cuba lagi", dan bahagian lain tetap berfungsi.

| Ciri | Migrasi | Fungsi Supabase |
|---|---|---|
| Home, berdekatan, pusingan, carian check-in | `20270103100000_own_data_taste.sql` | tiada |
| Peta Terokai: jumlah kedai, pin, senarai terdekat | `20270105100000_own_data_map.sql` | tiada |
| Waktu kedai | `20261226100000_own_data_hours.sql` | `waktu-kedai` |
| Tambah kedai | `20261231100000_own_data_add_shop.sql` | `tambah-kedai` |
| Simpan, pernah pergi, pautan, syor | `20270104100000_own_data_my_shops.sql` | `kedai-saya` |
| Badge | `20270106100000_own_data_badges.sql`, `20270107100000_own_data_special_badge.sql` | `kedai-saya` (pasang semula) |
| Ulasan kedai | `20270108100000_own_data_reviews.sql` | `kedai-saya` (pasang semula) |
| Status halal, alamat anggaran, kedai belum lengkap, hantar waktu (dari 0.4.0) | `20270109100000_own_data_halal.sql` | `kedai-saya` (pasang semula) |

Kemudian naikkan nombor versi dan bina mengikut `scripts/release_provenance/README.md`.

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

## Empat fungsi `*Own` di Firebase

`getSuggestionsOwn`, `nextSuggestionOwn`, `getNearbyPlacesOwn` dan `searchCheckinPlacesOwn` hanya
digunakan oleh APK ujian yang lama. Versi baharu membaca Supabase terus dari telefon. Fungsi itu boleh
dipadam dengan `firebase functions:delete` selepas tiada lagi APK lama yang digunakan.

Jika APK lama masih perlu disokong, pasang dengan skrip ini sahaja. Ia menggunakan codebase berasingan
(`own-shops`), jadi ia tidak boleh mengubah atau memadam fungsi lain:

```bash
scripts/pasang_kedai_supabase.sh own_data_prod.json --cuba     # semak, tidak memasang
scripts/pasang_kedai_supabase.sh own_data_prod.json --pasang
```

## Jika data sendiri dimatikan

Aplikasi tanpa `own_data_prod.json` memanggil fungsi Firebase lama. Dalam keadaan itu sahaja `saved_outlets`,
`visited_outlets`, `saved_links`, `place_vouches` dan `place_vouch_stats` memerlukan blok rules masing-masing dalam
ruleset yang **sedang hidup**, dan syor memerlukan `functions:setPlaceVouch`. Uji pada emulator dahulu.

Jangan pasang semula `getSuggestions`, `getNearbyPlaces` atau `searchCheckinPlaces`. Aplikasi lama masih
menggunakannya, dan versi baharunya hanya memulangkan kedai yang sudah diterbitkan dalam Firestore.
