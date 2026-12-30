import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/fit/fit_models.dart';
import 'package:makan_mana/features/fit/fit_monitor_screen.dart';
import 'package:makan_mana/features/fit/fit_onboarding_screen.dart';
import 'package:makan_mana/features/fit/fit_providers.dart';
import 'package:makan_mana/features/fit/fit_service.dart';
import 'package:makan_mana/models/places_outcome.dart';
import 'package:makan_mana/repositories/event_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Service extends FitService {
  _Service()
      : super(
          firebaseReady: false,
          uid: 'u',
          plan: 'pro',
          languageCode: 'ms',
          events: EventRepository(firebaseReady: false),
        );
  final saved = <FitnessProfile>[];
  @override
  Future<void> saveProfile(FitnessProfile profile) async => saved.add(profile);
}

const _stored = FitnessProfile(
  heightCm: 158,
  weightKg: 81.5,
  age: 41,
  gender: 'female',
  mainGoal: 'bodyRecomp',
  fitnessLevel: 'intermediate',
  preferredTrainingDays: ['mon', 'thu'],
  selectedSportMood: 'swimmerMode',
  targetWeightKg: 70,
  injuries: ['knee'],
);

final ms = AppLocalizations(const Locale('ms'));

Future<_Service> _open(WidgetTester tester, Widget screen,
    {FitnessProfile? stored}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final service = _Service();
  await tester.binding.setSurfaceSize(const Size(400, 3600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => screen),
    GoRoute(
        path: '/fit/today', builder: (_, __) => const Scaffold(body: Text('HARI INI'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      fitAccessProvider.overrideWithValue(FitAccess.full),
      fitServiceProvider.overrideWithValue(service),
      fitProfileProvider.overrideWith((ref) async* {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        yield stored;
      }),
      nearbyPlacesProvider
          .overrideWith((ref) async => const PlacesOutcome.emptyArea()),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.light(),
      locale: const Locale('ms'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    ),
  ));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 400));
  return service;
}

Finder _field(String key) => find.widgetWithText(TextField, ms.t(key));
String _value(WidgetTester t, String key) =>
    t.widget<TextField>(_field(key)).controller!.text;

void main() {
  testWidgets('profil yang disimpan dibuka semula dan tidak ditindih',
      (tester) async {
    final service =
        await _open(tester, const FitOnboardingScreen(), stored: _stored);
    expect(_value(tester, 'fitHeight'), '158');
    expect(_value(tester, 'fitWeight'), '81.5');
    expect(_value(tester, 'fitAge'), '41');

    await tester.enterText(_field('fitWeight'), '80');
    await tester.tap(find.text(ms.t('fitSaveProfile')));
    await tester.pumpAndSettle();
    final p = service.saved.single;
    expect(p.weightKg, 80);
    expect(p.heightCm, 158);
    expect(p.age, 41);
    expect(p.gender, 'female');
    expect(p.mainGoal, 'bodyRecomp');
    expect(p.preferredTrainingDays, ['mon', 'thu']);
    expect(p.selectedSportMood, 'swimmerMode');
    expect(p.targetWeightKg, 70);
    expect(p.injuries, ['knee']);
    expect(find.text('HARI INI'), findsOneWidget);
  });

  testWidgets('pengguna baharu: borang kosong dan tidak boleh disimpan kosong',
      (tester) async {
    final service = await _open(tester, const FitOnboardingScreen());
    for (final k in ['fitHeight', 'fitWeight', 'fitAge']) {
      expect(_value(tester, k), '', reason: k);
    }
    await tester.tap(find.text(ms.t('fitSaveProfile')));
    await tester.pump();
    expect(service.saved, isEmpty);
    expect(find.text(ms.t('fitNeedGender')), findsOneWidget);
    expect(find.text(ms.t('fitFixFields')), findsOneWidget);
  });

  testWidgets('monitor tanpa rekod: tiada nombor contoh', (tester) async {
    await _open(tester, const FitMonitorScreen(), stored: _stored);
    for (final sample in ['7,850', '7850', '71', '4/5', '1,420']) {
      expect(find.text(sample), findsNothing, reason: sample);
    }
  });
}
