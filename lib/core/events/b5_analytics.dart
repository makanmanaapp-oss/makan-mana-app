import 'package:flutter_riverpod/flutter_riverpod.dart';

/// B5 — analitik sepanduk CMS (`cms_impression`, `cms_cta_tapped`).
///
/// SATU-SATUNYA definisi. Keputusan pemilik 23 Sep 2026: B5 kekal TAHAN, jadi
/// ia `false` dalam SETIAP binaan. Ia sengaja pemalar kompil biasa — bukan
/// `bool.fromEnvironment`, bukan Remote Config, bukan medan Firestore — supaya
/// tiada binaan, bendera jauh atau konfigurasi Firebase boleh menghidupkannya
/// secara senyap. Menghidupkan B5 memerlukan perubahan sumber yang disemak.
///
/// Ia menyekat DUA event itu SAHAJA. Sepanduk tetap dirender, CTA dan navigasi
/// tetap berjalan, dan semua event biasa lain (app_open, home_view,
/// mood_selected, ...) tidak terjejas. Setiap tapak pemancar membungkus
/// panggilan log SAHAJA.
const bool kB5AnalyticsEnabled = false;

/// Bacaan [kB5AnalyticsEnabled] oleh tapak pemancar.
///
/// Wujud untuk SATU sebab: ujian tingkah laku B5 sedia ada (keterlihatan,
/// kitaran hayat, DEF-1/2/3) perlu terus membuktikan peraturan impression
/// supaya ia masih betul pada hari pemilik meluluskan B5. Ujian itu menimpa
/// provider ini kepada `true` dalam `ProviderScope` UJIAN sahaja.
///
/// Ia BUKAN konfigurasi jauh: nilainya hanya boleh datang daripada pemalar di
/// atas atau timpaan dalam kod. `test/b5_default_off_test.dart` gagal jika
/// mana-mana fail di bawah `lib/` menimpanya.
final b5AnalyticsEnabledProvider = Provider<bool>((_) => kB5AnalyticsEnabled);
