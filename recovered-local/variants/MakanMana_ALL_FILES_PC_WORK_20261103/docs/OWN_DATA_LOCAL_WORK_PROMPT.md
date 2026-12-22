# Prompt kerja PC: ujian native Step 5

Anda menyambung projek MakanMana daripada ZIP
`MakanMana_Step5_Source_Master_20261103.zip`. Fokus tugasan ini ialah membuktikan
keserasian SQL dan transaksi serentak menggunakan PostgreSQL native tempatan.
Tiada kebenaran untuk deploy, mengubah database production, menukar billing,
membuang Google/Firebase atau menyediakan perkhidmatan berbayar baharu.

1. Cari ZIP tersebut dalam folder projek atau Downloads PC. Buka ke folder kerja
   baharu. Jangan timpa checkout lama. Baca START_HERE.md, STEP5_RESULT.json,
   source/docs/OWN_DATA_STEP5.md, source/own-data/README.md dan AGENTS.md yang
   berkenaan. Jangan anggap Git root rekonstruksi ini sama dengan sejarah asal.
2. Di source/own-data, gunakan Node 22 dan `npm ci`, kemudian `npm test`.
   Checkpoint ini sepatutnya menghasilkan 40 ujian terasing tanpa gagal/skip.
   Laporkan keputusan sebenar jika berbeza.
3. Semak sama ada Docker atau PostgreSQL native sudah tersedia. Gunakan cluster
   ujian baharu yang terasing dengan pgcrypto, bukan local Supabase sedia ada
   yang mengandungi data. Database mesti kosong dan bernama `mm_own_data_test`
   atau awalan itu diikuti underscore dan suffix huruf kecil/nombor.
4. Jika Docker sudah tersedia, gunakan PostgreSQL 17.6 sementara dengan binding
   loopback sahaja. Pilih port kosong, contohnya 54326. Gunakan credential fixture
   baharu untuk cluster ini sahaja. Jangan hentikan container lain, gunakan volume
   production atau mengubah tetapan Windows untuk memaksa proses berjalan.
5. Set `MM_TEST_DATABASE_URL` kepada URI database ujian loopback tersebut dan
   jalankan `npm run test:native`. Harness menolak host jauh, parameter URI
   tambahan dan skema tidak kosong. Jangan buang guard atau reset database untuk
   memaksa ujian lulus. Gunakan cluster ujian kosong baharu jika perlu.
6. Pastikan tiga kes menggunakan connection berasingan dan benar-benar melihat
   lock wait: request sama untuk satu outlet, withdraw melawan stale publish,
   dan request ID sama merentas dua outlet. Jangan ganti dengan ujian bersiri,
   mock atau skip. Jangkaan suite native ialah satu parent dan tiga leaf tests.
7. Jika gagal, cari punca pada source ujian/overlay dan rekod perubahan. Jangan
   edit 55 fail baseline asal; loader mengesahkan Git blob setiap fail. Sahkan
   source overlay masih additive dan tiada perubahan pada authority/memori 26 jam.
8. Simpan log, versi PostgreSQL/Node, commit/source hash, jumlah pass/fail/skip
   dan keputusan setiap race. Kekalkan PostgREST/Auth sebenar, prestasi volum
   besar, Flutter/map serta production deployment sebagai pending jika belum
   diuji. Jangan laporkan CI atau native sebagai lulus hanya kerana fail tersedia.

Jika tiada runtime native yang boleh digunakan, nyatakan halangan tepat dan
kekalkan status NOT_RUN. Jangan cipta paid branch atau menggunakan database
live sebagai pengganti persekitaran ujian.
