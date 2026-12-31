import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/router.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/utils/app_store.dart';
import 'package:makan_mana/features/fit/energy_card.dart';
import 'package:makan_mana/features/fit/fit_models.dart';
import 'package:makan_mana/features/paywall/coupon_screen.dart';
import 'package:makan_mana/features/paywall/paywall_screen.dart';
import 'package:makan_mana/features/pro/calorie_scan_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Peraturan App Store yang mudah dilanggar semula tanpa disedari.
void main() {
  const languages = ['ms', 'en', 'zh', 'ta'];

  Widget app(Widget home, {String language = 'ms', bool dark = false}) =>
      ProviderScope(
        overrides: [
          purchaseResultsProvider.overrideWith((ref) => const Stream.empty()),
          storePricesProvider.overrideWith((ref) async => isAppleStore
              ? {'plus': 'RM 9.90', 'pro': 'RM 29.90'}
              : const <String, String>{}),
        ],
        child: MaterialApp.router(
          locale: Locale(language),
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: [for (final l in languages) Locale(l)],
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, __) => home),
            for (final path in ['/terms', '/privacy'])
              GoRoute(path: path, builder: (_, __) => Text('halaman $path')),
          ]),
        ),
      );

  Future<void> tall(WidgetTester t, [double width = 390]) async {
    await t.binding.setSurfaceSize(Size(width, 3600));
    addTearDown(() => t.binding.setSurfaceSize(null));
  }

  List<String> texts(WidgetTester t) => [
        for (final w in t.widgetList<Text>(find.byType(Text)))
          w.data ?? w.textSpan!.toPlainText(),
      ];

  group('skrin langganan', () {
    for (final language in languages) {
      testWidgets('App Store ($language)', (t) async {
        await tall(t);
        await t.pumpWidget(app(const PaywallScreen(), language: language));
        await t.pumpAndSettle();
        final l = AppLocalizations(Locale(language));
        final all = texts(t).join('\n');
        expect(all, isNot(contains('Google Play')));
        expect(all, isNot(contains('{store}')));
        expect(all, isNot(contains('60%')));
        expect(find.text(l.t('couponEntryPaywall')), findsNothing);
        // Harga App Store sebenar, bukan harga yang ditulis dalam kod.
        expect(all, contains('RM 9.90'));
        expect(all, isNot(contains('RM9.99')));
        expect(all, contains('${l.t('upgradePro')} · RM 29.90'));
        // Pembaharuan sendiri, pulih pembelian dan dua pautan undang-undang.
        expect(find.textContaining('App Store'), findsOneWidget);
        expect(find.text(l.t('restorePurchase')), findsOneWidget);
        expect(find.text(l.t('privacyLabel')), findsOneWidget);
        await t.tap(find.text(l.t('termsLabel')));
        await t.pumpAndSettle();
        expect(find.text('halaman /terms'), findsOneWidget);
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    }

    testWidgets('Android kekal dengan kupon dan harga sedia ada', (t) async {
      await tall(t);
      await t.pumpWidget(app(const PaywallScreen()));
      await t.pumpAndSettle();
      final ms = AppLocalizations(const Locale('ms'));
      final all = texts(t).join('\n');
      expect(all, contains('Google Play'));
      expect(all, isNot(contains('App Store')));
      expect(all, contains('RM9.99'));
      expect(find.text(ms.t('couponEntryPaywall')), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('teks besar pada telefon kecil tidak melimpah', (t) async {
      await tall(t, 320);
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t
          .pumpWidget(app(const PaywallScreen(), language: 'ta', dark: true));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  testWidgets('laluan kupon membuka skrin langganan di App Store', (t) async {
    await tall(t);
    final container = ProviderContainer(overrides: [
      purchaseResultsProvider.overrideWith((ref) => const Stream.empty()),
      storePricesProvider.overrideWith((ref) async => const {}),
    ]);
    addTearDown(container.dispose);
    final router = container.read(routerProvider)..go('/coupon');
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ms')],
        routerConfig: router,
      ),
    ));
    await t.pumpAndSettle();
    final apple = isAppleStore;
    expect(find.byType(PaywallScreen), apple ? findsOneWidget : findsNothing);
    expect(find.byType(CouponScreen), apple ? findsNothing : findsOneWidget);
  },
      variant: const TargetPlatformVariant(
          {TargetPlatform.iOS, TargetPlatform.android}));

  test('tiada teks yang menamakan kedai lain, Android atau beta', () {
    final wrong = RegExp(r'google play|play store|android|\bbeta\b|பீட்டா|测试版',
        caseSensitive: false);
    for (final language in languages) {
      AppLocalizations.valuesForTesting(Locale(language)).forEach((key, value) {
        expect(wrong.hasMatch(value), isFalse,
            reason: '$language $key: $value');
      });
    }
  });

  testWidgets('gambar tidak dihantar kepada AI tanpa izin', (t) async {
    SharedPreferences.setMockInitialValues({});
    final asked = <String>[];
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) {
      asked.add(c.method);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    await tall(t);
    await t.pumpWidget(app(const CalorieScanScreen()));
    await t.pumpAndSettle();
    final ms = AppLocalizations(const Locale('ms'));

    await t.tap(find.text(ms.t('gallery')));
    await t.pumpAndSettle();
    expect(find.text(ms.t('scanConsentTitle')), findsOneWidget);
    expect(find.textContaining('Gemini'), findsOneWidget);
    await t.tap(find.text(ms.t('cancelAction')));
    await t.pumpAndSettle();
    expect(asked, isEmpty);

    await t.tap(find.text(ms.t('gallery')));
    await t.pumpAndSettle();
    await t.tap(find.text(ms.t('scanConsentAgree')));
    await t.pumpAndSettle();
    expect(asked, ['pickImage']);

    // Sekali sahaja bagi setiap akaun.
    await t.tap(find.text(ms.t('gallery')));
    await t.pumpAndSettle();
    expect(find.text(ms.t('scanConsentTitle')), findsNothing);
    expect(asked, hasLength(2));
  });

  testWidgets('cara kiraan kalori menunjukkan sumbernya', (t) async {
    await tall(t, 320);
    const profile = FitnessProfile(
        age: 30,
        heightCm: 165,
        weightKg: 70,
        gender: 'female',
        mainGoal: 'fatLoss',
        fitnessLevel: 'beginner');
    await t.pumpWidget(app(Builder(
        builder: (context) => TextButton(
            onPressed: () => showEnergyMath(
                context, profile, NutritionTargets.fromProfile(profile)),
            child: const Text('buka')))));
    await t.pumpAndSettle();
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
    final ms = AppLocalizations(const Locale('ms'));
    for (final key in ['enSrcAdult', 'enSrcYoung', 'enSrcProtein']) {
      expect(find.text(ms.t(key)), findsOneWidget);
    }
    expect(t.takeException(), isNull);
  });

  test('laman undang-undang tidak lagi menyebut beta', () {
    for (final page in ['terms', 'privacy', 'support']) {
      final html = File('public/$page.html').readAsStringSync();
      expect(html.toLowerCase(), isNot(contains('beta')), reason: page);
    }
    expect(File('public/terms.html').readAsStringSync(), contains('24 jam'));
  });
}
