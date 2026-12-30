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
import 'package:makan_mana/features/coach/dish_card.dart';
import 'package:makan_mana/features/fit/fit_providers.dart';
import 'package:makan_mana/features/pro/coach_screen.dart';
import 'package:makan_mana/features/pro/food_coach.dart';
import 'package:makan_mana/features/pro/pro_providers.dart';
import 'package:makan_mana/features/pro/weekly_report_screen.dart';
import 'package:makan_mana/features/wallet/wallet_service.dart';
import 'package:makan_mana/models/meal.dart';
import 'package:makan_mana/features/wallet/wallet_models.dart';
import 'package:makan_mana/models/places_outcome.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

final _today = DateTime(2026, 6, 10);
const _shop = 'Restoran Nasi Kandar Penang Asli Seksyen Tujuh Belas';

FoodHistory _full({bool partial = false}) {
  final moments = mergeFoodMoments(
    meals: [
      for (var d = 0; d < 12; d++)
        Meal(
          placeId: 'p1',
          placeNameSnapshot: _shop,
          cuisine: 'Nasi Kandar',
          emoji: '',
          timeSlot: 'supper',
          mealTime: DateTime(2026, 6, 10 - d, 23),
          satisfactionRating: 4,
        ),
    ],
    logs: [
      for (var d = 0; d < 6; d++) ...[
        {
          'id': 'a$d',
          'date': WalletService.dateKey(DateTime(2026, 6, 10 - d)),
          'mealTime': 'supper',
          'menuName': 'Nasi Lemak',
          'isHealthy': false,
        },
        {
          'id': 'b$d',
          'date': WalletService.dateKey(DateTime(2026, 6, 10 - d)),
          'mealTime': 'tea',
          'menuName': 'Teh Tarik',
          'isDrink': true,
          'sugaryDrink': true,
        },
      ],
    ],
    expenses: [
      for (var d = 0; d < 12; d++)
        MealExpense(
          id: 'e$d',
          totalSpend: 38.5,
          dateKey: WalletService.dateKey(DateTime(2026, 6, 10 - d)),
          mealType: 'supper',
        ),
    ],
  );
  final (:now, :before) = splitFoodWeeks(moments, _today);
  return FoodHistory(now: now, before: before, partial: partial);
}

final _empty = FoodHistory(now: FoodWeek(const []), before: FoodWeek(const []));

Future<void> _open(
  WidgetTester tester,
  Widget screen, {
  Future<FoodHistory> Function()? history,
  PlanTier plan = PlanTier.pro,
  String language = 'ms',
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => screen),
    for (final p in ['/meal-wallet/add', '/pro/report', '/pro/meal-plan', '/home'])
      GoRoute(path: p, builder: (_, __) => Scaffold(body: Text('halaman $p'))),
    GoRoute(
        path: '/restaurant/:id',
        builder: (_, s) => Scaffold(body: Text('kedai ${s.pathParameters['id']}'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      entitlementProvider.overrideWithValue(Entitlement(plan)),
      nearbyPlacesProvider
          .overrideWith((ref) async => const PlacesOutcome.emptyArea()),
      coachShopsProvider.overrideWith((ref) async => const []),
      fitProfileProvider.overrideWith((ref) => Stream.value(null)),
      ownWeeklyBudgetProvider.overrideWithValue(150),
      foodHistoryProvider
          .overrideWith((ref) => history == null ? Future.value(_full()) : history()),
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
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _show(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200,
      scrollable: find.byType(Scrollable).first);
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });
  final ms = AppLocalizations(const Locale('ms'));

  for (final (size, scale) in const [
    (Size(320, 640), 1.0),
    (Size(360, 800), 1.3),
    (Size(412, 892), 1.0),
  ]) {
    for (final language in ['ms', 'en', 'zh', 'ta']) {
      for (final dark in [false, true]) {
        final tag = '$language ${size.width.toInt()} @$scale '
            '${dark ? 'gelap' : 'terang'}';
        for (final (name, screen) in const [
          ('Coach', CoachScreen()),
          ('Laporan', WeeklyReportScreen()),
        ]) {
          testWidgets('$name $tag: tiada limpahan atau kunci mentah',
              (tester) async {
            await _open(tester, screen,
                history: () async => _full(partial: true),
                language: language,
                size: size,
                scale: scale,
                dark: dark);
            for (var i = 0; i < 8; i++) {
              expect(tester.takeException(), isNull, reason: '$name $tag $i');
              for (final t in tester.widgetList<Text>(find.byType(Text))) {
                expect(t.data ?? '', isNot(matches(RegExp(r'^cf[A-Z]\w*$'))));
                expect(t.data ?? '', isNot(contains('{')));
              }
              await tester.drag(
                  find.byType(Scrollable).first, const Offset(0, -400),
                  warnIfMissed: false);
              await tester.pump(const Duration(milliseconds: 60));
            }
          });
        }
      }
    }
  }

  testWidgets('nombor minggu ini dan minggu lepas dari rekod sebenar',
      (tester) async {
    await _open(tester, const CoachScreen());
    await _show(tester, find.text('RM269.50'));
    expect(find.text('RM192.50'), findsOneWidget);
    expect(find.text('0/6'), findsOneWidget);
    expect(find.text(ms.t('cfNone')), findsOneWidget);
  });

  testWidgets('"Tunjuk pilihan jimat" menukar soalan dan naik ke jawapan',
      (tester) async {
    await _open(tester, const CoachScreen());
    final chip = find.widgetWithText(ChoiceChip, ms.t('cfAskCheap'));
    expect(tester.widget<ChoiceChip>(chip).selected, isFalse);
    await _show(tester, find.text(ms.t('cfShowCheap')));
    await tester.tap(find.text(ms.t('cfShowCheap')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    expect(find.textContaining('Purata anda RM38.50'), findsOneWidget);
  });

  testWidgets('rekod gagal dibaca: cadangan makan masih ada, boleh cuba lagi',
      (tester) async {
    var fail = true;
    await _open(tester, const CoachScreen(), history: () async {
      if (fail) throw StateError('putus');
      return _full();
    });
    expect(find.byType(DishAdviceList), findsOneWidget);
    expect(find.text(ms.t('coachAteThis')), findsWidgets);
    await _show(tester, find.text(ms.t('retry')));
    expect(find.text(ms.t('cvError')), findsOneWidget);
    fail = false;
    await tester.tap(find.text(ms.t('retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(ms.t('cvError')), findsNothing);
  });

  testWidgets('pengguna baharu: diminta merekod, tiada nombor rekaan',
      (tester) async {
    await _open(tester, const CoachScreen(), history: () async => _empty);
    await _show(tester, find.textContaining('0 hidangan direkod'));
    expect(find.byType(FoodWeekNumbers), findsNothing);
    expect(find.textContaining('RM0'), findsNothing);
  });

  testWidgets('tidak log masuk: rekod gagal diberitahu, bukan pura-pura',
      (tester) async {
    await _open(tester, const CoachScreen());
    await _show(tester, find.text(ms.t('coachAteThis')).first);
    await tester.tap(find.text(ms.t('coachAteThis')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(ms.t('fitLogFailed')), findsOneWidget);
    expect(find.text(ms.t('fitUndo')), findsNothing);
  });

  testWidgets('bukan Pro: pratonton sahaja, rekod tidak dibaca',
      (tester) async {
    var reads = 0;
    for (final screen in const [CoachScreen(), WeeklyReportScreen()]) {
      await _open(tester, screen, plan: PlanTier.free, history: () async {
        reads++;
        return _full();
      });
      expect(find.text(ms.t('upgradePro')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
    expect(reads, 0);
  });

  testWidgets('laporan: kosong, dan tempat kerap membuka kedai',
      (tester) async {
    await _open(tester, const WeeklyReportScreen(),
        history: () async => _empty);
    expect(find.text(ms.t('wrEmpty')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _open(tester, const WeeklyReportScreen());
    await _show(tester, find.text(_shop));
    await tester.tap(find.text(_shop));
    await tester.pumpAndSettle();
    expect(find.text('kedai p1'), findsOneWidget);
  });
}
