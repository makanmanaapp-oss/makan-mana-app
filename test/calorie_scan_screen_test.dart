import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/entitlement/entitlement.dart';
import 'package:makan_mana/core/entitlement/plan_tier.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/coach/foods.dart';
import 'package:makan_mana/features/fit/fit_log_sheets.dart';
import 'package:makan_mana/features/fit/fit_models.dart';
import 'package:makan_mana/features/fit/fit_providers.dart';
import 'package:makan_mana/features/fit/fit_service.dart';
import 'package:makan_mana/features/pro/calorie_scan_screen.dart';
import 'package:makan_mana/features/pro/food_eye/food_eye.dart';
import 'package:makan_mana/repositories/event_repository.dart';

/// Skrin imbasan: kenal makanan, tanda apa yang dimakan, rekod.
class _Fit extends FitService {
  _Fit()
      : super(
          firebaseReady: false,
          uid: '',
          plan: 'pro',
          languageCode: 'ms',
          events: EventRepository(firebaseReady: false),
        );

  final saved = <(List<Portion>, String)>[];
  bool works = true;
  int removed = 0;

  @override
  List<Map<String, dynamic>>? logPlate(List<Portion> items,
      {required String mealTime, String source = 'quick_log', DateTime? day}) {
    if (!works) return null;
    saved.add((items, source));
    return FitService.plateLogs(items, mealTime: mealTime, source: source);
  }

  @override
  void removeMeals(Iterable<Map<String, dynamic>> logs) =>
      removed += logs.length;
}

class _Eye implements FoodReader {
  _Eye(this.answer);

  FutureOr<FoodLook> Function() answer;
  int reads = 0;

  @override
  Future<FoodLook> read(Uint8List photo) async {
    reads++;
    return answer();
  }
}

List<Food> _foods(String ids) =>
    [for (final id in ids.split(' ')) foodById(id)!];

final _look = FoodLook(isFood: true, guesses: [
  _foods('nasi_lemak_bungkus nasi_lemak_ayam nasi_lemak'),
  _foods('nasi_goreng_biasa'),
  _foods('teh_tarik_satu teh_tarik_kurang_manis'),
  _foods('roti_canai'),
  _foods('mi_wantan'),
  _foods('laksa_lemak'),
  _foods('pho_daging'),
]);

void main() {
  final ms = AppLocalizations(const Locale('ms'));
  const photo = 'test/fixtures/food_eye_pattern.png';

  Future<_Fit> open(
    WidgetTester t,
    _Eye eye, {
    String language = 'ms',
    Size size = const Size(390, 1600),
    double scale = 1,
    bool dark = false,
    PlanTier plan = PlanTier.pro,
  }) async {
    const picker = MethodChannel('plugins.flutter.io/image_picker');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        picker, (_) async => File(photo).absolute.path);
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(picker, null));
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    final fit = _Fit();
    await t.pumpWidget(ProviderScope(
      overrides: [
        entitlementProvider.overrideWithValue(Entitlement(plan)),
        foodReaderProvider.overrideWithValue(eye),
        fitServiceProvider.overrideWithValue(fit),
        fitDayProvider.overrideWithValue(DateTime(2026, 6, 10)),
        fitProfileProvider.overrideWith((ref) => Stream.value(null)),
        nutritionTargetsProvider.overrideWithValue(null),
        recentMealLogsProvider.overrideWith((ref) => Stream.value(const [])),
        todayMetricsProvider
            .overrideWith((ref) => Stream.value(const DailyMetrics())),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data:
              MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const CalorieScanScreen(),
      ),
    ));
    await t.pump();
    return fit;
  }

  /// Fail gambar dibaca di luar masa palsu ujian.
  Future<void> shoot(WidgetTester t) async {
    final l = AppLocalizations.of(t.element(find.byType(Scaffold).first));
    final button = find.text(l.t('gallery'));
    if (button.evaluate().isEmpty) {
      await t.scrollUntilVisible(button, 120,
          scrollable: find.byType(Scrollable).first);
    }
    await t.ensureVisible(button);
    await t.pump();
    await t.runAsync(() async {
      await t.tap(button);
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Finder add(String food) => find.text(foodById(food)!.nameFor('ms'));

  testWidgets('tanda dua makanan, tukar jenis, ubah bahagian, rekod',
      (t) async {
    final fit = await open(t, _Eye(() => _look));
    expect(find.text(ms.t('scanPrivate')), findsOneWidget);
    await shoot(t);

    // Tiada apa-apa dipilih bagi pihak pengguna.
    expect(find.text(ms.t('scanWhich')), findsOneWidget);
    expect(find.byType(PlatePanel), findsNothing);
    expect(add('laksa_lemak'), findsNothing);

    await tap(t, add('nasi_lemak_bungkus'));
    await tap(t, add('nasi_lemak_ayam'));
    await tap(t, add('teh_tarik_satu').first);
    await tap(t, find.byIcon(Icons.remove_circle_outline).last);
    final want = foodById('nasi_lemak_ayam')!.calories +
        Portion(foodById('teh_tarik_satu')!, 0.5).calories;
    await tap(t, find.textContaining('$want').last);

    final (items, source) = fit.saved.single;
    expect({for (final i in items) i.food.id: i.amount},
        {'nasi_lemak_ayam': 1.0, 'teh_tarik_satu': 0.5});
    expect(source, 'photo_scan');
    // Pinggan kosong selepas direkod, jadi tidak boleh direkod dua kali.
    expect(find.byType(PlatePanel), findsNothing);
    await tap(t, find.text(ms.t('fitUndo')));
    expect(fit.removed, 2);
  });

  testWidgets('rekod yang gagal tidak menghilangkan pilihan', (t) async {
    final fit = await open(t, _Eye(() => _look));
    fit.works = false;
    await shoot(t);
    await tap(t, add('nasi_goreng_biasa'));
    await tap(t,
        find.textContaining('${foodById('nasi_goreng_biasa')!.calories}').last);
    expect(find.text(ms.t('fitLogFailed')), findsOneWidget);
    expect(find.byType(PlatePanel), findsOneWidget);
  });

  testWidgets('tekaan lain dan senarai membawa pilihan yang sama', (t) async {
    final fit = await open(t, _Eye(() => _look));
    await shoot(t);
    await tap(t, find.text(ms.t('scanMore')));
    await tap(t, add('laksa_lemak'));
    await tap(t, find.text(ms.t('scanWrong')));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(PlatePanel), findsNWidgets(2));
    await tap(
        t, find.textContaining('${foodById('laksa_lemak')!.calories}').last);
    await t.pump(const Duration(milliseconds: 500));
    expect(fit.saved.single.$1.single.food.id, 'laksa_lemak');
    expect(find.byType(PlatePanel), findsNothing);
  });

  testWidgets('bukan makanan dan gagal dibaca', (t) async {
    final eye = _Eye(() => FoodLook(isFood: false, guesses: _look.guesses));
    await open(t, eye);
    await shoot(t);
    expect(find.text(ms.t('scanNoFood')), findsOneWidget);
    expect(find.text(ms.t('scanWhich')), findsNothing);
    expect(find.text(ms.t('logBackToList')), findsOneWidget);

    eye.answer = () => throw StateError('model');
    await shoot(t);
    expect(find.text(ms.t('scanFailed')), findsOneWidget);
    eye.answer = () => _look;
    await tap(t, find.text(ms.t('retry')));
    expect(find.text(ms.t('scanWhich')), findsOneWidget);
    expect(eye.reads, 3);
  });

  testWidgets('pelan lain melihat tawaran, bukan kamera', (t) async {
    await open(t, _Eye(() => _look), plan: PlanTier.plus);
    expect(find.text(ms.t('gallery')), findsNothing);
    expect(find.text(ms.t('upgradePro')), findsOneWidget);
  });

  for (final language in ['ms', 'en', 'zh', 'ta']) {
    testWidgets('muat pada telefon kecil, teks besar: $language', (t) async {
      await open(t, _Eye(() => _look),
          language: language,
          size: const Size(320, 640),
          scale: 1.6,
          dark: language == 'ta');
      expect(t.takeException(), isNull);
      await shoot(t);
      final row = find.byKey(const ValueKey('guess0'));
      await t.scrollUntilVisible(row, 120,
          scrollable: find.byType(Scrollable).first);
      await tap(t, row);
      expect(find.byType(PlatePanel), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }
}
