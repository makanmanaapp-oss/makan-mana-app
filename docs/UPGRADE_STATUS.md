# Status semasa — Step7 PC, 3 November 2026

MASTER_SPEC kekal sasaran produk. Ini menggantikan ringkasan Step6; dokumen Step1–6 ialah sejarah. Butiran dan had bukti: OWN_DATA_STEP7.md. Sambungan: OWN_DATA_LOCAL_WORK_PROMPT.md.

| Bahagian | Status |
| --- | --- |
| Integriti | 16 payload +1,280 fail pakej Step6 disahkan SHA-256 |
| Consumer Git | Clone berasingan parent asal ceeee5ce…; Step6 rujukan snapshot, bukan parent palsu |
| Perubahan pengguna | Checkout asal dikekalkan; tiada reset/overwrite/force-push |
| Memori26jam/issuer | Satu autoriti dikekalkan;18 ujian emulator lulus semula |
| Backend | Build dan1,780 ujian domain lulus; lima fail keselamatan asal dipulihkan |
| Flutter | 3.44.4/Dart3.12.2; analyzer bersih;240 terpilih lulus; lockfile dikekalkan |
| SQL terpencil | 40 PGlite lulus;55 baseline immutable |
| SQL native | PostgreSQL18.6: parent+3 race lulus, independent connections dan actual lock wait |
| HTTP native | PostgREST16.5: parent+6 kes lulus; publication/move/withdraw/history/deny-write |
| Hosted Supabase/Auth/TLS | Pending; fixture platform tempatan bukan hosted gateway |
| Merchant/CC | Branch-first matching dikekalkan; migration native tambahan dan3 baseline belum ada; UI/admin pending |
| Map | Default OFF; widget/error/GPS/account/empat bahasa diuji; basemap PC HTTP200 |
| Android/iOS render | Pending; tiada device/config QA disahkan; sebahagian lesen Android pending; iOS memerlukan Mac |
| APK Step7 | Tidak dibina; APK Step3 bukan bukti Step7 |
| Prestasi/budget | Volum besar/request budget pending |
| GitHub CI | Source/YAML dikemas kini; belum dipush/run |
| Google/Firebase | Tidak dicabut; dependency penuh dalam OWN_DATA_STEP7.md |
| Production/billing/paid resource/Play | Tiada perubahan/upload |
