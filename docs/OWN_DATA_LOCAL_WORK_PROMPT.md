# Sambungan selepas Step7 PC

Baca OWN_DATA_STEP7.md, UPGRADE_STATUS.md dan laporan root checkpoint. Snapshot Step6 5baa7e… disahkan hash. Branch consumer tempatan berasaskan sejarah asal ceeee5ce…, bukan root rekonstruksi. Jangan force-push atau reset checkout asal.

1. Gunakan Flutter3.44.4/Dart3.12.2, Node22.23.2, JDK21 dan CI=true. SDK Windows tanpa ruang mengelakkan masalah native-assets hook. Jangan upgrade lockfile. Firebase stub hanya analyze/widget tests.
2. Flutter: pub get --enforce-lockfile, analyze --no-pub dan 20 fail dalam .github/workflows/recommendation-26h.yml. Bukti semasa: bersih dan240/240.
3. own-data: npm ci, npm test (40 terpencil). test:native memerlukan database kosong mm_own_data_test atau suffix dibenarkan pada loopback, tiada URI query override. Jangan reset DB/buang guard. tools/run_native_cluster.py menyediakan cluster baharu dan stop selepas selesai. Tiga race telah lulus di PostgreSQL18.6.
4. test:postgrest memerlukan DB kosong BAHARU berasingan serta MM_TEST_POSTGREST_BIN. Binary rasmi16.5 mesti disemak hash. Windows memerlukan PostgreSQL/bin pada PATH untuk DLL. tools/run_native_cluster.py --postgrest mengendalikan ini. Tujuh ujian HTTP lulus; hosted Auth/TLS/publishable-key gateway masih gate.
5. functions: npm run build, npm test (1,780 termasuk98 ujian keselamatan asal dipulihkan). Recommendation emulator18 ujian mesti menggunakan demo-makanmana-qa dan FIRESTORE_EMULATOR_HOST loopback. tools/run_recommendation_emulator.py menggunakan JAR sedia ada.
6. Reconcile CC: cc-pr60-14868fe-lf mempunyai52 migrasi sepadan, satu merchant-native tambahan dan tiga legacy recovery belum ada. Semak kontrak tambahan/rehearse gabungan di DB baharu. Jangan edit55 baseline pinned atau anggap folder CURRENT paling terkini.
7. Sambungkan UI review/publish dengan identity admin yang diperoleh server daripada sesi sah. Kekalkan branch-first matching, claim/membership, bukti hak guna, private draft review, sejarah canonical dan memori26jam. Tiada auto merge nama sama.
8. Sediakan konfigurasi QA/backend sebenar terasing dan selesaikan lesen Android melalui pemilik jika perlu. APK debug --flavor qa sahaja; tiada QA AAB, production sebagai QA atau Firebase stub untuk telefon.
9. Uji Android/iOS: GL rendering/style/attribution, pan/zoom, Search this area, pagination, pin/list, moved/withdrawn, GPS denied/service-off/timeout, offline/style failure, account switch ketika request dan BM/EN/zh/ta. Simpan screenshot/log sebenar.
10. Hosted API/Auth, query performance dan request budget masih gate. Kekalkan rollout OFF, issuer tunggal dan memori26jam. Tiada deployment production/billing/paid service/Google-Firebase retirement/Play upload dalam autorisasi ini.
