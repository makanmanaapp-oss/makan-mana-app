# Prompt PC: pengesahan native map Step 6

Sambung source `MakanMana_Step6_Source_Master_20261103.zip`. Baca START_HERE.md,
STEP6_RESULT.json, source/docs/OWN_DATA_STEP6.md dan AGENTS.md yang berkenaan.
Gunakan folder kerja baharu dan simpan checkout asal. Source masih membawa
sejarah rekonstruksi yang direkodkan; jangan force-push ke branch asal.

1. Gunakan Flutter 3.44.4 / Dart 3.12.2 dan environment CI=true. Sediakan config
   Firebase QA yang sah atau fixture compile-only untuk analyze/widget tests
   sahaja. Jalankan `flutter pub get --enforce-lockfile`, `flutter analyze` dan
   senarai ujian dalam .github/workflows/recommendation-26h.yml. Jangkaan semasa
   ialah 240 test terpilih termasuk 33 test own-data, tanpa gagal atau skip.
2. Ikut OWN_DATA_LOCAL_WORK_PROMPT.md untuk ujian PostgreSQL native terasing.
   Selepas itu, sahkan public area/detail RPC melalui PostgREST sebenar dan
   semak penarikan/penerbitan menggunakan sesi admin yang disahkan. Jangan guna
   database production sebagai tempat ujian atau menyediakan paid branch.
3. Semak JDK 21, Android SDK/API 36 dan setup Gradle sedia ada sebelum build QA
   debug untuk com.makanmana.apps.qa. Jangan build/upload QA AAB. Jangan ubah
   signing/billing/production config atau menganggap APK Step 3 merangkumi map.
4. Selepas API tersedia pada persekitaran ujian yang disahkan, salin
   config/own_data_qa.example.json ke fail .local.json yang diabaikan Git. Isi
   URL HTTPS root dan publishable key yang betul. Jangan masukkan service key.
   Hidupkan MM_OWN_DATA_EXPLORE untuk build QA itu sahaja. Flag default kekal off.
5. Pada telefon, uji style OpenFreeMap, attribution, pan/zoom, Search this area,
   pagination, pin/list tap, detail terbaru, withdrawal semasa skrin terbuka,
   timeout/offline, font besar dan navigasi luar kawasan map. Pastikan tiada
   carian kedai API semasa pan dan tiada fallback Google/data rekaan.
6. Uji lokasi ditolak, lokasi servis off, GPS lambat, akaun bertukar ketika GPS
   atau API berjalan dan permintaan lokasi berulang pada koordinat sama. Pastikan
   tiada data atau respons akaun lama muncul. Map browsing tidak boleh mengubah
   memori/rejection/issuer cadangan 26 jam.
7. Rekod versi SDK/JDK, source hash, test/build results, identiti APK, bukti device
   dan setiap gate yang masih pending. Jangan tandakan native/HTTP/production GO
   berdasarkan mock renderer atau widget test. iOS kekal pending sehingga diuji.

Jika ada halangan runtime/credential, siapkan source dan laporkan halangan tepat.
Jangan memaksa akses metadata dalaman, menaikkan kos atau menggunakan live data
untuk menggantikan persekitaran ujian. Tiada deployment production atau penamatan
Google/Firebase dibenarkan sebagai kesan sampingan tugasan pengesahan ini.
