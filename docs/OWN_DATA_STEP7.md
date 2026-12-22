# Step7 — pengesahan PC dan integrasi sejarah asal

3 November 2026, Asia/Singapore. Checkpoint source tempatan; bukan release production.

## Source dan repository

Semua 16 payload ALL_FILES sepadan saiz dan SHA-256. Semua 1,280 fail pakej Step6 juga sepadan SHA-256. Checkpoint rujukan ialah 5baa7e658de5fe84443cc9dbfddc9a5fc8065004; ZIP tidak membawa .git. Skrip setup telah dibaca tetapi disekat polisi tandatangan. Pengesahan dan ekstrak dibuat manual tanpa mengubah execution policy. WORKSPACE asalnya belum wujud.

87 calon Git diperiksa. makan_mana ialah consumer tetapi checkout rescue/ui-baseline-2026-09-07 pada 0a952416… mempunyai perubahan tempatan. Checkout makan_mana-shopbanner-20260921 membawa parent Android asal ceeee5cecb472f8ecdf40b6833b554d65d302edb. Clone berasingan daripada sejarah itu digunakan dalam integration/consumer, branch upgrade/own-data-step7-pc-20261103. Tiada checkout asal direset atau ditindih. Sejarah rekonstruksi Step6 tidak diimport sebagai sejarah asal. 1,082 blob asal sepadan tepat dengan snapshot; perbezaan penuh ada dalam consumer-reconciliation.json.

Lima ujian billing, notification, egress, project identity dan target validation yang tiada dalam ZIP dipulihkan daripada blob asal selepas semakan. Kod implementasinya tidak diganti. Suite backend meningkat daripada 1,682 kepada 1,780 ujian lulus.

Merchant web: makanmana-merchant, main, 8bf9faed…. Merchant native: makanmana-merchant-native, work/merchant-native-android-20261021, 01533758…. Kedua-duanya remote makanmanaapp-oss/makanmana-merchant. Account/claim/membership kekal autoriti pemilikan. Nama sama tidak merge.

Nama folder Control Center mengelirukan: makanmana-control-center merujuk websiteadmin, manakala makanmana-control-center-CURRENT merujuk repository lama. Calon cc-pr60-14868fe-lf pada 14868fe7… mempunyai 53 migrasi: 52 blob sepadan baseline Step6, tiada konflik nama yang sama, satu tambahan 20261021155606_merchant_native_shared_install.sql, dan tiga migrasi legacy recovery baseline belum ada. Tiada calon tempatan membawa commit baseline d729f5e4…. Tambahan native itu mempunyai guard dan kontrak sendiri. Ia tidak dibuang atau dicampur senyap. Integrasi UI/admin dan rehearsal gabungan CC sebenar masih pending.

## Perubahan sebenar

- Workflow recommendation kini menetapkan CI=true, menggunakan analyzer ketat, menjalankan 20 fail regresi termasuk own-data/map/pagination/navigation, dan menerima branch integrasi. Workflow asal hanya menyenaraikan 12 fail.
- Harness concurrency kini withdraw melalui control_center_place_registry_save sebenar, menegaskan bare service-role UPDATE ditolak, dan membersihkan transaksi/role antara kes. Tiada grant dilonggarkan atau 55 fail baseline diubah.
- Suite HTTP baharu menghidupkan PostgREST sebenar di loopback dengan authenticator minimum, key JWT sekali guna dalam memori dan database baharu. Ia menguji bacaan awam, deny publish, JWT tidak sah, hash review, cawangan berasingan, pagination, perubahan lokasi, withdrawal dan sejarah/rujukan hak guna.
- test:postgrest dan job CI berasingan disediakan. Binary PostgREST16.5 dipinkan dengan SHA-256 rasmi. GitHub CI belum dipush/run.
- Tool PC merekod exit code/masa/log, mencipta cluster baharu sahaja, mengekalkan server sepanjang ujian dan menghentikannya selepas selesai.

## Keputusan semasa

| Semakan | Keputusan PC |
| --- | --- |
| Flutter / Dart | 3.44.4 / 3.12.2; SDK asal tidak diubah |
| Dependency Flutter | pub get --enforce-lockfile lulus; lockfile asal dikekalkan |
| Analyzer | analyze --no-pub: tiada isu |
| Flutter terpilih | 240 pass, 0 fail, 0 skip, 20 fail |
| Own-data terpencil | 40 pass, 0 fail/skip; PGlite dan 55 baseline asal |
| PostgreSQL native | 18.6 sedia ada; 4 pass termasuk parent +3 race; independent connections dan actual lock wait |
| PostgREST native HTTP | 16.5; 7 pass termasuk parent +6 kes, 0 fail/skip |
| Backend compile | TypeScript build lulus |
| Domain backend selepas pemulihan | 1,780 pass, 0 fail/skip, Node22.23.2 |
| Recommendation emulator | 18 pass, 0 fail/skip; Firestore1.21.0, demo-makanmana-qa |
| JDK / Android SDK | Microsoft OpenJDK21.0.11; API/build-tools36 tersedia |
| Basemap PC | Liberty HTTP200, style v8 JSON; bukan bukti render native |
| Workflow | YAML parse lulus; GitHub execution belum dibuat |

Percubaan awal gagal kekal dalam log: akses SDK asal, environment Windows tidak lengkap, native-assets hook pada laluan SDK beruang, DB readiness dan harness direct UPDATE. Ia tidak dikira lulus. SDK salinan tanpa ruang digunakan untuk keputusan Flutter akhir. Ulangan HTTP dengan password dalam URI gagal semasa startup Windows. Laluan fixture akhir menggunakan PGPASSWORD dalam environment sekali guna, URI tanpa password dan runtime PostgREST dua thread; 7/7 lulus dan cluster ditutup. Punca dalaman binary belum dibuktikan, jadi keputusan terdahulu gagal kekal dalam log.

## Had bukti dan baki gate

Widget tests menggantikan renderer native. Mereka menguji wiring, carian manual, pagination, detail, outlet dipindahkan/withdrawn, error/offline/timeout, GPS/account isolation, empat bahasa dan Tamil bersaiz besar. Ia tidak membuktikan GL rendering, native gesture handoff, font atau permission dialog peranti.

ADB berfungsi tetapi tiada peranti Android tersambung. AVD tersedia tetapi konfigurasi backend QA sebenar belum disahkan untuk binaan app. Android doctor melaporkan sebahagian lesen belum diterima. Tiada APK Step7 dihasilkan dan tiada Firebase stub digunakan untuk binaan peranti. iOS tidak diuji pada Windows.

PostgREST diuji melalui HTTP loopback pada PostgreSQL native dengan fixture Auth/Storage. JWT verification PostgREST adalah sebenar. Ini bukan Supabase Auth penuh, hosted publishable-key gateway, HTTPS /rest/v1 atau consumer Flutter ke hosted API. Admin UI yang derive identity daripada sesi sebenar masih pending. Gabungan tambahan migration merchant-native CC belum direhearsal. CI PostgreSQL17.6 belum dijalankan; bukti PC ialah18.6. Query plan volum besar, request budget dan production publication E2E masih pending.

MM_OWN_DATA_EXPLORE kekal OFF secara default. Browsing map tidak memanggil issuer atau menulis sejarah/rejection. Tiada fallback Google apabila own-data gagal.

Baki dependency: Google Places dalam aliran lama/backend; Google Sign-In; reverse geocoding OS; Google Play billing serta base/location transitive; Firebase Core/Auth/Firestore/Functions/Storage/Analytics/Crashlytics/Messaging/App Check. Tiada servis itu dicabut.

Tiada deployment, production DB write, billing change, paid resource, QA AAB atau Play upload. APK Step3 bukan bukti map Step7.
