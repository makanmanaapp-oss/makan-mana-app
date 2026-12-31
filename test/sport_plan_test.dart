import 'dart:convert';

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
import 'package:makan_mana/core/services/app_prefs.dart';
import 'package:makan_mana/features/coach/dish_advisor.dart';
import 'package:makan_mana/features/coach/dishes.dart';
import 'package:makan_mana/features/coach/foods.dart';
import 'package:makan_mana/features/coach/sport_fuel.dart';
import 'package:makan_mana/features/coach/sport_plan.dart';
import 'package:makan_mana/features/fit/fit_models.dart';
import 'package:makan_mana/features/fit/fit_providers.dart';
import 'package:makan_mana/features/fit/fit_service.dart';
import 'package:makan_mana/features/fit/sport_moods_data.dart';
import 'package:makan_mana/features/fit/sport_picker.dart';
import 'package:makan_mana/features/fit/sport_plan_screen.dart';
import 'package:makan_mana/features/taste/taste_taxonomy.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _start = DateTime(2026, 6, 10); // Rabu

SportPlan _plan(String sport,
        {FoodLimits limits = const FoodLimits(),
        int kcal = 2000,
        int round = 0}) =>
    planSport(
        sportId: sport,
        start: _start,
        limits: limits,
        trainingCalories: kcal,
        restCalories: kcal - 150,
        round: round);

int _kcal(Map<String, Dish> day) =>
    day.values.fold(0, (sum, d) => sum + d.calories);

String _ids(Map<String, Dish> day) => day.values.map((d) => d.id).join(' ');

class _FakeFit extends Fake implements FitService {
  final plates = <(List<Portion>, String)>[];

  @override
  List<Map<String, dynamic>> logPlate(List<Portion> items,
      {required String mealTime, String source = 'quick_log', DateTime? day}) {
    plates.add((items, mealTime));
    return const [
      {'menuName': 'x'}
    ];
  }
}

const _profile = FitnessProfile(
  heightCm: 170,
  weightKg: 72,
  age: 30,
  gender: 'male',
  fitnessLevel: 'beginner',
  mainGoal: 'stayFit',
  selectedSportMood: 'badmintonAgility',
);

late SharedPreferences _prefs;

Future<_FakeFit> _open(
  WidgetTester tester, {
  String language = 'ms',
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  PlanTier plan = PlanTier.pro,
  String? sport,
  FitnessProfile? profile = _profile,
  FoodLimits limits = const FoodLimits(),
  DateTime? today,
  List<Map<String, dynamic>> logs = const [],
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final fit = _FakeFit();
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => SportPlanScreen(sport: sport)),
    GoRoute(
        path: '/paywall',
        builder: (_, __) => const Scaffold(body: Text('halaman langganan'))),
    GoRoute(
        path: '/fit/onboarding',
        builder: (_, __) => const Scaffold(body: Text('halaman profil'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      entitlementProvider.overrideWithValue(Entitlement(plan)),
      fitServiceProvider.overrideWithValue(fit),
      fitFoodLimitsProvider.overrideWithValue(limits),
      fitProfileProvider.overrideWith((ref) => Stream.value(profile)),
      fitDayProvider.overrideWithValue(today ?? _start),
      todayMealLogsProvider.overrideWith((ref) => Stream.value(logs)),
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
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return fit;
}

Finder get _list => find
    .byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical)
    .first;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: _list);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

SportPlan? _saved([String sport = 'badmintonAgility']) {
  final json = AppPrefs(_prefs).sportPlanFor('', sport);
  return json == null ? null : SportPlan.fromJson(jsonDecode(json));
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('Hidangan', () {
    test('lebih 1,000, dengan ID dan nama yang unik dalam setiap bahasa', () {
      expect(kAllDishes.length, greaterThan(1200));
      expect({for (final d in kAllDishes) d.id}, hasLength(kAllDishes.length));
      for (var i = 0; i < 4; i++) {
        expect({for (final d in kAllDishes) d.names[i].toLowerCase()},
            hasLength(kAllDishes.length));
      }
    });

    test('nombor hidangan yang disusun munasabah', () {
      for (final d in kMadeDishes) {
        final macros = d.protein * 4 + d.carbs * 4 + d.fat * 9;
        expect((macros - d.calories).abs(), lessThan(d.calories * 0.16 + 15),
            reason: d.id);
        expect(d.calories, inInclusiveRange(80, 800), reason: d.id);
        expect(d.price, inInclusiveRange(1, 45), reason: d.id);
        expect(d.slots, isNotEmpty);
        expect(d.id.split('-'), contains(d.main));
      }
    });

    test('tanda ramuan ikut nama bahannya', () {
      final marks = {
        RegExp(r'\b(ayam|daging|kambing)\b'): 'meat',
        RegExp(r'\b(ikan|salmon|tuna|sardin)\b'): 'fish',
        RegExp(r'\budang\b'): 'shellfish',
        RegExp(r'\btelur\b'): 'egg',
        RegExp(r'\b(tauhu|tempe|edamame|soya)\b'): 'soy',
        RegExp(r'\b(keju|yogurt|paneer|susu rendah lemak)\b'): 'dairy',
        RegExp(r'\b(mi|roti|capati|naan|oat|wrap|spageti|udon|kuskus)\b'):
            'gluten',
      };
      for (final d in kMadeDishes) {
        final name = d.canonicalName.toLowerCase();
        for (final MapEntry(key: word, value: mark) in marks.entries) {
          // "cendawan tiram" bukan tiram, dan "bebola ikan" memang ikan.
          if (word.hasMatch(name)) {
            expect(d.has, contains(mark), reason: d.canonicalName);
          }
        }
      }
    });

    test('rekod hidangan yang disusun dikenali semula, dengan ID atau nama',
        () {
      for (final d in kMadeDishes) {
        final food = foodById(d.id)!;
        expect(food.calories, d.calories);
        expect(foodByName(d.canonicalName), same(food));
        expect(dishById(d.id), same(d));
      }
    });

    test('tiga cadangan teratas mempunyai lauk yang berlainan', () {
      for (final hour in [8, 13, 20]) {
        final picks = adviseDishes(
                now: DateTime(2026, 6, 10, hour),
                limits: const FoodLimits(),
                caloriesTarget: 2000)
            .picks;
        expect({for (final p in picks) p.dish.main}, hasLength(3));
      }
    });
  });

  group('Pelan 90 hari', () {
    test('setiap sukan: 90 hari yang berlainan, tiada hidangan berulang', () {
      expect(kSportFuel.keys.toSet(), {for (final m in kSportMoods) m.id});
      for (final sport in kSportFuel.keys) {
        final p = _plan(sport);
        expect(p.days, hasLength(kSportPlanDays));
        expect(p.repeatGap, isNull, reason: sport);
        for (final (i, day) in p.days.indexed) {
          expect(day.keys, containsAll(const ['breakfast', 'lunch', 'dinner']));
          for (final MapEntry(key: slot, value: dish) in day.entries) {
            expect(dish.slots, contains(slot));
          }
          final target = p.trains(i) ? 2000 : 1850;
          expect((_kcal(day) - target).abs(), lessThan(target * 0.1),
              reason: '$sport hari ${i + 1}');
        }
      }
    });

    test('dua sukan tidak mendapat menu yang sama', () {
      final plans = [for (final s in kSportFuel.keys) _plan(s)];
      for (final (a, p) in plans.indexed) {
        for (final q in plans.skip(a + 1)) {
          final same = [
            for (var i = 0; i < kSportPlanDays; i++)
              if (_ids(p.days[i]) == _ids(q.days[i])) i
          ];
          expect(same.length, lessThan(5),
              reason: '${p.sportId} dan ${q.sportId}');
        }
      }
    });

    test('lauk tidak berulang pada hari berturut-turut', () {
      for (final sport in kSportFuel.keys) {
        final p = _plan(sport);
        for (var i = 1; i < kSportPlanDays; i++) {
          expect(
              {for (final d in p.days[i].values) d.main}
                  .intersection({for (final d in p.days[i - 1].values) d.main}),
              isEmpty,
              reason: '$sport hari ${i + 1}');
        }
      }
    });

    test('hari latihan: snek ringan sebelum, protein selepas', () {
      for (final MapEntry(key: sport, value: fuel) in kSportFuel.entries) {
        final p = _plan(sport);
        var trained = 0;
        for (final (i, day) in p.days.indexed) {
          if (!p.trains(i)) continue;
          trained++;
          expect(
              suitsTraining(day['dinner']!, (fuel: fuel, time: FuelTime.after)),
              isTrue,
              reason: '$sport hari ${i + 1}: ${day['dinner']!.id}');
          if (day['tea'] case final tea?) {
            expect(
                suitsTraining(tea, (fuel: fuel, time: FuelTime.before)), isTrue,
                reason: '$sport hari ${i + 1}: ${tea.id}');
          }
        }
        expect(trained, fuel == SportFuel.recovery ? 0 : greaterThan(35));
      }
    });

    test('setiap diet dan alahan dihormati sepanjang 90 hari', () {
      for (final limits in [
        for (final o in kDietPatterns) FoodLimits(diets: {o.id}),
        const FoodLimits(allergies: {'peanuts', 'shellfish', 'eggs'}),
        const FoodLimits(diets: {'vegan', 'gluten_free'}),
        const FoodLimits(dislikes: {'tempe'}),
      ]) {
        for (final sport in ['badmintonAgility', 'muscleGain', 'yogaFlow']) {
          final p = _plan(sport, limits: limits);
          for (final day in p.days) {
            expect(day, isNotEmpty);
            expect(day.values.every(limits.allows), isTrue);
          }
          // Jika ada ulangan, jaraknya sekurang-kurangnya beberapa hari.
          expect(p.repeatGap ?? 99, greaterThan(3),
              reason: '$sport ${limits.diets}');
        }
      }
    });

    test('pusingan baharu memberi susunan lain; masukan sama, hasil sama', () {
      final a = _plan('futsal'), b = _plan('futsal', round: 1);
      expect(jsonEncode(_plan('futsal').toJson()), jsonEncode(a.toJson()));
      var same = 0;
      for (var i = 0; i < kSportPlanDays; i++) {
        if (_ids(a.days[i]) == _ids(b.days[i])) same++;
      }
      expect(same, lessThan(5));
    });

    test('disimpan dan dibaca semula; rekod rosak diabaikan', () {
      final p = _plan('silat', round: 2);
      final back = SportPlan.fromJson(jsonDecode(jsonEncode(p.toJson())))!;
      expect(jsonEncode(back.toJson()), jsonEncode(p.toJson()));
      expect(back.days.first.values.first, same(p.days.first.values.first));
      expect(back.round, 2);
      expect(back.indexOf(DateTime(2026, 6, 10, 23, 59)), 0);
      expect(back.indexOf(DateTime(2026, 9, 8)), 90);
      expect(SportPlan.fromJson({'sport': 'silat'}), isNull);
      expect(SportPlan.fromJson({...p.toJson(), 'sport': 'tiada'}), isNull);
      expect(SportPlan.fromJson({...p.toJson(), 'days': []}), isNull);
      expect(SportPlan.fromJson('x'), isNull);
    });

    test('tukar: hidangan baharu, saiz serupa, waktu dan pantang sama', () {
      const limits = FoodLimits(diets: {'vegetarian'});
      final p = _plan('badmintonAgility', limits: limits);
      final old = p.days[4]['lunch']!;
      final other = sportPlanSwap(p, 4, 'lunch', limits)!;
      expect(other.id, isNot(old.id));
      expect(p.dishIds, isNot(contains(other.id)));
      expect(other.slots, contains('lunch'));
      expect(limits.allows(other), isTrue);
      expect(
          (other.calories - old.calories).abs(), lessThan(old.calories * 0.4));
      final next = sportPlanSwap(p, 4, 'lunch', limits, rejected: {other.id})!;
      expect(next.id, isNot(other.id));
      final changed = p.replace(4, 'lunch', other);
      expect(changed.days[4]['lunch'], other);
      expect(changed.days[4]['dinner'], p.days[4]['dinner']);
      expect(changed.days[5], p.days[5]);
    });

    test('diet yang ditukar kemudian: hanya hidangan terlarang diganti', () {
      const limits = FoodLimits(diets: {'vegetarian'});
      final p = _plan('badmintonAgility');
      final now = fitSportPlan(p, limits);
      for (final (i, day) in p.days.indexed) {
        for (final MapEntry(key: slot, value: dish) in day.entries) {
          final after = now.days[i][slot];
          if (limits.allows(dish)) {
            expect(after, dish);
          } else {
            expect(after == null || limits.allows(after), isTrue);
          }
        }
      }
    });

    test('pemakan besar mendapat bahagian yang lebih besar', () {
      final p = _plan('muscleGain', kcal: 3200);
      for (final (i, day) in p.days.indexed) {
        final target = p.trains(i) ? 3200 : 3050;
        final n = sportPlanPortions(day, target);
        final total = day.entries
            .fold(0.0, (sum, e) => sum + e.value.calories * n[e.key]!);
        expect((total - target).abs(), lessThan(target * 0.12),
            reason: 'hari ${i + 1}');
        expect(n.values.every((x) => x >= 1 && x <= 2), isTrue);
      }
      // Sasaran biasa tidak memerlukan pinggan yang lebih besar.
      final usual = _plan('muscleGain');
      expect(sportPlanPortions(usual.days[1], 1850).values.toSet(), {1.0});
    });
  });

  group('Cari sukan', () {
    test('nama dalam bahasa pengguna, Melayu atau Inggeris', () {
      final zh = AppLocalizations(const Locale('zh'));
      List<String> ids(String q) => [for (final m in findSports(zh, q)) m.id];
      expect(ids(''), hasLength(kSportMoods.length));
      expect(ids('sepak takraw'), contains('sepakTakraw'));
      expect(ids('table tennis'), ['tableTennis']);
      expect(ids('  SILAT '), contains('silat'));
      expect(ids(zh.t(sportMoodById('golf').titleKey)), contains('golf'));
      expect(ids('tiada sukan ini'), isEmpty);
    });
  });

  group('Skrin', () {
    testWidgets('pratonton, mula, kemudian hari pertama disimpan',
        (tester) async {
      await _open(tester);
      expect(find.text('Contoh hari pertama', skipOffstage: false),
          findsOneWidget);
      expect(find.textContaining('tiada yang berulang'), findsOneWidget);
      expect(find.text('Hari latihan: Isnin, Rabu, Jumaat'), findsOneWidget);
      expect(_saved(), isNull);
      await _tap(tester, find.text('Mula hari ini'));
      expect(find.text('Hari 1 daripada 90'), findsOneWidget);
      expect(_saved()!.start, _start);
    });

    testWidgets('dibuka semula pada hari yang betul dan boleh dilihat ke depan',
        (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Mula hari ini'));
      await _open(tester, today: DateTime(2026, 6, 21));
      expect(find.text('Hari 12 daripada 90'), findsOneWidget);
      expect(find.text('Ke hari ini'), findsNothing);
      await tester.tap(find.byTooltip('Hari berikutnya'));
      await tester.pumpAndSettle();
      expect(find.text('Hari 13 daripada 90'), findsOneWidget);
      expect(find.text('Saya makan ini', skipOffstage: false), findsNothing);
      await tester.tap(find.text('Ke hari ini'));
      await tester.pumpAndSettle();
      expect(find.text('Hari 12 daripada 90'), findsOneWidget);
    });

    testWidgets('tukar hidangan kekal; hidangan lain tidak berubah',
        (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Mula hari ini'));
      final before = _saved()!;
      final lunch = before.days[0]['lunch']!;
      await _tap(tester, find.byTooltip('Tukar ${lunch.canonicalName}'));
      final after = _saved()!;
      expect(after.days[0]['lunch'], isNot(lunch));
      expect(after.days[0]['dinner'], before.days[0]['dinner']);
      expect(find.text(after.days[0]['lunch']!.canonicalName), findsOneWidget);
    });

    testWidgets('"Saya makan ini" merekod waktu makan itu', (tester) async {
      final fit = await _open(tester);
      await _tap(tester, find.text('Mula hari ini'));
      await _tap(tester, find.text('Saya makan ini').first);
      final (items, slot) = fit.plates.single;
      expect(slot, 'breakfast');
      expect(items.single.food.id, _saved()!.days[0]['breakfast']!.id);
    });

    testWidgets('yang sudah direkod ditanda', (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Mula hari ini'));
      final dish = _saved()!.days[0]['breakfast']!;
      await _open(tester, logs: [
        {
          'mealTime': 'breakfast',
          'items': [Portion(foodById(dish.id)!).toMap()]
        }
      ]);
      expect(find.text('Sudah direkod'), findsOneWidget);
    });

    testWidgets('mula semula perlu pengesahan dan memberi susunan lain',
        (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Mula hari ini'));
      final first = _saved()!;
      await _tap(tester, find.text('Mula semula'));
      await tester.tap(find
          .byType(TextButton)
          .at(find.byType(TextButton).evaluate().length - 2)); // Batal
      await tester.pumpAndSettle();
      expect(_saved()!.round, 0);
      await _tap(tester, find.text('Mula semula'));
      await tester.tap(find.byType(TextButton).last);
      await tester.pumpAndSettle();
      expect(_saved()!.round, 1);
      expect(_ids(_saved()!.days.first), isNot(_ids(first.days.first)));
    });

    testWidgets('selepas 90 hari: tamat, dan pusingan baharu', (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Mula hari ini'));
      await _open(tester, today: DateTime(2026, 9, 8));
      expect(find.text('Pelan 90 hari anda sudah tamat'), findsOneWidget);
      await _tap(tester, find.text('Mula pusingan baharu'));
      expect(_saved()!.start, DateTime(2026, 9, 8));
      expect(find.text('Hari 1 daripada 90'), findsOneWidget);
    });

    testWidgets('setiap sukan menyimpan pelannya sendiri', (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Mula hari ini'));
      await _open(tester, sport: 'futsal');
      expect(find.text('Mula hari ini'), findsOneWidget);
      await _tap(tester, find.text('Mula hari ini'));
      expect(_saved('futsal'), isNotNull);
      expect(_saved(), isNotNull);
    });

    testWidgets('bukan Pro: contoh satu hari, kemudian langganan',
        (tester) async {
      await _open(tester, plan: PlanTier.free);
      expect(find.text('Mula hari ini'), findsNothing);
      expect(find.byIcon(Icons.swap_horiz, skipOffstage: false), findsNothing);
      await _tap(tester, find.text('Buka pelan 90 hari dengan Pro'));
      expect(find.text('halaman langganan'), findsOneWidget);
    });

    testWidgets('tanpa profil Fit: diberitahu dan ditunjuk jalannya',
        (tester) async {
      await _open(tester, profile: null, sport: 'silat');
      expect(find.textContaining('Ini angka biasa'), findsOneWidget);
      await _tap(tester, find.text('Isi profil Fit'));
      expect(find.text('halaman profil'), findsOneWidget);
    });

    testWidgets('hari latihan yang berubah diberitahu', (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Mula hari ini'));
      await _open(tester,
          profile: _profile.copyWith(preferredTrainingDays: ['tue', 'sat']));
      await tester.scrollUntilVisible(
          find.textContaining('Hari latihan anda sudah berubah'), 200,
          scrollable: _list);
    });

    for (final (size, scale) in [
      (const Size(320, 640), 1.0),
      (const Size(360, 720), 1.3),
      (const Size(412, 915), 1.0),
    ]) {
      for (final language in ['ms', 'en', 'zh', 'ta']) {
        for (final dark in [false, true]) {
          final tag = '$language ${size.width.toInt()} @$scale '
              '${dark ? 'gelap' : 'terang'}';
          testWidgets('muat tanpa terkeluar $tag', (tester) async {
            final l = AppLocalizations(Locale(language));
            Future<void> bottom(String what) async {
              await tester.scrollUntilVisible(find.text(l.t('smEstimate')), 300,
                  scrollable: _list);
              expect(tester.takeException(), isNull, reason: '$tag $what');
            }

            const limits = FoodLimits(diets: {'vegan', 'low_sodium'});
            await _open(tester,
                language: language,
                size: size,
                scale: scale,
                dark: dark,
                limits: limits);
            await bottom('pratonton');
            await tester.drag(_list, const Offset(0, 6000));
            await tester.pumpAndSettle();
            await _tap(tester, find.text(l.t('spStart')));
            await bottom('hari 1');
            await _open(tester,
                language: language,
                size: size,
                scale: scale,
                dark: dark,
                limits: limits,
                today: DateTime(2026, 9, 30));
            await bottom('tamat');
          });
        }
      }
    }
  });
}
