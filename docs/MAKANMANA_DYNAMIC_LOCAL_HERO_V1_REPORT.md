# MAKANMANA DYNAMIC LOCAL HERO V1 REPORT

1. **Existing Hero implementation:** Home hero berada dalam `lib/features/home/home_screen.dart`; headline lama menggunakan `homeHeroLead` + `homeHeroAccent` dalam `Text.rich`.
2. **Existing location/state source:** Home membaca `MakanManaUserContext`. Ia mempunyai koordinat, grid dan `locationName`, tetapi tiada `state`, `administrativeArea`, `region` atau reverse geocoding. `locationContextProvider` mendapatkan GPS sekali dan tidak menetapkan `locationName`.
3. **Files changed:** `lib/features/home/home_screen.dart`, `lib/features/home/home_local_hero.dart` (baharu), `lib/app/localization/app_localizations.dart`, `test/home_local_hero_voice_test.dart` (baharu), dan golden Home. Tiada fail backend/Firebase/rules diubah.
4. **App-language Hero implementation:** Mengguna semula key sedia ada `homeHeroLead`/`homeHeroAccent`; BM kini tepat `Nak makan mana?`, English `What to eat today?`, Chinese `今天吃什么？`, Tamil menggunakan terjemahan sedia ada `இன்று என்ன சாப்பிடலாம்?`.
5. **State normalization implementation:** `MalaysiaStateHeroVoice.normalize` hanya melakukan trim, lowercase dan lookup alias yang diluluskan. Tiada fuzzy match atau tekaan.
6. **State phrase mapping:** Semua 16 frasa negeri/wilayah yang diluluskan dipetakan tepat dalam satu dataset terkawal, termasuk Kelantan `Demo nak make mano?`, Perak `Mike nak makan mana?`, Sabah/Labuan `Bah, mau makan di mana?`, dan Sarawak `Kitak mok makan sine?`.
7. **Rotation implementation:** `DynamicLocalHero` ialah satu widget stateful ringan yang menerima frasa sedia dibina; ia tidak membaca provider cadangan atau membuat panggilan lokasi.
8. **Animation timing:** 4 saat setiap slide, dengan fade + vertical slide 360ms; reduced-motion menggunakan 1ms.
9. **Duplicate-copy handling:** `LocalHeroPhrasePlan` membandingkan frasa selepas trim/normalisasi ruang/case. BM + Selangor/Putrajaya yang sama kekal statik, tanpa timer.
10. **Unknown-location fallback:** jika `locationName` kosong, bukan negeri tepat atau alias tidak diluluskan, hanya Hero bahasa aplikasi dipaparkan. Tiada dialek rawak.
11. **Runtime language-switch result:** perubahan frasa bahasa/state melalui `didUpdateWidget` kembali ke slide bahasa dahulu lalu memulakan kitaran bersih. Ujian widget meliputi pertukaran BM/Kelantan kepada English/Terengganu tanpa restart.
12. **Runtime location-change result:** bila nilai `locationName` sedia ada berubah daripada negeri/alias sah ke negeri sah lain, plan menukar frasa lokal dan memulakan kitaran bersih. Tiada polling GPS atau geocoding baharu.
13. **Accessibility handling:** `Semantics` hanya mengekspos frasa bahasa aplikasi yang stabil; teks visual yang bersilih ganti diletakkan dalam `ExcludeSemantics`, jadi pembaca skrin tidak mengumumkan dialek setiap 4 saat.
14. **Lifecycle/timer safety:** satu `Timer.periodic` sahaja bagi satu widget; dibatalkan pada pause/dispose dan dibuat semula pada resume atau perubahan plan. Ujian lifecycle lulus.
15. **Performance impact:** hanya `setState` lapisan teks setiap 4 saat apabila dua frasa berbeza; tiada Home AI Pick, mood, Spin, recommendation, GPS atau reverse-geocode dipanggil oleh rotation.
16. **State mapping tests:** 16/16 mapping negeri/wilayah diuji terhadap frasa diluluskan yang tepat.
17. **Alias tests:** Penang/Pulau Pinang, Kuala Lumpur/Wilayah Persekutuan/Federal Territory, Putrajaya, Labuan, dan Negri Sembilan diuji; null, Singapore dan `Kota Bharu, Kelantan` tidak diteka.
18. **Language/state matrix tests:** BM+Kelantan, English+Kelantan, Chinese+Sarawak, Tamil+Sabah, BM+Selangor, English+Selangor dan unknown+English diuji.
19. **Flutter analyze:** lulus tanpa isu bagi fail Hero dan ujiannya.
20. **Flutter tests:** ujian fokus Hero + Home lulus. Suite penuh menjalankan 1,105 ujian dan hanya gagal 14 ujian sedia ada dalam `test/social_profile_test.dart`; tiada kegagalan Hero/Home baharu.
21. **Debug APK:** berjaya dibina pada `build/app/outputs/flutter-apk/app-debug.apk`.
22. **Samsung physical-device QA:** APK dipasang pada Samsung SM-A055F Android 14. Hero English dan fallback lokasi selamat dipaparkan tanpa overflow; background/resume bersih. Frasa negeri tidak dapat diperhatikan secara fizikal kerana sumber semasa hanya melapor `Around your location`, bukan negeri pentadbiran.
23. **Backend changed YES/NO:** NO.
24. **Firestore Rules changed YES/NO:** NO.
25. **Firebase deploy required YES/NO:** NO.
26. **Remaining issues:** sumber lokasi semasa tidak menyediakan negeri pentadbiran/`locationName` yang mengandungi negeri; strict freeze melarang penambahan GPS/reverse-geocoding/ubah seni bina lokasi. Maka local state voice hanya aktif jika pembekal sedia ada pada masa depan membekalkan nama negeri atau alias tepat.
27. **FINAL STATUS:** BLOCKED — aplikasi belum mempunyai sumber negeri Malaysia yang berautoriti untuk memenuhi syarat “berdasarkan current Malaysian state” pada peranti sebenar tanpa melanggar strict freeze lokasi.
