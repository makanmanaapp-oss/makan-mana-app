// Skrin Feed Makan: feed, carian, halaman siaran, balasan dan berdekatan.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/constants/app_colors.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/services/social_service.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_controller.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/groups/group_providers.dart';
import 'package:makan_mana/features/social/checkin_place.dart';
import 'package:makan_mana/features/social/comment_sheet.dart';
import 'package:makan_mana/features/social/feed_screen.dart';
import 'package:makan_mana/features/social/food_profile.dart';
import 'package:makan_mana/features/social/post_card.dart';
import 'package:makan_mana/features/social/saved_posts.dart';
import 'package:makan_mana/features/social/social_providers.dart';
import 'package:makan_mana/features/social/threads/nearby_feed.dart';
import 'package:makan_mana/features/social/threads/post_screen.dart';
import 'package:makan_mana/features/social/threads/post_text.dart';
import 'package:makan_mana/features/social/threads/search_screen.dart';
import 'package:makan_mana/features/social/threads/thread_pages.dart';
import 'package:makan_mana/features/social/threads/thread_places.dart';
import 'package:makan_mana/repositories/event_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/makanmana_golden_fonts.dart';

final _start = DateTime.now().subtract(const Duration(minutes: 5));

FeedPostData _post(int age,
        {String? text, Map<String, dynamic> more = const {}}) =>
    FeedPostData(id: 'p$age', data: {
      'authorUid': 'u${age % 7}',
      'displayName': 'Orang ${age % 7}',
      'text': text ?? 'Siaran nombor $age',
      'likeCount': 0,
      'visibility': 'public',
      'status': 'active',
      'createdAt': Timestamp.fromDate(_start.subtract(Duration(hours: age))),
      ...more,
    });

String _t(String key, [String lang = 'ms']) =>
    AppLocalizations(Locale(lang)).t(key);

class _Social extends SocialService {
  _Social({this.fails = false}) : super(firebaseReady: false);
  final bool fails;
  final calls = <String>[];
  Future<void> _did(String what) async {
    calls.add(what);
    if (fails) throw StateError('x');
  }

  @override
  Future<void> reportContent({
    required String targetType,
    String? targetId,
    String? targetUid,
    String reason = '',
  }) =>
      _did('report $targetType $targetId $targetUid $reason');
  @override
  Future<void> blockUser(String targetUid, {bool block = true}) =>
      _did('block $targetUid');
}

late SharedPreferences _prefs;

class _Server {
  _Server(this.all);

  /// Semua siaran, terkini dahulu.
  List<FeedPostData> all;
  final feed = StreamController<List<FeedPostData>>.broadcast();
  int pages = 0;
  bool down = false;

  Stream<List<FeedPostData>> live() async* {
    yield all.take(50).toList();
    yield* feed.stream;
  }

  Future<PostPage> read(
      {Timestamp? from,
      required int limit,
      List<String> authors = const []}) async {
    pages++;
    if (down) throw StateError('x');
    final at = [
      for (final p in all)
        if (from == null ||
            (p.data['createdAt'] as Timestamp).compareTo(from) <= 0)
          p,
    ];
    return mergePostPages(
        [(full: at.length >= limit, posts: at.take(limit).toList())],
        from: from);
  }
}

Future<GoRouter> _open(
  WidgetTester tester,
  _Server server, {
  String at = '/social',
  List<Override> extra = const [],
  Map<String, List<FeedPostData>> comments = const {},
  Size size = const Size(390, 844),
  double scale = 1,
  String lang = 'ms',
  bool dark = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final wasDark = AppColors.threadsDark;
  AppColors.threadsDark = dark;
  addTearDown(() => AppColors.threadsDark = wasDark);
  Widget named(String name) => Scaffold(body: Text('skrin:$name'));
  final errors = FlutterError.onError;
  FlutterError.onError = (d) {
    // ignore: avoid_print
    print('RALAT ${d.toString().split('\n').take(12).join(' / ')}');
    errors?.call(d);
  };
  addTearDown(() => FlutterError.onError = errors);
  final router = GoRouter(initialLocation: at, routes: [
    GoRoute(path: '/social', builder: (_, __) => const FeedScreen()),
    GoRoute(
        path: '/dekat', builder: (_, __) => const Scaffold(body: NearbyFeed())),
    GoRoute(
        path: '/social/search',
        builder: (_, s) =>
            ThreadSearchScreen(query: s.uri.queryParameters['q'] ?? '')),
    GoRoute(
        path: '/social/post/:id',
        builder: (_, s) => PostScreen(
            postId: s.pathParameters['id']!,
            initial: s.extra as FeedPostData?)),
    GoRoute(
        path: '/u/:id',
        builder: (_, s) => named('u/${s.pathParameters['id']}')),
    GoRoute(
        path: '/groups/:id',
        builder: (_, s) => named('g/${s.pathParameters['id']}')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      firebaseReadyProvider.overrideWithValue(false),
      sharedPreferencesProvider.overrideWithValue(_prefs),
      eventRepositoryProvider
          .overrideWithValue(EventRepository(firebaseReady: false)),
      socialClockProvider.overrideWith((ref) => Stream.value(DateTime.now())),
      publicFeedProvider.overrideWith((ref) => server.live()),
      postPageReaderProvider.overrideWithValue(server.read),
      postByIdProvider.overrideWith((ref, id) =>
          Stream.value(server.all.where((p) => p.id == id).firstOrNull)),
      commentsProvider
          .overrideWith((ref, id) => Stream.value(comments[id] ?? const [])),
      peopleSearchProvider.overrideWith((ref, q) async => const <String>[]),
      ...extra,
    ],
    child: MaterialApp.router(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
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
      routerConfig: router,
    ),
  ));
  await _settle(tester);
  return router;
}

Future<void> _settle(WidgetTester tester, [int times = 14]) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

String _where(GoRouter r) =>
    r.routerDelegate.currentConfiguration.last.matchedLocation;

Finder get _feed => find.byType(ListView).hitTestable().first;

void main() {
  setUpAll(loadMakanManaGoldenFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('feed', () {
    testWidgets('menatal memuat siaran lama sehingga habis', (tester) async {
      final server = _Server([for (var i = 0; i < 90; i++) _post(i)]);
      await _open(tester, server);
      expect(find.text('Siaran nombor 0'), findsOneWidget);
      for (var i = 0;
          i < 60 && find.text(_t('threadsEnd')).evaluate().isEmpty;
          i++) {
        await tester.drag(_feed, const Offset(0, -900));
        await _settle(tester, 3);
      }
      expect(find.text(_t('threadsEnd')), findsOneWidget);
      expect(find.text('Siaran nombor 89'), findsOneWidget);
      expect(server.pages, lessThan(6));
      expect(tester.takeException(), isNull);
    });

    testWidgets('siaran baharu menunggu ketika sedang membaca', (tester) async {
      final server = _Server([for (var i = 10; i < 60; i++) _post(i)]);
      await _open(tester, server);
      await tester.drag(_feed, const Offset(0, -700));
      await _settle(tester);
      final before = tester.widgetList<PostCard>(find.byType(PostCard)).first;
      final top = tester.getTopLeft(find.byWidget(before));

      server.all = [_post(1, text: 'Siaran terbaru!'), _post(2), ...server.all];
      server.feed.add(server.all.take(50).toList());
      await _settle(tester);
      final pill = find.text(_t('threadsNewPosts').replaceFirst('{n}', '2'));
      expect(pill, findsOneWidget);
      expect(
          tester.getTopLeft(find.byWidgetPredicate(
              (w) => w is PostCard && w.post.id == before.post.id)),
          top,
          reason: 'siaran yang sedang dibaca tidak berganjak');

      await tester.tap(pill);
      await _settle(tester, 12);
      expect(find.text('Siaran terbaru!'), findsOneWidget);
      expect(pill, findsNothing);
    });

    testWidgets('kemas kini yang gagal mengekalkan siaran yang ada',
        (tester) async {
      final server = _Server([_post(1), _post(2)]);
      await _open(tester, server);
      server.feed.addError(StateError('x'));
      await _settle(tester);
      expect(find.text('Siaran nombor 1'), findsOneWidget);
      expect(find.text(_t('feedUnavailable')), findsNothing);
    });

    testWidgets('gagal memuat siaran lama boleh dicuba lagi', (tester) async {
      final server = _Server([for (var i = 0; i < 60; i++) _post(i)])
        ..down = true;
      await _open(tester, server);
      for (var i = 0;
          i < 40 && find.text(_t('threadsOlderFailed')).evaluate().isEmpty;
          i++) {
        await tester.drag(_feed, const Offset(0, -1200));
        await _settle(tester, 3);
      }
      server.down = false;
      await tester.tap(find.text(_t('retryAction')));
      await _settle(tester);
      expect(find.text(_t('threadsOlderFailed')), findsNothing);
      await tester.drag(_feed, const Offset(0, -3000));
      await _settle(tester);
      expect(find.text('Siaran nombor 59'), findsOneWidget);
    });

    testWidgets('ketik siaran membuka halamannya; ikon carian membuka carian',
        (tester) async {
      final router = await _open(tester, _Server([_post(1), _post(2)]));
      await tester.tap(find.text('Siaran nombor 2'));
      await _settle(tester);
      expect(_where(router), '/social/post/p2');
      router.pop();
      await _settle(tester);
      await tester.tap(find.byTooltip(_t('threadsSearch')));
      await _settle(tester);
      expect(_where(router), '/social/search');
    });

    testWidgets('tab kekal di tempatnya selepas bertukar tab', (tester) async {
      await _open(tester, _Server([for (var i = 0; i < 40; i++) _post(i)]),
          extra: [
            trendingFeedProvider.overrideWith((ref) => Stream.value([
                  _post(3, more: {'likeCount': 9})
                ])),
          ]);
      await tester.drag(_feed, const Offset(0, -1500));
      await _settle(tester);
      final seen = tester
          .widgetList<PostCard>(find.byType(PostCard).hitTestable())
          .map((c) => c.post.id)
          .first;
      await tester.tap(find.text(_t('feedTrending')));
      await _settle(tester, 12);
      expect(find.text('Siaran nombor 3'), findsOneWidget);
      await tester.ensureVisible(find.text(_t('feedForYou')));
      await _settle(tester);
      await tester.tap(find.text(_t('feedForYou')));
      await _settle(tester, 20);
      expect(
          tester
              .widgetList<PostCard>(find.byType(PostCard).hitTestable())
              .map((c) => c.post.id)
              .first,
          seen);
      // Ketik tab yang sama sekali lagi: naik ke atas.
      await tester.tap(find.text(_t('feedForYou')));
      await _settle(tester, 12);
      expect(find.text('Siaran nombor 0').hitTestable(), findsOneWidget);
    });

    testWidgets('teks panjang dipendekkan dan boleh dibuka', (tester) async {
      final long = List.filled(60, 'sambal belacan').join(' ');
      await _open(tester, _Server([_post(1, text: long)]));
      expect(find.text(_t('threadsReadMore')), findsOneWidget);
      final short = tester.getSize(find.text(long)).height;
      await tester.tap(find.text(_t('threadsReadMore')));
      await _settle(tester);
      expect(tester.getSize(find.text(long)).height, greaterThan(short));
      expect(find.text(_t('threadsReadLess')), findsOneWidget);
    });
  });

  group('teks siaran', () {
    Future<void> tapPart(WidgetTester tester, String text, String part) async {
      final para = find.text(text);
      final box = tester.renderObject(
              find.descendant(of: para, matching: find.byType(RichText)))
          as dynamic;
      final at = text.indexOf(part) + 2;
      final rect = (box.getBoxesForSelection(
                  TextSelection(baseOffset: at, extentOffset: at + 1))
              as List<TextBox>)
          .first
          .toRect();
      await tester.tapAt(tester.getTopLeft(para) + rect.center);
      await _settle(tester);
    }

    testWidgets('#tag membuka carian; @nama membuka profil', (tester) async {
      const text = 'Terbaik #NasiLemak dengan @siti.makan dan @hantu';
      final router =
          await _open(tester, _Server([_post(1, text: text)]), extra: [
        usernameLookupProvider.overrideWithValue(
            (name) async => name == 'siti.makan' ? 'u9' : null),
      ]);
      await tapPart(tester, text, '#NasiLemak');
      expect(_where(router), '/social/search');
      expect(find.widgetWithText(TextField, '#NasiLemak'), findsOneWidget);
      router.pop();
      await _settle(tester);
      await tapPart(tester, text, '@siti');
      expect(_where(router), '/u/u9');
      router.pop();
      await _settle(tester);
      await tapPart(tester, text, '@hantu');
      expect(
          find.text(_t('threadsUserNotFound').replaceFirst('{name}', 'hantu')),
          findsOneWidget);
      expect(_where(router), '/social');
    });
  });

  group('carian', () {
    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await _settle(tester);
    }

    testWidgets('mencari siaran lama juga, dan berkata sejauh mana',
        (tester) async {
      final server = _Server([
        for (var i = 0; i < 400; i++)
          _post(i, text: i == 180 ? 'Laksa Sarawak power' : null),
      ]);
      await _open(tester, server, at: '/social/search');
      await type(tester, 'laksa');
      await _settle(tester, 20);
      expect(find.textContaining('Laksa Sarawak power'), findsOneWidget);
      expect(server.pages, 3, reason: 'berhenti selepas tiga halaman');
      expect(find.text(_t('threadsSearchOlder')), findsOneWidget);
      expect(find.textContaining('siaran sejak'), findsOneWidget);
      await tester.tap(find.text(_t('threadsSearchOlder')));
      await _settle(tester, 20);
      expect(find.text(_t('threadsSearchedAll').replaceFirst('{n}', '400')),
          findsOneWidget);
      expect(find.text(_t('threadsSearchOlder')), findsNothing);
    });

    testWidgets('tiada hasil dinyatakan dengan jelas', (tester) async {
      await _open(tester, _Server([_post(1)]), at: '/social/search');
      await type(tester, 'zzzz');
      expect(find.text(_t('threadsNoResults').replaceFirst('{q}', 'zzzz')),
          findsOneWidget);
      await type(tester, 'sairan');
      expect(find.text(_t('threadsNearMatch')), findsOneWidget);
      expect(find.byType(PostCard), findsOneWidget);
    });

    testWidgets('orang, grup dan siaran dalam satu senarai; boleh ditapis',
        (tester) async {
      final router = await _open(
        tester,
        _Server([_post(1, text: 'Jom geng tomyam')]),
        at: '/social/search',
        extra: [
          peopleSearchProvider.overrideWith(
              (ref, q) async => q == 'geng' ? ['x1', 'x2', 'x3', 'x4'] : []),
          publicProfileProvider.overrideWith((ref, uid) => Stream.value(
              FoodProfile.fromMap(uid, {'displayName': 'Geng $uid'}))),
          discoverGroupsProvider.overrideWith((ref) => Stream.value(const [
                GroupData(id: 'g1', data: {
                  'name': 'Geng Makan',
                  'privacy': 'public',
                  'memberCount': 4
                }),
                GroupData(
                    id: 'g2', data: {'name': 'Lain', 'privacy': 'public'}),
              ])),
        ],
      );
      await type(tester, 'geng');
      expect(find.text('Geng x3'), findsOneWidget);
      expect(find.text('Geng x4'), findsNothing);
      expect(find.text('Geng Makan'), findsOneWidget);
      expect(find.text('Lain'), findsNothing);
      expect(find.text('Jom geng tomyam'), findsOneWidget);

      await tester.tap(find.text(_t('threadsSeeAll')));
      await _settle(tester);
      expect(find.text('Geng x4'), findsOneWidget);
      expect(find.text('Jom geng tomyam'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, _t('groupsTab')));
      await _settle(tester);
      expect(find.text('Geng x4'), findsNothing);
      await tester.tap(find.text('Geng Makan'));
      await _settle(tester);
      expect(_where(router), '/groups/g1');
    });

    testWidgets('orang yang disekat dan siaran mereka tidak muncul',
        (tester) async {
      await _open(tester, _Server([_post(1), _post(2)]),
          at: '/social/search',
          extra: [
            myBlockedIdsProvider.overrideWith((ref) => Stream.value({'u1'})),
            peopleSearchProvider.overrideWith((ref, q) async => ['u1']),
          ]);
      await type(tester, 'siaran');
      expect(find.text('Siaran nombor 2'), findsOneWidget);
      expect(find.text('Siaran nombor 1'), findsNothing);
      expect(find.text(_t('threadsPeople')), findsOneWidget,
          reason: 'cip penapis sahaja, bukan tajuk hasil');
    });

    testWidgets('carian terdahulu disimpan, boleh diulang dan dibuang',
        (tester) async {
      final server = _Server([_post(1, text: 'Kopi ais #kopi')]);
      final router = await _open(tester, server, at: '/social/search');
      expect(find.text('#kopi'), findsOneWidget, reason: 'tag popular');
      await type(tester, 'kop');
      await type(tester, 'kopi ais');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _settle(tester);
      expect(_prefs.getStringList('feedSearches_'), ['kopi ais']);
      await tester.tap(find.byTooltip(_t('clearAction')));
      await _settle(tester);
      await tester.tap(find.text('kopi ais'));
      await _settle(tester);
      expect(find.byType(PostCard), findsOneWidget);
      router.go('/social/search?q=');
      await tester.tap(find.byTooltip(_t('clearAction')));
      await _settle(tester);
      await tester.tap(find.byTooltip(
          _t('threadsRemoveRecent').replaceFirst('{q}', 'kopi ais')));
      await _settle(tester);
      expect(find.text('kopi ais'), findsNothing);
      expect(_prefs.getStringList('feedSearches_'), isNull);
    });

    testWidgets('pelayan tidak menjawab bukan "tiada hasil"', (tester) async {
      await _open(tester, _Server([]), at: '/social/search', extra: [
        publicFeedProvider.overrideWith((ref) => Stream.error(StateError('x'))),
        peopleSearchProvider
            .overrideWith((ref, q) => Future.error(StateError('x'))),
      ]);
      await type(tester, 'nasi');
      expect(find.text(_t('feedUnavailable')), findsOneWidget);
      expect(find.text(_t('threadsPeopleFailed')), findsOneWidget);
      expect(find.text(_t('threadsNoResults').replaceFirst('{q}', 'nasi')),
          findsNothing);
    });
  });

  group('halaman siaran dan balasan', () {
    FeedPostData c(String id, String text, {String? parent, String by = 'k'}) =>
        FeedPostData(id: id, data: {
          'authorUid': by,
          'displayName': 'Encik $by',
          'text': text,
          'status': 'active',
          'createdAt': Timestamp.fromDate(_start),
          if (parent != null) 'parentCommentId': parent,
        });

    testWidgets('balasan dikumpul di bawah komennya', (tester) async {
      await _open(tester, _Server([_post(1)]),
          at: '/social/post/p1',
          comments: {
            'p1': [
              c('1', 'Komen utama'),
              c('2', 'Komen kedua'),
              c('3', 'Balasan A', parent: '1', by: 'm'),
              c('4', 'Balasan B', parent: '3'),
              c('5', 'Balasan C', parent: '1'),
            ],
          });
      expect(find.text('Siaran nombor 1'), findsOneWidget);
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      double x(String t) => tester.getTopLeft(find.text(t)).dx;
      expect(y('Balasan A'), lessThan(y('Komen kedua')));
      expect(x('Balasan A'), greaterThan(x('Komen utama')));
      expect(find.text(_t('threadsReplyTo').replaceFirst('{name}', 'Encik m')),
          findsOneWidget);
      expect(find.text('Balasan C'), findsNothing);
      await tester
          .tap(find.text(_t('threadsMoreReplies').replaceFirst('{n}', '1')));
      await _settle(tester);
      expect(find.text('Balasan C'), findsOneWidget);
    });

    testWidgets('Balas memilih komen itu, dan boleh dibatalkan',
        (tester) async {
      await _open(tester, _Server([_post(1)]),
          at: '/social/post/p1',
          comments: {
            'p1': [c('1', 'Komen utama')]
          });
      final reply =
          find.text(_t('threadsReplyTo').replaceFirst('{name}', 'Encik k'));
      expect(reply, findsNothing);
      await tester.tap(find.text(_t('replyAction')));
      await _settle(tester);
      expect(reply, findsOneWidget);
      expect(
          tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
          isTrue);
      // Papan kekunci mesti bersambung ke kotak ini, bukan sekadar fokus.
      expect(tester.testTextInput.hasAnyClients, isTrue);
      tester.testTextInput.enterText('Setuju');
      await _settle(tester);
      expect(find.widgetWithText(TextField, 'Setuju'), findsOneWidget);
      await tester.tap(find.byTooltip(_t('threadsCancelReply')));
      await _settle(tester);
      expect(reply, findsNothing);
    });

    testWidgets('komen orang lain boleh dilaporkan; hasil sebenar dinyatakan',
        (tester) async {
      for (final fails in [false, true]) {
        final social = _Social(fails: fails);
        await _open(tester, _Server([_post(1)]),
            at: '/social/post/p1',
            comments: {
              'p1': [c('c9', 'Komen kasar')]
            },
            extra: [
              socialServiceProvider.overrideWithValue(social)
            ]);
        await tester.tap(find.byTooltip(_t('threadsCommentOptions')));
        await _settle(tester);
        await tester.tap(find.text(_t('report')));
        await _settle(tester);
        expect(social.calls, ['report comment c9 k feed_posts/p1/comments/c9']);
        expect(find.text(_t(fails ? 'actionFailed' : 'reportSent')),
            findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('komen gagal dimuat boleh dicuba lagi', (tester) async {
      var tries = 0;
      await _open(tester, _Server([_post(1)]), at: '/social/post/p1', extra: [
        commentsProvider.overrideWith((ref, id) => tries++ == 0
            ? Stream.error(StateError('x'))
            : Stream.value([c('1', 'Akhirnya')])),
      ]);
      expect(find.text(_t('threadsCommentsFailed')), findsOneWidget);
      expect(find.text(_t('noComments')), findsNothing);
      await tester.tap(find.text(_t('retryAction')));
      await _settle(tester);
      expect(find.text('Akhirnya'), findsOneWidget);
    });

    testWidgets('lebih seratus komen boleh dimuat seterusnya', (tester) async {
      final asked = <Object>[];
      await _open(tester, _Server([_post(1)]),
          at: '/social/post/p1',
          comments: {
            'p1': [for (var i = 0; i < 100; i++) c('$i', 'Komen $i')],
          },
          extra: [
            laterCommentsProvider.overrideWithValue((id, after) async {
              asked.add(after);
              return [c('100', 'Komen keseratus satu')];
            }),
          ]);
      final list = find.byType(ListView);
      final more = find.text(_t('threadsMoreComments'));
      for (var i = 0; i < 80 && more.evaluate().isEmpty; i++) {
        await tester.drag(list, const Offset(0, -700));
        await _settle(tester, 2);
      }
      await tester.ensureVisible(more);
      await tester.tap(more);
      await _settle(tester);
      expect(find.text('Komen keseratus satu'), findsOneWidget);
      expect(more, findsNothing);
      expect(asked, hasLength(1));
    });

    testWidgets('siaran yang dipadam dan komen yang ditutup', (tester) async {
      final router = await _open(
          tester,
          _Server([
            _post(1, more: {'commentEnabled': false})
          ]),
          at: '/social/post/p1');
      expect(find.text(_t('threadsCommentsClosed')), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      router.go('/social/post/tiada');
      await _settle(tester);
      expect(find.text(_t('threadsPostGone')), findsOneWidget);
      await tester.tap(find.text(_t('threadsBackToFeed')));
      await _settle(tester);
      expect(_where(router), '/social');
    });

    testWidgets('sheet komen masih berfungsi', (tester) async {
      await _open(tester, _Server([_post(1)]), comments: {
        'p1': [c('1', 'Dalam sheet')]
      });
      await tester.tap(find.byIcon(Icons.mode_comment_outlined));
      await _settle(tester, 12);
      expect(find.byType(CommentThread), findsOneWidget);
      expect(find.text('Dalam sheet'), findsOneWidget);
    });
  });

  group('berdekatan', () {
    const here = (latitude: 3.1, longitude: 101.6);
    FeedPostData at(int age, String name) =>
        _post(age, text: 'Makan di $name', more: {
          'type': 'checkin',
          'placeName': name,
          'areaLabel': 'Jalan $name'
        });
    CheckinPlace shop(String name, double lat) => CheckinPlace(
        name: name,
        address: 'Jalan $name',
        provider: 'makanmana',
        lat: lat,
        lng: 101.6);
    List<Override> own(OwnDataPoint? hint, {ShopFinder? find}) => [
          ownDataSettingsProvider.overrideWithValue(const OwnDataSettings(
              enabled: true,
              origin: 'https://x.supabase.co',
              publishableKey: 'sb_publishable_test')),
          ownDataLocationHintProvider.overrideWithValue(() => hint),
          shopFinderProvider.overrideWithValue(find ??
              (name, near, {required everywhere}) async => [
                    if (name == 'Dekat') shop('Dekat', 3.11),
                    if (name == 'Jauh') shop('Jauh', 4.5),
                  ]),
        ];

    testWidgets('hanya kedai yang dekat, dengan jaraknya', (tester) async {
      await _open(tester, _Server([at(1, 'Jauh'), at(2, 'Dekat'), _post(3)]),
          at: '/dekat', extra: own(here));
      expect(find.text('Makan di Dekat'), findsOneWidget);
      expect(find.text('Makan di Jauh'), findsNothing);
      expect(find.text('Siaran nombor 3'), findsNothing);
      expect(find.text(_t('threadsAway').replaceFirst('{km}', '1.1')),
          findsOneWidget);
    });

    testWidgets('tanpa lokasi, bertanya dahulu; penolakan diterangkan',
        (tester) async {
      OwnDataPoint? gps;
      await _open(tester, _Server([at(2, 'Dekat')]), at: '/dekat', extra: [
        ...own(null),
        ownDataLocationReaderProvider.overrideWithValue(() async => gps),
      ]);
      expect(find.text(_t('threadsNearbyAsk')), findsOneWidget);
      await tester.tap(find.text(_t('threadsNearbyUse')));
      await _settle(tester);
      expect(find.text(_t('threadsNearbyNoLocation')), findsOneWidget);
      expect(find.text(_t('exploreOpenSettings')), findsOneWidget);
      gps = here;
      await tester.tap(find.text(_t('retryAction')));
      await _settle(tester);
      expect(find.text('Makan di Dekat'), findsOneWidget);
    });

    testWidgets('data kedai gagal: berkata begitu, bukan "tiada siaran"',
        (tester) async {
      var down = true;
      await _open(tester, _Server([at(2, 'Dekat')]),
          at: '/dekat',
          extra: own(here,
              find: (name, near, {required everywhere}) async =>
                  down ? throw StateError('x') : [shop('Dekat', 3.11)]));
      expect(find.text(_t('threadsNearbyFailed')), findsOneWidget);
      down = false;
      await tester.tap(find.text(_t('retryAction')));
      await _settle(tester);
      expect(find.text('Makan di Dekat'), findsOneWidget);
    });

    testWidgets(
        'tiada yang dekat: mencari siaran lama dahulu, kemudian memberitahu',
        (tester) async {
      final server = _Server([for (var i = 0; i < 70; i++) at(i, 'Jauh')]);
      await _open(tester, server, at: '/dekat', extra: own(here));
      await _settle(tester, 20);
      expect(find.text(_t('threadsNearbyEmpty').replaceFirst('{km}', '15')),
          findsOneWidget);
      expect(server.pages, inInclusiveRange(1, 2));
    });

    testWidgets('binaan tanpa data sendiri memaparkan siaran kedai tanpa jarak',
        (tester) async {
      await _open(tester, _Server([at(2, 'Dekat'), _post(3)]), at: '/dekat');
      expect(find.text('Makan di Dekat'), findsOneWidget);
      expect(find.text('Siaran nombor 3'), findsNothing);
      expect(find.textContaining('km dari anda'), findsNothing);
    });
  });

  group('muat pada skrin kecil, teks besar dan setiap bahasa', () {
    final rich = [
      _post(1,
          text: 'Nasi lemak #sedap @siti https://contoh.my/menu '
              '${List.filled(40, 'sangat sedap').join(' ')}',
          more: {
            'type': 'checkin',
            'placeName': 'Restoran Nasi Lemak Antarabangsa Kampung Baru',
            'areaLabel': 'Jalan Raja Muda Musa, Kampung Baru',
            'displayName': 'Nama Yang Sangat Panjang Sekali Bin Panjang',
            'moodTags': ['Pedas', 'Berbaloi'],
            'likeCount': 1234,
          }),
      _post(2),
    ];
    for (final (lang, dark) in [
      ('ms', false), ('en', true), ('zh', false), ('ta', true), //
    ]) {
      testWidgets('$lang ${dark ? 'gelap' : 'terang'}', (tester) async {
        for (final path in [
          '/social',
          '/social/search',
          '/social/search?q=nasi',
          '/social/post/p1',
        ]) {
          await _open(tester, _Server(rich),
              at: path,
              size: const Size(320, 640),
              scale: 1.6,
              lang: lang,
              dark: dark,
              comments: {
                'p1': [
                  FeedPostData(id: 'c1', data: {
                    'authorUid': 'k',
                    'displayName':
                        'Nama Yang Sangat Panjang Sekali Bin Panjang',
                    'text': 'Betul #setuju',
                    'createdAt': Timestamp.fromDate(_start),
                  }),
                  FeedPostData(id: 'c2', data: {
                    'authorUid': 'm',
                    'displayName': 'M',
                    'text': 'Ya',
                    'parentCommentId': 'c1',
                    'createdAt': Timestamp.fromDate(_start),
                  }),
                ],
              });
          expect(tester.takeException(), isNull, reason: '$lang $path');
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  });
}
