import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/entitlement/entitlement.dart';
import 'package:makan_mana/core/entitlement/plan_tier.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/coach/coach_providers.dart';
import 'package:makan_mana/features/coach/coach_text.dart';
import 'package:makan_mana/features/coach/foods.dart';
import 'package:makan_mana/features/fit/energy_card.dart';
import 'package:makan_mana/features/fit/energy_trend.dart';
import 'package:makan_mana/features/fit/fit_log_sheets.dart';
import 'package:makan_mana/features/fit/fit_models.dart';
import 'package:makan_mana/features/fit/fit_providers.dart';
import 'package:makan_mana/features/fit/fit_service.dart';
import 'package:makan_mana/features/pro/food_coach.dart';
import 'package:makan_mana/features/pro/meal_plan_screen.dart';
import 'package:makan_mana/features/pro/pro_hub_screen.dart';
import 'package:makan_mana/features/pro/pro_providers.dart';
import 'package:makan_mana/features/pro/weekly_report_screen.dart';
import 'package:makan_mana/models/places_outcome.dart';
import 'package:makan_mana/repositories/event_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

const _profile = FitnessProfile(
  heightCm: 170,
  weightKg: 78,
  age: 30,
  gender: 'male',
  mainGoal: 'fatLoss',
  fitnessLevel: 'beginner',
  preferredTrainingDays: ['mon', 'wed', 'fri'],
);
final _targets = NutritionTargets.fromProfile(_profile);
final _today = DateTime(2026, 6, 10);
final _ms = AppLocalizations(const Locale('ms'));

List<Map<String, dynamic>> _logs() => [
      for (var d = 0; d < 6; d++)
        for (final (slot, ids) in [
          ('breakfast', ['nasi_lemak', 'telur_roti']),
          ('lunch', ['nasi_kandar']),
        ])
          {
            'id': '$d$slot',
            'date': FitService.dateKey(DateTime(2026, 6, 10 - d)),
            ...FitService.plateLogs(
                    [for (final i in ids) Portion(foodById(i)!)],
                    mealTime: slot, source: 'quick_log')
                .first,
          },
    ];

const _ready = EnergyTrend(
  foodDays: 21,
  weighIns: 7,
  spanDays: 24,
  averageIntake: 1980,
  kgPerWeek: -0.6,
  formula: 2380,
  estimate: 2560,
);

/// Tulisan yang diminta oleh helaian, tanpa pangkalan data.
class _FakeFit extends FitService {
  _FakeFit()
      : super(
          firebaseReady: false,
          uid: '',
          plan: 'pro',
          languageCode: 'ms',
          events: EventRepository(firebaseReady: false),
        );

  final saved = <(List<Portion>, String, DateTime?)>[];
  Map<String, dynamic>? manual;
  int removed = 0;
  double? factor;

  @override
  List<Map<String, dynamic>>? logPlate(List<Portion> items,
      {required String mealTime, String source = 'quick_log', DateTime? day}) {
    saved.add((items, mealTime, day));
    return FitService.plateLogs(items, mealTime: mealTime, source: source);
  }

  @override
  List<Map<String, dynamic>>? logMeal({
    required String menuName,
    required int calories,
    required int proteinG,
    required int carbsG,
    required int fatG,
    required String source,
    String? placeId,
    String? placeName,
    bool isHealthy = true,
    bool sugaryDrink = false,
    bool isDrink = false,
    String mealTime = 'lunch',
    String? notes,
    DateTime? day,
  }) {
    manual = {
      'menuName': menuName,
      'caloriesEstimate': calories,
      'mealTime': mealTime
    };
    return [manual!];
  }

  @override
  void removeMeals(Iterable<Map<String, dynamic>> logs) =>
      removed += logs.length;

  @override
  void useEnergyFactor(double factor) => this.factor = factor;
}

Future<_FakeFit> _open(
  WidgetTester tester,
  Widget screen, {
  String language = 'ms',
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  PlanTier plan = PlanTier.pro,
  FitnessProfile? profile = _profile,
  EnergyTrend? trend = _ready,
  List<Map<String, dynamic>>? logs,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final fit = _FakeFit();
  final all = logs ?? _logs();
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => screen),
    GoRoute(
        path: '/fit/onboarding',
        builder: (_, __) => const Scaffold(body: Text('profil fit'))),
    GoRoute(
        path: '/pro/scan',
        builder: (_, __) => const Scaffold(body: Text('imbas'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      entitlementProvider.overrideWithValue(Entitlement(plan)),
      userPlanProvider.overrideWith((ref) => Stream.value(plan.id)),
      nearbyPlacesProvider
          .overrideWith((ref) async => const PlacesOutcome.emptyArea()),
      coachShopsProvider.overrideWith((ref) async => const []),
      fitServiceProvider.overrideWithValue(fit),
      fitDayProvider.overrideWithValue(_today),
      fitProfileProvider.overrideWith((ref) => Stream.value(profile)),
      todayMetricsProvider.overrideWith((ref) => Stream.value(
          const DailyMetrics(
              caloriesIn: 740, proteinG: 26, carbsG: 90, mealCount: 1))),
      recentMealLogsProvider.overrideWith((ref) => Stream.value(all)),
      todayMealLogsProvider.overrideWith((ref) => Stream.value([
            for (final x in all)
              if (x['date'] == FitService.dateKey(_today)) x
          ])),
      recentMetricsProvider.overrideWith((ref) async => [
            for (var d = 28; d >= 1; d--)
              (
                DateTime(2026, 6, 10 - d),
                DailyMetrics(
                    caloriesIn: 1900, mealCount: 3, workoutCompleted: d.isEven)
              )
          ]),
      energyTrendProvider.overrideWithValue(trend),
      ownWeeklyBudgetProvider.overrideWithValue(150),
      foodHistoryProvider.overrideWith((ref) async {
        final (:now, :before) = splitFoodWeeks(
            mergeFoodMoments(meals: const [], logs: all, expenses: const []),
            _today);
        return FoodHistory(now: now, before: before);
      }),
    ],
    child: MaterialApp.router(
      routerConfig: router,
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
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
    ),
  ));
  // Pelan, profil dan rekod dimuat berturutan.
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  return fit;
}

/// Butang yang membuka satu helaian.
class _Opener extends ConsumerWidget {
  const _Opener(this.open);

  final void Function(BuildContext context, WidgetRef ref) open;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        body: Center(
          child: FilledButton(
              onPressed: () => open(context, ref), child: const Text('buka')),
        ),
      );
}

final _mealSheet = _Opener((c, ref) => showMealLogSheet(c, ref));
final _mathSheet = _Opener((c, ref) => showEnergyMath(
    c,
    _profile.withEnergyFactor(1.08),
    NutritionTargets.fromProfile(_profile.withEnergyFactor(1.08),
        trainingDay: false)));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _show(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 160,
      scrollable: find.byType(Scrollable).first);
  await tester.pump(const Duration(milliseconds: 100));
}

final _raw =
    RegExp(r'^(en|tr|cf|mp|hub|log|food|fit|meal|slot|scan|coach)[A-Z]\w*$');

void _clean(WidgetTester tester, String tag) {
  expect(tester.takeException(), isNull, reason: tag);
  for (final t in tester.widgetList<Text>(find.byType(Text))) {
    expect(t.data ?? '', isNot(matches(_raw)), reason: tag);
    expect(t.data ?? '', isNot(contains('{')), reason: tag);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  for (final (size, scale) in const [
    (Size(320, 640), 1.0),
    (Size(360, 800), 1.3),
    (Size(412, 892), 1.0),
  ]) {
    for (final language in ['ms', 'en', 'zh', 'ta']) {
      for (final dark in [false, true]) {
        final tag = '$language ${size.width.toInt()} @$scale '
            '${dark ? 'gelap' : 'terang'}';
        for (final (name, screen, sheet) in [
          ('Hub Pro', const ProHubScreen(), false),
          ('Pelan makan', const MealPlanScreen(), false),
          ('Laporan', const WeeklyReportScreen(), false),
          (
            'Kad sasaran',
            const Scaffold(
                body: SingleChildScrollView(child: EnergyTrendCard())),
            false
          ),
          ('Cara kiraan', _mathSheet, true),
          ('Log makanan', _mealSheet, true),
        ]) {
          testWidgets('$name $tag', (tester) async {
            await _open(tester, screen,
                language: language, size: size, scale: scale, dark: dark);
            if (sheet) await _tap(tester, find.text('buka'));
            if (name == 'Log makanan') {
              // Pinggan berisi: panel bawah paling tinggi dan paling sempit.
              await _tap(tester, find.byIcon(Icons.add_circle_outline).first);
              _clean(tester, '$name $tag panel');
              // Senarai mesti masih kelihatan di atas panel.
              expect(tester.getSize(find.byType(ListView)).height,
                  greaterThan(size.height * 0.3),
                  reason: tag);
              await tester.drag(find.byType(ListView), const Offset(0, -220));
              await tester.pump(const Duration(milliseconds: 100));
              await _tap(tester, find.byIcon(Icons.add_circle_outline).first);
            }
            for (var i = 0; i < 7; i++) {
              _clean(tester, '$name $tag $i');
              await tester.drag(
                  sheet
                      ? find.byType(Scrollable).last
                      : find.byType(Scrollable).first,
                  const Offset(0, -500),
                  warnIfMissed: false);
              await tester.pump(const Duration(milliseconds: 60));
            }
            _clean(tester, '$name $tag hujung');
          });
        }
      }
    }
  }

  group('Log makanan', () {
    testWidgets('satu pinggan: tambah, ubah bahagian, rekod, batal',
        (tester) async {
      final fit = await _open(tester, _mealSheet);
      await _tap(tester, find.text('buka'));
      // "Kerap dimakan" dibuka dahulu kerana ada tabiat.
      expect(find.text(_ms.t('logUsual')), findsOneWidget);
      final add = find.byTooltip(
          CoachText('logAdd', {'name': foodById('nasi_kandar')!.names.first})
              .of(_ms));
      await _tap(tester, add);
      final more = find.byTooltip(
          CoachText('logMore', {'name': foodById('nasi_kandar')!.names.first})
              .of(_ms));
      await _tap(tester, more);
      final kcal = (foodById('nasi_kandar')!.calories * 1.5).round();
      final save =
          find.text(CoachText('logSave', {'n': coachNumber(kcal)}).of(_ms));
      expect(save, findsOneWidget);
      final left = _targets.calories - 740 - kcal;
      expect(
          find.text(CoachText(left >= 0 ? 'logLeftAfter' : 'logOverAfter',
              {'n': coachNumber(left.abs())}).of(_ms)),
          findsOneWidget);
      await _tap(tester, save);
      expect(fit.saved.single.$1.single.food.id, 'nasi_kandar');
      expect(fit.saved.single.$1.single.amount, 1.5);
      expect(fit.saved.single.$3, isNull);
      await _tap(tester, find.text(_ms.t('fitUndo')));
      expect(fit.removed, 1);
    });

    testWidgets('cari, tukar kepada yang lebih ringan', (tester) async {
      final fit = await _open(tester, _mealSheet);
      await _tap(tester, find.text('buka'));
      await tester.enterText(find.byType(TextField).first, 'nasi kandar');
      await tester.pump(const Duration(milliseconds: 100));
      await _tap(tester, find.byIcon(Icons.add_circle_outline).first);
      expect(fit.saved, isEmpty);
      await _tap(tester, find.byIcon(Icons.swap_horiz));
      await _tap(tester, find.textContaining('Rekod '));
      expect(fit.saved.single.$1.single.food.id, foodById('nasi_kandar')!.swap);
    });

    testWidgets('semalam dan waktu makan lain', (tester) async {
      final fit = await _open(tester, _mealSheet);
      await _tap(tester, find.text('buka'));
      await _tap(tester, find.byTooltip(_ms.t('logDayPick')));
      await _tap(tester, find.text(_ms.t('logYesterday')).last);
      await _tap(tester, find.byTooltip(_ms.t('logSlotPick')));
      await _tap(tester, find.text(_ms.t('mealSupper')).last);
      await _tap(tester, find.byIcon(Icons.add_circle_outline).first);
      // Baki hari ini tidak berkaitan dengan makanan semalam.
      expect(find.textContaining('Baki hari ini'), findsNothing);
      await _tap(tester, find.textContaining('Rekod '));
      expect(fit.saved.single.$2, 'supper');
      expect(FitService.dateKey(fit.saved.single.$3!), '20260609');
    });

    testWidgets('tiada dalam senarai: isi sendiri dengan nama itu',
        (tester) async {
      final fit = await _open(tester, _mealSheet);
      await _tap(tester, find.text('buka'));
      await tester.enterText(find.byType(TextField).first, 'xyzabc');
      await tester.pump(const Duration(milliseconds: 100));
      await _tap(tester, find.text(_ms.t('logTypeThis')));
      expect(find.text('xyzabc'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), '350');
      await _show(tester, find.text(_ms.t('fitSaveLog')));
      await _tap(tester, find.text(_ms.t('fitSaveLog')));
      expect(fit.manual!['menuName'], 'xyzabc');
      expect(fit.manual!['caloriesEstimate'], 350);
    });

    testWidgets('bawah 18 tahun tidak disuruh mengurangkan makanan',
        (tester) async {
      await _open(tester, _mealSheet, profile: _profile.copyWith(age: 16));
      await _tap(tester, find.text('buka'));
      await tester.enterText(find.byType(TextField).first, 'nasi kandar');
      await tester.pump(const Duration(milliseconds: 100));
      await _tap(tester, find.byIcon(Icons.add_circle_outline).first);
      expect(find.byIcon(Icons.swap_horiz), findsNothing);
    });
  });

  group('Sasaran ikut badan', () {
    const card =
        Scaffold(body: SingleChildScrollView(child: EnergyTrendCard()));

    testWidgets('guna sasaran baharu', (tester) async {
      final fit = await _open(tester, card);
      final n = NutritionTargets.fromProfile(
              _profile.withEnergyFactor(_ready.factor!))
          .calories;
      await _tap(
          tester, find.text(CoachText('trUse', {'n': coachNumber(n)}).of(_ms)));
      expect(fit.factor, _ready.factor);
    });

    testWidgets('belum cukup: tunjuk apa yang kurang, tiada tawaran',
        (tester) async {
      await _open(tester, card,
          trend: const EnergyTrend(foodDays: 6, weighIns: 5, spanDays: 9));
      expect(find.text('6/$kTrendFoodDays'), findsOneWidget);
      expect(find.text('$kTrendWeighIns/$kTrendWeighIns'), findsOneWidget);
      expect(find.text('9/$kTrendSpan'), findsOneWidget);
      expect(find.textContaining('Guna sasaran'), findsNothing);
    });

    testWidgets('boleh kembali kepada formula', (tester) async {
      final fit =
          await _open(tester, card, profile: _profile.withEnergyFactor(1.08));
      await _tap(tester, find.text(_ms.t('trReset')));
      expect(fit.factor, 1);
    });
  });

  group('Pelan makan', () {
    testWidgets('disimpan, ditukar, dan dibuka semula sama', (tester) async {
      await _open(tester, const MealPlanScreen(), logs: const []);
      final before = _prefs.getString('mealPlan_');
      expect(before, isNotNull);
      final change = find.byIcon(Icons.swap_horiz);
      await tester.ensureVisible(change.first);
      await _tap(tester, change.first);
      final after = _prefs.getString('mealPlan_');
      expect(after, isNot(before));
      await tester.pumpWidget(const SizedBox());
      await _open(tester, const MealPlanScreen(), logs: const []);
      expect(_prefs.getString('mealPlan_'), after);
    });

    testWidgets('bukan Pro: satu contoh sahaja, tiada apa disimpan',
        (tester) async {
      await _open(tester, const MealPlanScreen(), plan: PlanTier.free);
      expect(find.text(_ms.t('mpPreviewLocked')), findsOneWidget);
      expect(find.byIcon(Icons.swap_horiz), findsNothing);
      expect(_prefs.getString('mealPlan_'), isNull);
    });
  });

  group('Hub Pro', () {
    testWidgets('baki hari ini dan ringkasan 28 hari', (tester) async {
      await _open(tester, const ProHubScreen());
      expect(
          find.textContaining(coachNumber(_targets.calories - 740),
              findRichText: true),
          findsWidgets);
      await _show(tester, find.text('28/28'));
      expect(find.text('1,900 kcal'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
    });

    testWidgets('tanpa profil Fit: diajak mengisi', (tester) async {
      await _open(tester, const ProHubScreen(), profile: null, trend: null);
      await _tap(tester, find.text(_ms.t('hubSetFit')));
      expect(find.text('profil fit'), findsOneWidget);
    });

    testWidgets('bukan Pro tidak melihat kad peribadi', (tester) async {
      await _open(tester, const ProHubScreen(), plan: PlanTier.free);
      expect(find.text(_ms.t('hubLog')), findsNothing);
      expect(find.text(_ms.t('hubMonth')), findsNothing);
    });
  });
}
