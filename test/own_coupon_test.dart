// Kupon pada pelayan sendiri: pelan yang dibuka, menebus, dan kod pentadbir.
// Peraturan pelayan diuji dalam own-data/test/coupons.sql.
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/own_data/shop_submission.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/saved_places/own_my_shops.dart';
import 'package:makan_mana/core/services/coupon_service.dart';
import 'package:makan_mana/features/paywall/coupon_admin_screen.dart';
import 'package:makan_mana/features/paywall/coupon_screen.dart';
import 'package:makan_mana/features/paywall/coupon_status.dart';
import 'package:makan_mana/features/paywall/own_coupon.dart';
import 'package:makan_mana/features/saved_places/saved_places_providers.dart';
import 'package:makan_mana/features/social/social_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/makanmana_golden_fonts.dart';

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);

/// Tanpa HTTP: strim rangkaian tidak bergerak di bawah jam ujian widget.
class _Shops extends OwnMyShops {
  _Shops()
      : super(_on, MockClient((_) async => http.Response('', 500)),
            () async => null);

  final calls = <String>[];
  ShopProblem? down;
  Map<String, Object?> mine = {'plan': null, 'expires_at': null};
  String? problem;
  List<Map<String, Object?>> codes = [];

  @override
  Future<Map<String, dynamic>> coupons(String uid, String action,
      [Map<String, Object?> item = const {}]) async {
    calls.add('$uid $action ${item['code'] ?? ''}'.trim());
    if (down case final problem?) throw ShopException(problem);
    Map<String, Object?> answer = mine;
    if (action == 'redeem') {
      if (problem != null) return {'problem': problem};
      answer = mine = {
        'plan': 'pro',
        'code': item['code'],
        'expires_at': _in(const Duration(days: 30)),
      };
    } else if (action == 'all' || action == 'set') {
      if (action == 'set') {
        codes = [
          {...item, 'uses': 0, 'running': 0},
          for (final c in codes)
            if (c['code'] != item['code']) c,
        ];
      }
      answer = {'coupons': codes};
    }
    return jsonDecode(jsonEncode(answer)) as Map<String, dynamic>;
  }
}

String _in(Duration d) => DateTime.now().toUtc().add(d).toIso8601String();

void main() {
  late _Shops shops;
  late SharedPreferences prefs;
  final plan = StateProvider<String>((_) => 'free');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    shops = _Shops();
  });

  List<Override> overrides() => [
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUidProvider.overrideWithValue('saya'),
        ownMyShopsProvider.overrideWithValue(shops),
        userPlanProvider.overrideWith((ref) => Stream.value(ref.watch(plan))),
        myUserDocProvider.overrideWith((_) => Stream.value(null)),
      ];

  ProviderContainer container() {
    final c = ProviderContainer(overrides: overrides());
    addTearDown(c.dispose);
    return c;
  }

  Future<OwnCoupon?> settled(ProviderContainer c) async {
    final sub = c.listen(ownCouponProvider, (_, __) {});
    await pumpEventQueue();
    return sub.read().valueOrNull;
  }

  test('pelan: yang lebih tinggi antara langganan dan kupon', () {
    expect(bestPlan('free', null), 'free');
    expect(bestPlan('free', 'plus'), 'plus');
    expect(bestPlan('pro', 'plus'), 'pro');
    expect(bestPlan('plus', 'pro'), 'pro');
  });

  test('kupon lama yang tamat tidak lagi memberi Pro', () {
    final now = DateTime(2027);
    Map<String, dynamic> doc(DateTime until, [String? before]) => {
          'plan': 'pro',
          'planSource': 'coupon',
          'couponExpiresAt': Timestamp.fromDate(until),
          if (before != null) 'planBeforeCoupon': before,
        };
    expect(planOfAccount(doc(DateTime(2027, 2)), now: now), 'pro');
    expect(planOfAccount(doc(DateTime(2026, 12)), now: now), 'free');
    expect(planOfAccount(doc(DateTime(2026, 12), 'plus'), now: now), 'plus');
    expect(planOfAccount({'plan': 'pro'}, now: now), 'pro');
    expect(planOfAccount(null), 'free');
  });

  test('kupon yang berjalan, dan jawapan terakhir apabila tiada talian',
      () async {
    shops.mine = {
      'plan': 'pro',
      'code': 'KITA',
      'expires_at': _in(const Duration(days: 3)),
    };
    expect((await settled(container()))!.planAt(DateTime.now()), 'pro');
    shops.down = ShopProblem.tryAgain;
    final offline = await settled(container());
    expect(offline!.planAt(DateTime.now()), 'pro');
    expect(offline.trialAt(DateTime.now())!.isActive, isTrue);
    // Ia tetap tamat pada masanya walaupun tiada talian.
    final later = DateTime.now().add(const Duration(days: 4));
    expect(offline.planAt(later), isNull);
    expect(offline.trialAt(later)!.isExpired, isTrue);
  });

  test('tamat semasa app terbuka: ditanya semula', () async {
    shops.mine = {
      'plan': 'pro',
      'expires_at': _in(const Duration(milliseconds: 250)),
    };
    final c = container();
    expect((await settled(c))!.planAt(DateTime.now()), 'pro');
    shops.mine = {'plan': null, 'expires_at': shops.mine['expires_at']};
    await Future<void>.delayed(const Duration(milliseconds: 350));
    expect(shops.calls, ['saya mine', 'saya mine']);
    expect(c.read(ownCouponProvider).valueOrNull!.plan, isNull);
  });

  test('tiada kupon pernah ditebus: rekod akaun yang menentukan', () async {
    expect((await settled(container()))!.trialAt(DateTime.now()), isNull);
  });

  group('menebus', () {
    Future<String> refused(ProviderContainer c) async {
      try {
        await c.read(couponServiceProvider).redeem('KITA');
      } on CouponException catch (e) {
        return e.message;
      }
      return 'diterima';
    }

    test('berjaya: pelan terus terbuka', () async {
      final c = container();
      await settled(c);
      final result = await c.read(couponServiceProvider).redeem('KITA');
      expect(result.plan, 'pro');
      expect(result.expiresAtMs, isNotNull);
      await pumpEventQueue();
      expect(
          c.read(ownCouponProvider).valueOrNull!.planAt(DateTime.now()), 'pro');
    });

    test('setiap penolakan ada ayatnya dalam empat bahasa', () async {
      final c = container(), keys = <String>{};
      await settled(c);
      for (final p in ['unknown', 'used', 'running', 'ended', 'full']) {
        shops.problem = p;
        keys.add(await refused(c));
      }
      for (final p in [
        ShopProblem.limit,
        ShopProblem.blocked,
        ShopProblem.signIn,
        ShopProblem.tryAgain,
      ]) {
        shops.down = p;
        keys.add(await refused(c));
      }
      expect(keys, hasLength(9));
      for (final lang in ['ms', 'en', 'zh', 'ta']) {
        for (final key in keys) {
          expect(AppLocalizations(Locale(lang)).t(key), isNot(key));
        }
      }
    });

    test('langganan Pro berbayar tidak menghabiskan kupon', () async {
      final c = container();
      c.read(plan.notifier).state = 'pro';
      c.listen(userPlanProvider, (_, __) {});
      await settled(c);
      expect(await refused(c), 'couponHavePro');
      expect(shops.calls, ['saya mine']);
    });
  });

  Future<void> pump(WidgetTester tester, Widget home,
      {String lang = 'ms', double width = 390, double scale = 1}) async {
    tester.view
      ..physicalSize = Size(width, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: overrides(),
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: Locale(lang),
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
        home: home,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('skrin tebus: sebab, kemudian tarikh sebenar', (tester) async {
    shops.problem = 'ended';
    await pump(tester, const CouponScreen());
    await tester.enterText(find.byType(TextField), 'kita');
    await tester.tap(find.text('Tebus Kod'));
    await tester.pumpAndSettle();
    expect(find.text('Kod kupon ini sudah tamat tempoh.'), findsOneWidget);
    expect(shops.calls.last, 'saya redeem KITA');
    shops.problem = null;
    await tester.tap(find.text('Tebus Kod'));
    await tester.pumpAndSettle();
    final until = formatTrialDate(DateTime.now().add(const Duration(days: 30)));
    expect(find.text('Pro aktif hingga $until.'), findsOneWidget);
    expect(find.textContaining('Pro Trial aktif hingga'), findsOneWidget);
  });

  testWidgets('pentadbir: buat kod, kemudian hentikan', (tester) async {
    await pump(tester, const CouponAdminScreen());
    expect(find.text('Belum ada kod.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('coupon-admin-save')));
    await tester.pumpAndSettle();
    expect(shops.calls, isNot(contains('saya set')), reason: 'kod kosong');
    await tester.enterText(
        find.byKey(const Key('coupon-admin-code')), 'raya 27!');
    await tester.tap(find.byKey(const Key('coupon-admin-save')));
    await tester.pumpAndSettle();
    expect(shops.codes.single, containsPair('code', 'RAYA27'));
    expect(shops.codes.single, containsPair('plan', 'pro'));
    expect(shops.codes.single, containsPair('days', 30));
    expect(find.text('Kod disimpan.'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(shops.codes.single, containsPair('active', false));
    expect(shops.codes.single, containsPair('max', 100));
  });

  testWidgets('teks panjang dan skrin kecil tidak melimpah', (tester) async {
    await tester.runAsync(loadMakanManaGoldenFonts);
    shops.codes = [
      {
        'code': 'SELAMATHARIRAYA2027',
        'plan': 'plus',
        'days': 365,
        'max': 100000,
        'uses': 99999,
        'running': 12345,
        'until': _in(const Duration(days: 9)),
        'active': true,
        'note': 'Untuk pelanggan pertama di Puncak Alam',
      },
    ];
    shops.problem = 'running';
    for (final lang in ['ms', 'en', 'zh', 'ta']) {
      await pump(tester, const CouponAdminScreen(),
          lang: lang, width: 320, scale: 1.5);
      await pump(tester, const CouponScreen(),
          lang: lang, width: 320, scale: 1.5);
      await tester.enterText(find.byType(TextField), 'KITA');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text(AppLocalizations(Locale(lang)).t('couponRunning')),
          findsOneWidget);
    }
  });
}
