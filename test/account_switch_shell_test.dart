// D1 regression: switching accounts in the same session (A -> sign out -> B ->
// sign out -> A, no restart) must leave every shell branch usable.
//
// Root cause found on the Galaxy A05 (Step11 D1 report): on sign-out the
// own-data Explore entry was re-keyed to the empty UID and built a brand-new
// MapLibreMap inside the kept-alive, off-screen Explore page. The logout
// navigation then tore the shell down before that map's platform view existed;
// maplibre_gl 0.27.1 throws LateInitializationError from dispose in that case,
// which aborts BuildOwner.finalizeTree. The un-unmounted shell kept its
// StatefulNavigationShell GlobalKey, so the next sign-in hit GlobalKey
// assertions and every branch showed the red error screen.
//
// The fake map below reproduces exactly that platform contract: its "platform
// view" is created asynchronously and dispose throws if it never was.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_explore_entry.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_view.dart';
import 'package:makan_mana/features/saved_places/saved_places_providers.dart';
import 'package:makan_mana/features/shell/app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'own_data_fixtures.dart';

final _uid = StateProvider<String>((ref) => 'account-a');

class _MapProbe {
  int created = 0, platformViews = 0, disposedBeforePlatformView = 0;
}

/// Mirrors maplibre_gl 0.27.1: the platform view arrives ~0.8 s after the
/// widget is first built, and disposing before that throws from dispose.
class _PlatformLikeMap extends StatefulWidget {
  const _PlatformLikeMap({required this.view, required this.probe});
  final OwnDataMapView view;
  final _MapProbe probe;
  @override
  State<_PlatformLikeMap> createState() => _PlatformLikeMapState();
}

class _PlatformLikeMapState extends State<_PlatformLikeMap> {
  Timer? _creating;
  bool _platformView = false;

  @override
  void initState() {
    super.initState();
    widget.probe.created++;
    _creating = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      _platformView = true;
      widget.probe.platformViews++;
      widget.view.onStatus(ready: true, failed: false);
      widget.view.onViewport(ownBounds);
    });
  }

  @override
  void dispose() {
    _creating?.cancel();
    if (!_platformView) {
      widget.probe.disposedBeforePlatformView++;
      throw StateError(
        "LateInitializationError: Field '_channel' has not been initialized.",
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xffeeeeee));
}

GoRouter _router() => GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(path: '/login', builder: (_, __) => const Text('login-screen')),
        StatefulShellRoute(
          builder: (context, state, shell) => Scaffold(
            body: shell,
            bottomNavigationBar: Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: TextButton(
                      key: ValueKey('tab-$i'),
                      onPressed: () => shell.goBranch(i),
                      child: Text(
                        shell.currentIndex == i ? '[tab $i]' : 'tab $i',
                      ),
                    ),
                  ),
              ],
            ),
          ),
          navigatorContainerBuilder: buildMainNavigationContainer,
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(
                  path: '/home', builder: (_, __) => const Text('home-page')),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: '/explore',
                builder: (_, __) => const OwnDataExploreEntry(),
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: '/history',
                builder: (_, __) => const Text('history-page'),
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: '/profile',
                builder: (_, __) => const Text('profile-page'),
              ),
            ]),
          ],
        ),
      ],
    );

void main() {
  testWidgets(
      'A -> B -> A without restart keeps Home, Explore, swipe and tabs usable',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final probe = _MapProbe();
    final repo = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    final container = ProviderContainer(
      overrides: [
        // Signed-in Firebase session, as on the device.
        firebaseReadyProvider.overrideWithValue(true),
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
        ownDataSettingsProvider.overrideWithValue(
          const OwnDataSettings(
            enabled: true,
            origin: 'https://fixture.supabase.co',
            publishableKey: 'sb_publishable_fixture',
          ),
        ),
        ownDataRepositoryProvider.overrideWithValue(repo),
        ownDataMapBuilderProvider.overrideWithValue(
          (context, view) => _PlatformLikeMap(view: view, probe: probe),
        ),
        ownDataLocationReaderProvider.overrideWithValue(() async => null),
        savedPlacesStoreProvider.overrideWithValue(null),
      ],
    );
    final router = _router();
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
      router.dispose();
      container.dispose();
    });
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();

    String location() =>
        router.routerDelegate.currentConfiguration.uri.toString();

    Future<void> openExploreAndLoadMap() async {
      await t.tap(find.byKey(const ValueKey('tab-1')));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 1)); // platform view arrives
      expect(location(), '/explore');
      expect(find.byKey(const Key('own-data-explore')), findsOneWidget);
      expect(find.text('[tab 1]'), findsOneWidget);
    }

    Future<void> switchAccount(String next) async {
      // The real sign-out runs from Profile while Explore stays kept alive
      // off-screen; Firebase emits "signed out" before the login navigation.
      await t.tap(find.byKey(const ValueKey('tab-3')));
      await t.pumpAndSettle();
      expect(find.text('profile-page'), findsOneWidget);
      container.read(_uid.notifier).state = '';
      await t.pump();
      router.go('/login');
      await t.pumpAndSettle();
      expect(find.text('login-screen'), findsOneWidget);
      container.read(_uid.notifier).state = next;
      await t.pump();
      router.go('/home');
      await t.pumpAndSettle();
    }

    Future<void> expectShellUsable() async {
      expect(t.takeException(), isNull);
      expect(find.text('home-page'), findsOneWidget);
      expect(find.text('[tab 0]'), findsOneWidget);
      await openExploreAndLoadMap();
      // Swipe and tabs stay in sync: swipe Explore -> History, tap Home.
      await t.drag(find.byType(PageView), const Offset(-500, 0));
      await t.pumpAndSettle();
      expect(location(), '/history');
      expect(find.text('[tab 2]'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('tab-0')));
      await t.pumpAndSettle();
      expect(location(), '/home');
      expect(find.text('home-page'), findsOneWidget);
      expect(t.takeException(), isNull);
    }

    await openExploreAndLoadMap();
    await switchAccount('account-b');
    await expectShellUsable();
    await switchAccount('account-a');
    await expectShellUsable();

    // No map was ever torn down before its platform view existed.
    expect(probe.disposedBeforePlatformView, 0);
    expect(probe.platformViews, probe.created);
  });
}
