// Step11 pager regression: a bottom-tab tap selects its destination directly.
//
// Before the fix, a tab tap that crossed more than one page (Profil -> Utama,
// Sejarah -> Utama) animated the PageView through every page in between, and
// MainNavigationPager reported each of them to onBranchSelected, i.e. called
// goBranch for the intermediate branches. On the Galaxy A05 that loaded Explore
// and built its map as a side effect, and a touch during the animation could
// leave the shell on the intermediate tab.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/features/shell/app_shell.dart';

class _Probe extends StatefulWidget {
  const _Probe(this.name, this.built);
  final String name;
  final Map<String, int> built;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.built.update(widget.name, (n) => n + 1, ifAbsent: () => 1);
  }

  @override
  Widget build(BuildContext context) =>
      Center(child: Text('${widget.name}-page'));
}

const _names = ['home', 'explore', 'history', 'profile'];

/// Mirrors the shell contract without go_router: a tab tap sets the selected
/// index directly (goBranch), the pager reports page changes back.
class _Harness extends StatefulWidget {
  const _Harness(
      {required this.start, required this.calls, required this.built});
  final int start;
  final List<int> calls;
  final Map<String, int> built;
  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late int _index = widget.start;
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: MainNavigationPager(
            currentIndex: _index,
            onBranchSelected: (i) {
              widget.calls.add(i);
              setState(() => _index = i);
            },
            children: [for (final n in _names) _Probe(n, widget.built)],
          ),
          bottomNavigationBar: Row(
            children: [
              for (var i = 0; i < 4; i++)
                Expanded(
                  child: TextButton(
                    key: ValueKey('tab-$i'),
                    onPressed: () => setState(() => _index = i),
                    child: Text(_index == i ? '[tab $i]' : 'tab $i'),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// Real-device-like frames (16 ms) instead of pumpAndSettle's 100 ms steps, so
/// every page an animation passes is actually reported to onPageChanged.
Future<void> _frames(WidgetTester t, [int ms = 400]) async {
  for (var e = 0; e < ms; e += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
  await t.pumpAndSettle();
}

double _page(WidgetTester t) =>
    t.widget<PageView>(find.byType(PageView)).controller!.page!;

Future<(List<int>, Map<String, int>)> _pumpHarness(
    WidgetTester t, int start) async {
  final calls = <int>[];
  final built = <String, int>{};
  await t.pumpWidget(_Harness(start: start, calls: calls, built: built));
  await t.pumpAndSettle();
  return (calls, built);
}

GoRouter _router(Map<String, int> built, String initial) => GoRouter(
      initialLocation: initial,
      routes: [
        StatefulShellRoute(
          builder: (context, state, shell) => Scaffold(
            body: shell,
            bottomNavigationBar: Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: TextButton(
                      key: ValueKey('tab-$i'),
                      // Same call as AppShell's bottom navigation.
                      onPressed: () => shell.goBranch(i,
                          initialLocation: i == shell.currentIndex),
                      child:
                          Text(shell.currentIndex == i ? '[tab $i]' : 'tab $i'),
                    ),
                  ),
              ],
            ),
          ),
          navigatorContainerBuilder: buildMainNavigationContainer,
          branches: [
            for (final n in _names)
              StatefulShellBranch(routes: [
                GoRoute(path: '/$n', builder: (_, __) => _Probe(n, built)),
              ]),
          ],
        ),
      ],
    );

void main() {
  group('MainNavigationPager tab taps', () {
    for (final start in [3, 2]) {
      testWidgets(
          '${_names[start]} -> home selects home only, builds no '
          'intermediate page', (t) async {
        final (calls, built) = await _pumpHarness(t, start);
        await t.tap(find.byKey(const ValueKey('tab-0')));
        await _frames(t);
        expect(find.text('home-page'), findsOneWidget);
        expect(find.text('[tab 0]'), findsOneWidget);
        expect(calls, isEmpty,
            reason: 'pager reported intermediate pages: $calls');
        expect(built['explore'], isNull, reason: 'Explore page was built');
        if (start == 3) expect(built['history'], isNull);
        expect(t.takeException(), isNull);
      });

      testWidgets(
          '${_names[start]} -> home with a touch during the transition '
          'still lands on home', (t) async {
        final (calls, built) = await _pumpHarness(t, start);
        await t.tap(find.byKey(const ValueKey('tab-0')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 40));
        await t.tapAt(t.getCenter(find.byType(PageView)));
        await _frames(t);
        expect(find.text('home-page'), findsOneWidget);
        expect(find.text('[tab 0]'), findsOneWidget);
        expect(_page(t), 0);
        expect(calls, isEmpty);
        expect(built['explore'], isNull);
      });
    }

    testWidgets('consecutive tab taps end on the last tab, nothing in between',
        (t) async {
      final (calls, built) = await _pumpHarness(t, 0);
      await t.tap(find.byKey(const ValueKey('tab-3')));
      await t.pump(const Duration(milliseconds: 16));
      await t.tap(find.byKey(const ValueKey('tab-0')));
      await t.pump(const Duration(milliseconds: 16));
      await t.tap(find.byKey(const ValueKey('tab-2')));
      await _frames(t);
      expect(find.text('history-page'), findsOneWidget);
      expect(find.text('[tab 2]'), findsOneWidget);
      expect(calls, isEmpty);
      expect(built['explore'], isNull);
    });

    testWidgets('a quick tap back during an adjacent animation wins',
        (t) async {
      final (calls, _) = await _pumpHarness(t, 0);
      await t.tap(find.byKey(const ValueKey('tab-1')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      // Early enough that the next frame is still nearer Utama than Explore.
      expect(_page(t), inExclusiveRange(0, 0.3));
      await t.tap(find.byKey(const ValueKey('tab-0')));
      await _frames(t);
      expect(find.text('[tab 0]'), findsOneWidget);
      expect(_page(t), 0);
      expect(calls, isEmpty);
    });

    testWidgets('adjacent tabs still animate', (t) async {
      await _pumpHarness(t, 0);
      await t.tap(find.byKey(const ValueKey('tab-1')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(_page(t), inExclusiveRange(0, 1));
      await t.pumpAndSettle();
      expect(_page(t), 1);
      expect(find.text('[tab 1]'), findsOneWidget);
    });

    testWidgets(
        'a touch that stops an adjacent animation keeps tab and page '
        'in sync', (t) async {
      await _pumpHarness(t, 0);
      await t.tap(find.byKey(const ValueKey('tab-1')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 20));
      final g = await t.startGesture(t.getCenter(find.byType(PageView)));
      await t.pump(const Duration(milliseconds: 50));
      await g.up();
      await t.pumpAndSettle();
      final page = _page(t);
      expect(page, anyOf(0, 1));
      expect(find.text('[tab ${page.toInt()}]'), findsOneWidget,
          reason: 'bottom tab does not match the visible page');
    });

    testWidgets('swipes still select adjacent tabs', (t) async {
      final (calls, _) = await _pumpHarness(t, 0);
      await t.drag(find.byType(PageView), const Offset(-500, 0));
      await t.pumpAndSettle();
      expect(find.text('[tab 1]'), findsOneWidget);
      await t.drag(find.byType(PageView), const Offset(500, 0));
      await t.pumpAndSettle();
      expect(find.text('[tab 0]'), findsOneWidget);
      expect(calls, [1, 0]);
    });
  });

  group('go_router shell', () {
    for (final start in ['/profile', '/history']) {
      testWidgets('$start -> /home never visits or builds another branch',
          (t) async {
        final built = <String, int>{};
        final router = _router(built, start);
        final visited = <String>[];
        router.routerDelegate.addListener(() => visited
            .add(router.routerDelegate.currentConfiguration.uri.toString()));
        addTearDown(router.dispose);
        await t.pumpWidget(MaterialApp.router(routerConfig: router));
        await t.pumpAndSettle();
        visited.clear();
        await t.tap(find.byKey(const ValueKey('tab-0')));
        await _frames(t);
        expect(
            router.routerDelegate.currentConfiguration.uri.toString(), '/home');
        expect(find.text('[tab 0]'), findsOneWidget);
        expect(visited.where((l) => l != '/home'), isEmpty,
            reason: 'intermediate goBranch calls: $visited');
        expect(built['explore'], isNull, reason: 'Explore branch was built');
      });
    }

    testWidgets('swipe home <-> explore follows the page and the tab',
        (t) async {
      final built = <String, int>{};
      final router = _router(built, '/home');
      addTearDown(router.dispose);
      await t.pumpWidget(MaterialApp.router(routerConfig: router));
      await t.pumpAndSettle();
      await t.drag(find.byType(PageView), const Offset(-500, 0));
      await t.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          '/explore');
      expect(find.text('[tab 1]'), findsOneWidget);
      expect(built['explore'], 1);
      await t.drag(find.byType(PageView), const Offset(500, 0));
      await t.pumpAndSettle();
      expect(
          router.routerDelegate.currentConfiguration.uri.toString(), '/home');
      expect(find.text('[tab 0]'), findsOneWidget);
    });
  });
}
