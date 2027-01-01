import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/constants/app_colors.dart';
import 'package:makan_mana/core/widgets/app_chip.dart';
import 'package:makan_mana/core/widgets/app_states.dart';
import 'package:makan_mana/core/widgets/mm_icons.dart';

/// QA REGRESI AKHIR BRIGHT MODE: ujian tipografi/responsif tahan lama.
/// Harness saiz logik + textScale tanpa Firebase (widget presentasi tulen).
Widget _harness(Widget child, {double scale = 1.0}) => MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(body: Center(child: child)),
      ),
    );

/// 55 kunci Fit ISSUE 001.1 - senarai dikunci, dikongsi oleh ujian
/// placeholder dan ujian penghalaan skrip (ISSUE 001.3).
const completedFitKeys = [
  'fitSetupTitle',
  'fitSetupBody',
  'fitBodyBasics',
  'fitHeight',
  'fitWeight',
  'fitAge',
  'fitGender',
  'fitMale',
  'fitFemale',
  'fitGoalTitle',
  'fitGoalHealthy',
  'fitGoalFatLoss',
  'fitGoalLean',
  'fitGoalRecomp',
  'fitGoalMuscle',
  'fitGoalSport',
  'fitLevel',
  'fitLevelBeginner',
  'fitLevelIntermediate',
  'fitLevelAdvanced',
  'fitLevelAthlete',
  'fitTrainingPref',
  'fitDaysPerWeek',
  'fitSessionDuration',
  'fitTargets',
  'fitBudgetMin',
  'fitBudgetMax',
  'fitStepTarget',
  'fitSaveProfile',
  'fitStartSetup',
  'fitEditProfile',
  'fitTodayTitle',
  'fitNutritionTargets',
  'fitWater',
  'fitLogWater',
  'fitLogSteps',
  'fitLogWeight',
  'fitWorkoutToday',
  'fitChangeMood',
  'fitFinishWorkout',
  'fitMenuSuggestions',
  'fitMonitorTitle',
  'fitWeeklyScore',
  'fitStepsTrend',
  'fitCaloriesTrend',
  'fitBodyTrend',
  'fitBodyTrendEmpty',
  'fitWeeklyReport',
  'fitRecentWorkouts',
  'fitNoWorkoutYet',
  'fitSampleReport',
  'fitSampleRecProtein',
  'fitSampleRecSteps',
  'fitSportMoodTitle',
  'fitSportMoodIntro',
];

void main() {
  testWidgets('AppChip label Tamil panjang @360dp 1.30 tiada overflow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    await tester.pumpWidget(_harness(
      const SizedBox(
        width: 360,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppChip(label: 'சைவம் மட்டும் உணவு விருப்பம்', selected: true),
            AppChip(label: 'ஆரோக்கியமான உணவுகள்', icon: MmIconType.healthy),
          ],
        ),
      ),
      scale: 1.30,
    ));
    expect(tester.takeException(), isNull,
        reason: 'chip mesti tiada RenderFlex overflow pada 1.30');
  });

  testWidgets('AppChip harga/label BM @1.15 render bersih', (tester) async {
    await tester.pumpWidget(_harness(
      const Wrap(
        spacing: 8,
        children: [
          AppChip(label: 'RM8 - RM30', icon: MmIconType.bajet),
          AppChip(label: 'Berhampiran', icon: MmIconType.berhampiran),
        ],
      ),
      scale: 1.15,
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('RM8 - RM30'), findsOneWidget);
  });

  testWidgets('MmIcon render 20/24/28px tanpa ralat lukisan', (tester) async {
    await tester.pumpWidget(_harness(
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in [20.0, 24.0, 28.0]) ...[
            MmIcon(MmIconType.spin, size: s),
            MmIcon(MmIconType.pedas, size: s),
            MmIcon(MmIconType.tongtongBill, size: s),
            MmIcon(MmIconType.groupDecision, size: s),
          ],
        ],
      ),
    ));
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppEmptyState @360dp 1.30 tiada overflow', (tester) async {
    await tester.pumpWidget(_harness(
      AppEmptyState(
        icon: MmIconType.mealHistory,
        title: 'Belum ada rekod makan lagi. '
            'Spin dan terima cadangan untuk mula!',
        message: 'Penjelasan tambahan yang agak panjang untuk menguji '
            'pembalutan teks pada skala 1.30 tanpa keratan.',
        ctaLabel: 'Spin sekarang',
        onCta: () {},
      ),
      scale: 1.30,
    ));
    expect(tester.takeException(), isNull);
  });

  testWidgets('DARK: AppChip dipilih = kuning + TEKS GELAP (bukan putih)',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(
        body: Center(child: AppChip(label: 'Lapar', selected: true)),
      ),
    ));
    final text = tester.widget<Text>(find.text('Lapar'));
    expect(text.style?.color, AppColors.darkText,
        reason: 'teks chip dipilih mesti gelap atas kuning dlm mod gelap');
    expect(tester.takeException(), isNull);
  });

  testWidgets('DARK: AppEmptyState & MmIcon render tanpa ralat',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: AppEmptyState(
          icon: MmIconType.mealHistory,
          title: 'Tiada rekod',
          message: 'Permukaan gelap mesti kekal terbaca.',
          ctaLabel: 'Spin',
          onCta: () {},
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });

  test('DARK: token ZIP betul & Bright tidak berubah', () {
    // Dark ikut ZIP.
    expect(MMColors.dark.appBackground.toARGB32(), 0xFF0F1115);
    expect(MMColors.dark.card.toARGB32(), 0xFF171A20);
    expect(MMColors.dark.elevatedCard.toARGB32(), 0xFF1E2229);
    expect(MMColors.dark.onCard.toARGB32(), 0xFFF5F7FA);
    expect(MMColors.dark.chipSelectedBackground.toARGB32(), 0xFFF6D778);
    // QA-DEV10: latar utama Bright Mode = PUTIH TULEN #FFFFFF (diluluskan owner,
    // ganti krim lama #FFF9F2). Kad kekal putih; token lain Bright tak berubah.
    expect(MMColors.light.appBackground.toARGB32(), 0xFFFFFFFF);
    expect(MMColors.light.card.toARGB32(), 0xFFFFFFFF);
    expect(MMColors.light.onCard.toARGB32(), 0xFF1C1D20);
    expect(MMColors.light.border.toARGB32(), 0xFFE4E1DC);
    expect(MMColors.light.chipSelectedBackground.toARGB32(), 0xFFF6D778);
  });

  test('l10n: fitCoachTeaser zh/ta BUKAN placeholder English', () {
    final en = AppLocalizations(const Locale('en')).t('fitCoachTeaser');
    final zh = AppLocalizations(const Locale('zh')).t('fitCoachTeaser');
    final ta = AppLocalizations(const Locale('ta')).t('fitCoachTeaser');
    expect(zh, isNot(en), reason: 'zh mesti diterjemah');
    expect(ta, isNot(en), reason: 'ta mesti diterjemah');
    // Kunci gate/keselamatan turut diterjemah.
    for (final k in [
      'fitSetupPrompt',
      'fitWorkoutDone',
      'fitLockedTitle',
      'fitUpgradeCta',
      'fitPainWarning',
    ]) {
      expect(AppLocalizations(const Locale('zh')).t(k),
          isNot(AppLocalizations(const Locale('en')).t(k)),
          reason: '$k zh masih English');
      expect(AppLocalizations(const Locale('ta')).t(k),
          isNot(AppLocalizations(const Locale('en')).t(k)),
          reason: '$k ta masih English');
    }
  });

  test('l10n: semua bahasa ada set kunci yang sama (tiada fallback senyap)',
      () {
    const probe = [
      'navHome',
      'navExplore',
      'navHistory',
      'navProfile',
      'tagline',
      'searchHint',
      'moodTitle',
      'aiPickTitle',
      'nearbyTitle',
      'paywallTitle',
      'planFree',
      'planPlus',
      'planPro',
      'fitCoachTitle',
      'fitCoachTeaser',
    ];
    for (final lang in ['ms', 'en', 'zh', 'ta']) {
      final l = AppLocalizations(Locale(lang));
      for (final k in probe) {
        expect(l.t(k), isNot(k), reason: 'kunci $k hilang untuk bahasa $lang');
      }
    }
  });

  test('l10n: Fit zh dan ta tiada lagi placeholder English', () {
    final en = AppLocalizations(const Locale('en'));
    for (final language in ['zh', 'ta']) {
      final translated = AppLocalizations(Locale(language));
      for (final key in completedFitKeys) {
        expect(translated.t(key), isNot(en.t(key)),
            reason: '$key masih sama dengan English untuk $language');
      }
    }
  });

  // 919 kunci asal + 334 kunci Sport Mood/blok senaman + 5 kunci UI statik
  // + 6 kunci UI am ISSUE 001.3 (notis legal, kongsi, keutamaan lanjut)
  // + 124 kunci kad kedai/detail + 88 kunci laporan/pembetulan Phase 1.11.
  // Baseline semasa termasuk kunci Check-in, social timestamp dan
  // Notification V2 Prompt 2 (16 terjemahan untuk empat jenis group/social).
  test('l10n: semua kunci dan parameter sepadan merentas 4 bahasa', () {
    final msKeys = AppLocalizations.keysForTesting(const Locale('ms'));
    // Phase 2.2A: +2 kunci (loadMore, endOfResults) merentas 4 bahasa.
    // Location hotfix: +1 kunci (near) merentas 4 bahasa.
    // Phase 2.3: +9 kunci (5 sebab + 4 isyarat negatif) merentas 4 bahasa.
    // Phase 2.3A: +1 kunci (nutritionNotVerified) merentas 4 bahasa.
    // Phase 2.3C: +2 kunci (reasonSupperBounded, openStatusUnknown) merentas 4 bahasa.
    // Phase 2.4: +3 kunci (fmReset, fmResetConfirm, fmResetDone) merentas 4 bahasa.
    // Phase 2.8A: +3 kunci (locDefaultArea, locFallbackNotice, chooseArea)
    //   merentas 4 bahasa — pendedahan jujur lokasi lalai (fallback KL).
    // Phase 2.15A: +18 kunci Calorie Scan (kalori/makro anggaran, pendedahan
    //   estimasi + disclaimer alahan/halal/perubatan, aliran sunting, validasi)
    //   merentas 4 bahasa.
    // Phase 2.16A: +13 kunci (7 validasi profil Fit + 6 keadaan laporan
    //   mingguan jujur) merentas 4 bahasa.
    // Front Page Redesign 1: +9 kunci Notification Center (notificationsTitle,
    //   markAllRead, notifToday, notifEarlier, noNotifications, allCaughtUp,
    //   notifLoadError, newNotification, seeAll) merentas 4 bahasa.
    // Front Page Redesign 1A: +2 kunci hero Home (homeHeroLead, homeHeroAccent)
    //   merentas 4 bahasa.
    // Refinement Home: +2 kunci (threadsLabel, fitExclusive) merentas 4 bahasa.
    // PROMPT 4: +26 kunci Tetapan Notifikasi (notifSettingsTitle..notifSaveError,
    //   notifLoadError sedia ada) merentas 4 bahasa.
    // QA-DEV21: +17 kunci Activity (tab, pengelasan masa, empty state,
    // actions dan salinan notifikasi) merentas 4 bahasa.
    // QA-DEV28: +1 bentuk Follow dengan nama pelaku awam.
    // QA-DEV29: +8 kunci salinan sosial mesra-pelaku merentas 4 bahasa —
    //   Reaction/Comment/Reply/Repost/Quote BodyWithActor + Mention
    //   Title/Body/BodyWithActor (nama pelaku sebenar untuk semua jenis sosial).
    // PHASE 1C-A1: +2 kunci status akaun (accountSuspendedTitle/Body) untuk
    //   penguatkuasaan penggantungan akaun sisi-app merentas 4 bahasa.
    // REKONSILIASI UI/WAVE3: +51 kunci. Ledger ini KESATUAN dua generasi —
    //   tiada kunci digugurkan dari mana-mana sisi. Dari WAVE3: restoran
    //   kanonikal / Restaurant Profile V2, ikut restoran, komen menu, Merchant
    //   Center, dmLoadError, purchaseUnavailable, notificationComment*.
    //   Dari baseline UI diluluskan: tetapan notifikasi, penapis Activity,
    //   check-in, undian suapan, hero tempatan mengikut negeri.
    // WAVE 4 Commercial Tools: +44 kunci promosi (permukaan peniaga,
    //   status, jenis tawaran, kad awam) merentas 4 bahasa.
    // FEED MAKAN: +1 kunci (feedUnavailable) merentas 4 bahasa — bacaan feed
    //   yang GAGAL kini mempunyai ayatnya sendiri dan tidak lagi meminjam
    //   profileError ("Profile tak dapat dibuka.") atau disalah-lapor
    //   sebagai keadaan kosong.
    // TAB GRUP: +1 kunci (groupsUnavailable) merentas 4 bahasa - senarai grup
    //   yang GAGAL dibaca kini mempunyai ayatnya sendiri dan tidak lagi
    //   berpura-pura "anda tiada grup".
    // KELAS D: +1 kunci (sectionLoadFailed) merentas 4 bahasa - tab Undian
    //   dan Ahli grup, tetapan grup, Meal Wallet, sheet taxonomy dan Fit yang
    //   GAGAL dibaca kini berkata begitu, bukannya menunjukkan senarai kosong,
    //   RM0, sifar, atau (tab Ahli) "Profile tak dapat dibuka".
    // WAVE 4A: +2 kunci (placesEmptyAreaTitle, placesUnavailableTitle)
    //   merentas 4 bahasa - "tiada restoran di kawasan ini" dan "tidak dapat
    //   memuatkan restoran sekarang" kini ayat berasingan yang JUJUR. Sebelum
    //   ini kedua-dua keadaan digantikan dengan sepuluh restoran REKAAN.
    // First iOS release: +1 native Apple sign-in label in all four languages.
    // DATA SENDIRI: +124 kunci merentas 4 bahasa - peta data sendiri (24),
    //   simpanan kedai dan pautan (43), kategori harga (4), serta syor
    //   komuniti, navigasi dan panduan simpan (53).
    // Sumber data terbuka: +2 kunci (ownMapUnverified, ownMapUnverifiedNote)
    //   merentas 4 bahasa.
    // Waktu kedai: +43 kunci (panel, borang, nama hari dan mesej ralat), dan
    //   -1 (ownMapHours, diganti oleh panel itu) merentas 4 bahasa.
    // Tengah malam: +12 kunci (tajuk, pengenalan, bukti waktu, kiraan, kosong,
    //   lokasi, bantuan dan nota peta) merentas 4 bahasa.
    // Tambah kedai: +52 kunci (borang, kiriman saya dan kelulusan) merentas
    //   4 bahasa.
    // Kedai OpenStreetMap: +1 kunci (hoursFromOsm) merentas 4 bahasa.
    // WAKTU MAKAN: +12 kunci (Sarapan, Tengah hari, hari ini/esok) merentas
    //   4 bahasa.
    // Kad leret dan enjin selera: +27 kunci (leret, sebab padanan, tiada kad dan
    //   apa yang dipelajari) merentas 4 bahasa.
    // Pilih kawasan seluruh negara: +2 kunci (carian pekan) merentas 4 bahasa.
    // Explore baharu + gambar hiasan: +25 kunci (6 teks, 19 jenis makanan)
    //   merentas 4 bahasa.
    // Feed Makan: +50 kunci (carian, halaman siaran, balasan, berdekatan)
    //   merentas 4 bahasa.
    // Avatar makanan, bentuk spin dan dinding grup: +68 kunci merentas 4 bahasa.
    // Coach Fit dan Coach Makanan: +190 kunci merentas 4 bahasa.
    // Kiraan kalori, log pinggan, pelan 7 hari dan hub Pro: +121 kunci merentas
    //   4 bahasa.
    // 0.2.8: +33 menu ikut sukan dan nota diet.
    // 0.2.9: +363 bagi 30 sukan baharu, +32 carian sukan dan pelan 90 hari.
    // 0.3.0: +62 badge (nama, cara dan unit bagi 12 badge, tiga peringkat).
    // 0.3.1: +5 badge khas 1,000 ulasan.
    // 0.3.2: +38 ulasan kedai dalam Supabase sendiri.
    // Halal, alamat anggaran dan kedai yang belum lengkap: +41; permulaan tiga
    //   soalan: +3.
    // App Store: +9 langganan, izin AI dan sumber kiraan; -1 kunci tidak terpakai.
    // Threads dan kupon pada pelayan sendiri, termasuk skrin pentadbir: +42.
    // Imbasan makanan dalam telefon: +5 (termasuk lesen), dan -25 kunci
    //   imbasan lama.
    expect(msKeys, hasLength(3206));
    final placeholder = RegExp(r'\{[^}]+\}');
    final msValues = AppLocalizations.valuesForTesting(const Locale('ms'));
    for (final language in ['en', 'zh', 'ta']) {
      final locale = Locale(language);
      expect(AppLocalizations.keysForTesting(locale), equals(msKeys),
          reason: 'set kunci $language mesti sepadan dengan ms');
      final values = AppLocalizations.valuesForTesting(locale);
      for (final key in msKeys) {
        expect(
            placeholder
                .allMatches(values[key]!)
                .map((m) => m.group(0))
                .toList(),
            equals(placeholder
                .allMatches(msValues[key]!)
                .map((m) => m.group(0))
                .toList()),
            reason: 'parameter $key tidak sepadan untuk $language');
      }
    }
  });

  // Regresi ISSUE 001.2: 55 kunci Fit ISSUE 001.1 pernah dimasukkan ke dalam
  // blok locale yang salah (en menyimpan salinan Cina, zh menyimpan Tamil, ta
  // menyimpan English). Ujian parity lama terlepas kerana zh != en kekal benar
  // walaupun nilainya berputar. Semakan skrip ini menangkap kelas pepijat itu.
  test('l10n: nilai berada dalam blok locale yang betul (semakan skrip)', () {
    final cjk = RegExp(r'[一-鿿]');
    final tamil = RegExp(r'[஀-௿]');

    final en = AppLocalizations.valuesForTesting(const Locale('en'));
    for (final entry in en.entries) {
      expect(cjk.hasMatch(entry.value), isFalse,
          reason: 'nilai en ${entry.key} mengandungi aksara Cina');
      expect(tamil.hasMatch(entry.value), isFalse,
          reason: 'nilai en ${entry.key} mengandungi aksara Tamil');
    }

    final zh = AppLocalizations.valuesForTesting(const Locale('zh'));
    for (final entry in zh.entries) {
      expect(tamil.hasMatch(entry.value), isFalse,
          reason: 'nilai zh ${entry.key} mengandungi aksara Tamil');
    }

    final ta = AppLocalizations.valuesForTesting(const Locale('ta'));
    for (final entry in ta.entries) {
      expect(cjk.hasMatch(entry.value), isFalse,
          reason: 'nilai ta ${entry.key} mengandungi aksara Cina');
    }

    final ms = AppLocalizations.valuesForTesting(const Locale('ms'));
    for (final entry in ms.entries) {
      expect(cjk.hasMatch(entry.value), isFalse,
          reason: 'nilai ms ${entry.key} mengandungi aksara Cina');
      expect(tamil.hasMatch(entry.value), isFalse,
          reason: 'nilai ms ${entry.key} mengandungi aksara Tamil');
    }
  });

  test('l10n: salinan sistem Melayu tidak menggunakan istilah tidak formal',
      () {
    final values = AppLocalizations.valuesForTesting(const Locale('ms'));
    final informal = RegExp(r'\b(?:kau|korang)\b', caseSensitive: false);
    for (final entry in values.entries) {
      expect(entry.value, isNot(matches(informal)),
          reason: '${entry.key} masih menggunakan salinan tidak formal');
    }
  });

  // ISSUE 001.3: bukti positif penghalaan - kunci Fit + Sport Mood zh/ta
  // MESTI mengandungi skrip bahasa masing-masing (bukan sekadar "tidak
  // sama dengan English"). Tajuk Sport Mood dikecualikan kerana istilah
  // teknikal/jenama (cth 'MMA Hybrid', '5KM Prep') sengaja dikekalkan.
  test('l10n: kunci Fit zh/ta diselesaikan dari peta skrip yang betul', () {
    final cjk = RegExp(r'[一-鿿]');
    final tamil = RegExp(r'[஀-௿]');
    final zh = AppLocalizations.valuesForTesting(const Locale('zh'));
    final ta = AppLocalizations.valuesForTesting(const Locale('ta'));

    final routedKeys = <String>[
      // 55 kunci Fit ISSUE 001.1 (senarai dikunci di atas).
      ...completedFitKeys,
      // Ayat penuh Sport Mood ISSUE 001.2.
      for (final key in AppLocalizations.keysForTesting(const Locale('ms')))
        if (key.startsWith('sportMood') &&
            (key.endsWith('Purpose') || key.endsWith('FoodFocus')))
          key,
      'fitCoachNoteFatLoss',
      'fitCoachNoteRestDay',
      'legalMalayOnlyNotice',
    ];
    expect(routedKeys.length, greaterThan(110));

    for (final key in routedKeys) {
      expect(cjk.hasMatch(zh[key]!), isTrue,
          reason: 'nilai zh $key tiada aksara Cina - mungkin salah halaman');
      expect(tamil.hasMatch(ta[key]!), isTrue,
          reason: 'nilai ta $key tiada aksara Tamil - mungkin salah halaman');
    }
  });

  // ISSUE 001.3: tiada nilai memulangkan nama kuncinya sendiri.
  test('l10n: tiada nilai sama dengan nama kunci', () {
    for (final code in ['ms', 'en', 'zh', 'ta']) {
      final values = AppLocalizations.valuesForTesting(Locale(code));
      for (final entry in values.entries) {
        expect(entry.value, isNot(entry.key),
            reason: '$code ${entry.key} memulangkan kuncinya sendiri');
        expect(entry.value.trim(), isNotEmpty,
            reason: '$code ${entry.key} kosong');
      }
    }
  });
}
