// Bentuk spin: gerakan mendarat tepat, pentas, pilihan bentuk dan jalan keluar.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/services/app_prefs.dart';
import 'package:makan_mana/core/widgets/food_avatar.dart';
import 'package:makan_mana/features/spin/spin_motion.dart';
import 'package:makan_mana/features/spin/spin_painters.dart';
import 'package:makan_mana/features/spin/spin_shape.dart';
import 'package:makan_mana/features/spin/spin_stage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shops = <SpinShop>[
  (name: 'Restoran Kampung Corner', food: AvatarFood.nasiLemak),
  (name: 'Warung Satay Pak Mat', food: AvatarFood.satay),
  (name: 'Mee Kari Limbong', food: AvatarFood.mi),
];

SpinClock _at(double from, [double? into]) {
  final clock = SpinClock()..now = from;
  if (into != null) {
    clock
      ..startLanding()
      ..now = from + into * clock.landFor;
  }
  return clock;
}

late SharedPreferences _prefs;

Widget _app(Widget home, {bool still = false, Locale? locale}) => ProviderScope(
      overrides: [appPrefsProvider.overrideWithValue(AppPrefs(_prefs))],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: locale ?? const Locale('ms'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: home,
      ),
    );

class _Home extends StatefulWidget {
  const _Home(this.shops, {this.shape = SpinShape.roda});
  final Future<List<SpinShop>?> Function() shops;
  final SpinShape shape;
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  String _result = 'belum';
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          Text('hasil: $_result'),
          TextButton(
            onPressed: () async {
              final stage = openSpinStage(context,
                  shape: widget.shape, shops: widget.shops());
              final landed = await stage.done;
              setState(() => _result = landed ? 'mendarat' : 'keluar');
              if (stage.route.isActive && context.mounted) {
                Navigator.of(context, rootNavigator: true)
                    .removeRoute(stage.route);
              }
            },
            child: const Text('spin'),
          ),
        ]),
      );
}

Future<void> _run(WidgetTester t, double seconds) async {
  for (var i = 0; i < seconds * 50; i++) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

/// Bahasa dimuat satu bingkai selepas app dibina.
Future<void> _show(WidgetTester t, Widget app) async {
  await t.pumpWidget(app);
  await t.pump();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('gerakan', () {
    test('berhenti tepat pada sasaran, dari mana-mana masa mula', () {
      const period = math.pi * 2;
      for (var from = 0.0; from < 6; from += 0.037) {
        for (final target in const [0.0, 0.13, 3.1, 6.2]) {
          final end = spinPosition(_at(from, 1),
              speed: 10.5, period: period, target: target);
          final off = (end - target + period / 2) % period - period / 2;
          expect(off.abs(), lessThan(1e-6), reason: 'mula $from');
        }
      }
    });

    test('tidak pernah berundur atau tersentak semasa mendarat', () {
      for (var from = 0.75; from < 4; from += 0.21) {
        double at(double into) => spinPosition(_at(from, into),
            speed: 10.5, period: math.pi * 2, target: 0.13);
        var before = at(0), step = 0.0;
        for (var x = 0.01; x <= 1.0001; x += 0.01) {
          final here = at(math.min(1, x));
          expect(here, greaterThanOrEqualTo(before - 1e-9));
          step = here - before;
          before = here;
        }
        expect(step, lessThan(0.01), reason: 'hampir berhenti di hujung');
        // Kelajuan sebelum dan selepas mula mendarat adalah sama.
        const dt = 0.001;
        double free(double t) => spinPosition(_at(t),
            speed: 10.5, period: math.pi * 2, target: 0.13);
        final speedBefore = (free(from) - free(from - dt)) / dt;
        final speedAfter = (at(dt / 1.35) - at(0)) / dt;
        expect(speedAfter, closeTo(speedBefore, 0.35));
      }
    });

    test('roda dan papan menu berhenti pada kedai yang terpilih', () {
      for (var from = 0.75; from < 9; from += 0.113) {
        final clock = _at(from, 1);
        expect(spinNotch(SpinShape.roda, clock)! % 8, 0);
        expect(spinNotch(SpinShape.menu, clock)! % 8, 0);
      }
    });
  });

  testWidgets('setiap bentuk boleh dilukis pada setiap saat', (t) async {
    for (final shape in SpinShape.values) {
      for (final shops in const [<SpinShop>[], _shops]) {
        final scene =
            SpinScene(colors: spinColorsOf('magicPlate'), shops: shops);
        for (final into in const [null, 0.0, 0.2, 0.45, 0.6, 0.75, 0.9, 1.0]) {
          final recorder = ui.PictureRecorder();
          spinPainter(shape, _at(1.3, into), scene)
              .paint(Canvas(recorder), const Size.square(300));
          recorder.endRecording().dispose();
        }
        scene.dispose();
      }
    }
  });

  group('pilihan bentuk', () {
    test('kejutan tidak mengulangi bentuk yang sama', () {
      final random = math.Random(4);
      SpinShape? last;
      final seen = <SpinShape>{};
      for (var i = 0; i < 200; i++) {
        final next = SpinShape.surprise(random, not: last);
        expect(next, isNot(last));
        seen.add(last = next);
      }
      expect(seen, hasLength(SpinShape.values.length));
    });

    testWidgets('disimpan dan kekal selepas app dibuka semula', (t) async {
      ProviderContainer open() => ProviderContainer(overrides: [
            appPrefsProvider.overrideWithValue(AppPrefs(_prefs)),
          ]);
      final first = open();
      expect(first.read(spinShapeProvider), isNull,
          reason: 'kejutan ialah lalai');
      first.read(spinShapeProvider.notifier).choose(SpinShape.radar);
      await t.pump();
      first.dispose();
      final second = open();
      expect(second.read(spinShapeProvider), SpinShape.radar);
      final shapes = second.read(spinShapeProvider.notifier);
      expect(shapes.next(math.Random(1)), SpinShape.radar);
      shapes.choose(null);
      expect(second.read(spinShapeProvider), isNull);
      expect(shapes.next(math.Random(1)), isNot(shapes.next(math.Random(1))));
      second.dispose();
    });
  });

  group('pentas', () {
    testWidgets('berputar sehingga kedai dijumpai, mendarat, kemudian tamat',
        (t) async {
      final shops = Completer<List<SpinShop>?>();
      await _show(t, _app(_Home(() => shops.future)));
      await t.tap(find.text('spin'));
      await _run(t, 5);
      expect(find.text('Sentuh untuk langkau'), findsOneWidget);
      expect(find.text('Restoran Kampung Corner'), findsNothing);
      shops.complete(_shops);
      await _run(t, 1.6);
      expect(find.text('Restoran Kampung Corner'), findsOneWidget);
      await _run(t, 1.2);
      expect(find.text('hasil: mendarat'), findsOneWidget);
      expect(find.byType(SpinStage), findsNothing);
    });

    testWidgets('skrin di belakang tidak dilukis semasa berputar', (t) async {
      final shops = Completer<List<SpinShop>?>();
      await _show(t, _app(_Home(() => shops.future)));
      await t.tap(find.text('spin'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 50));
      expect(find.byType(SpinStage), findsOneWidget);
      expect(find.text('spin'), findsNothing, reason: 'di luar pentas');
      expect(find.text('spin', skipOffstage: false), findsOneWidget);
      shops.complete(_shops);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
    });

    testWidgets('sentuhan melangkau putaran', (t) async {
      await _show(t, _app(_Home(() async => _shops)));
      await t.tap(find.text('spin'));
      await _run(t, 0.3);
      await t.tapAt(const Offset(400, 200));
      await _run(t, 0.7);
      expect(find.text('hasil: mendarat'), findsOneWidget);
    });

    testWidgets('tiada kedai: pentas ditutup tanpa mendarat', (t) async {
      await _show(t, _app(_Home(() async => null)));
      await t.tap(find.text('spin'));
      await _run(t, 0.5);
      expect(find.byType(SpinStage), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('ralat pelayan tidak menggantung pentas', (t) async {
      await _show(
          t, _app(_Home(() => Future<List<SpinShop>?>.error(StateError('x')))));
      await t.tap(find.text('spin'));
      await _run(t, 0.5);
      expect(find.byType(SpinStage), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('butang Kembali Android menutup pentas sahaja', (t) async {
      final shops = Completer<List<SpinShop>?>();
      await _show(t, _app(_Home(() => shops.future)));
      await t.tap(find.text('spin'));
      await _run(t, 0.4);
      await t.binding.handlePopRoute();
      await _run(t, 0.5);
      expect(find.text('hasil: keluar'), findsOneWidget);
      // Jawapan yang lewat tidak menutup halaman di bawahnya.
      shops.complete(_shops);
      await _run(t, 3);
      expect(find.text('hasil: keluar'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('bentuk boleh ditukar semasa berputar', (t) async {
      final shops = Completer<List<SpinShop>?>();
      await _show(t, _app(_Home(() => shops.future)));
      await t.tap(find.text('spin'));
      await _run(t, 0.4);
      await t.tap(find.bySemanticsLabel('Kad'));
      await _run(t, 0.4);
      expect(_prefs.getString('spinShape'), 'kad');
      expect(find.text('Sentuh untuk langkau'), findsOneWidget,
          reason: 'menukar bentuk bukan melangkau');
      shops.complete(_shops);
      await _run(t, 3);
      expect(find.text('hasil: mendarat'), findsOneWidget);
    });

    testWidgets('telefon tanpa animasi terus mendapat jawapan', (t) async {
      await _show(t, _app(_Home(() async => _shops), still: true));
      await t.tap(find.text('spin'));
      await _run(t, 2);
      expect(find.text('hasil: mendarat'), findsOneWidget);
    });

    for (final lang in const ['ms', 'en', 'zh', 'ta']) {
      testWidgets('muat pada telefon kecil dengan teks besar ($lang)',
          (t) async {
        t.view.physicalSize = const Size(320, 520);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await _show(
            t,
            _app(
              _Home(() async => _shops,
                  shape: SpinShape.values[lang.codeUnits.first % 7]),
              locale: Locale(lang),
            ));
        await t.tap(find.text('spin'));
        await _run(t, 0.4);
        expect(t.takeException(), isNull);
        await _run(t, 1.9);
        expect(t.takeException(), isNull);
        await _run(t, 1.5);

        await _show(
            t,
            _app(
                Builder(
                    builder: (context) => Scaffold(
                        body: TextButton(
                            onPressed: () => showSpinShapeSheet(context),
                            child: const Text('bentuk')))),
                locale: Locale(lang)));
        await t.tap(find.text('bentuk'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.byKey(const Key('bentuk-tehTarik')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('bentuk-tehTarik')));
        await t.pumpAndSettle();
        expect(_prefs.getString('spinShape'), 'tehTarik');
        expect(find.byType(SpinShapeGrid), findsNothing);
      });
    }
  });
}
