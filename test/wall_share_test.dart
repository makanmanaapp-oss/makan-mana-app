// Dinding grup: kongsi kedai, profil dan siaran, senarai yang ringan, dan komen.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/constants/app_colors.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/services/social_service.dart';
import 'package:makan_mana/core/widgets/food_avatar.dart';
import 'package:makan_mana/features/groups/group_activity.dart';
import 'package:makan_mana/features/groups/group_hub_screen.dart';
import 'package:makan_mana/features/groups/group_providers.dart';
import 'package:makan_mana/features/groups/shop_finder.dart';
import 'package:makan_mana/features/groups/wall_cards.dart';
import 'package:makan_mana/features/groups/wall_comments.dart';
import 'package:makan_mana/features/groups/wall_share.dart';
import 'package:makan_mana/features/social/checkin_place.dart';
import 'package:makan_mana/features/social/food_profile.dart';
import 'package:makan_mana/features/social/post_card.dart';
import 'package:makan_mana/features/social/saved_posts.dart';
import 'package:makan_mana/features/social/social_providers.dart';
import 'package:makan_mana/models/place_summary.dart';
import 'package:makan_mana/repositories/auth_repository.dart';

const _me = 'saya';

class _User implements User {
  @override
  String get uid => _me;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Auth extends AuthRepository {
  _Auth() : super(firebaseReady: false);
  @override
  User? get currentUser => _User();
}

class _Social extends SocialService {
  _Social({this.down = const {}}) : super(firebaseReady: false);
  Set<String> down;
  final sent = <Map<String, Object?>>[];

  @override
  Future<String?> createPost({
    required String uid,
    String text = '',
    dynamic image,
    dynamic images,
    void Function(int done, int total)? onUploadProgress,
    String? groupId,
    String visibility = 'public',
    String postType = 'food_post',
    Map<String, dynamic>? payload,
    String? placeId,
    String? placeName,
    Map<String, dynamic>? checkinPlace,
    String? areaLabel,
    String? menuName,
    double? totalSpend,
    int? userRating,
    List<String>? moodTags,
  }) async {
    if (down.contains(groupId ?? 'feed')) throw StateError('gagal');
    sent.add({
      'to': groupId ?? 'feed',
      'text': text,
      'type': postType,
      'visibility': visibility,
      'placeId': placeId,
      ...?payload,
    });
    return 'baru';
  }
}

PlaceSummary _shop([String id = 'src-osm-1']) => PlaceSummary(
      placeId: id,
      name: 'Warung Satay Pak Mat',
      cuisine: 'Satay',
      emoji: '🍢',
      rating: 0,
      userRatingCount: 0,
      priceLevel: 1,
      distanceKm: 1,
      isOpen: true,
      matchScore: 80,
      matchReasonKeys: const [],
      address: 'Jalan 7, Shah Alam',
    );

GroupData _group(String id, String name,
        {String privacy = 'private', String status = 'active'}) =>
    GroupData(id: id, data: {
      'name': name,
      'emoji': '🍜',
      'privacy': privacy,
      'status': status,
      'memberCount': 4,
      'ownerUid': 'u1',
    });

FeedPostData _post(int i, {Map<String, dynamic> more = const {}}) =>
    FeedPostData(id: 'p$i', data: {
      'authorUid': 'u${i % 5}',
      'displayName': 'Orang $i',
      'text': 'Siaran grup $i',
      'type': 'status',
      'postType': 'food_post',
      'status': 'active',
      'visibility': 'group_only',
      'groupId': 'g1',
      'commentCount': 0,
      'createdAt': Timestamp.now(),
      ...more,
    });

const _roles = {'g1': 'member', 'g2': 'owner', 'g3': 'viewer', 'g4': 'member'};
final _groups = {
  'g1': _group('g1', 'Geng Lunch'),
  'g2': _group('g2', 'Awam Shah Alam', privacy: 'public'),
  'g3': _group('g3', 'Baca Sahaja'),
  'g4': _group('g4', 'Sudah Dipadam', status: 'deleted'),
};

List<Override> _overrides(
  SocialService social, {
  Stream<Set<String>>? mine,
  List<FeedPostData> posts = const [],
  Map<String, List<FeedPostData>> comments = const {},
  Map<String, FeedPostData> originals = const {},
}) =>
    [
      firebaseReadyProvider.overrideWithValue(false),
      socialClockProvider.overrideWith((ref) => Stream.value(DateTime.now())),
      authRepositoryProvider.overrideWithValue(_Auth()),
      socialServiceProvider.overrideWithValue(social),
      myGroupIdsProvider.overrideWith(
          (ref) => mine ?? Stream.value(const {'g1', 'g2', 'g3', 'g4'})),
      groupProvider.overrideWith((ref, id) => Stream.value(_groups[id])),
      myGroupRoleProvider.overrideWith((ref, id) => Stream.value(_roles[id])),
      groupFeedProvider.overrideWith((ref, id) => Stream.value(posts)),
      groupPollsProvider.overrideWith((ref, id) => Stream.value(const [])),
      groupStatusProvider.overrideWith((ref, id) => Stream.value(const [])),
      groupQuickStatsProvider
          .overrideWith((ref, id) => const GroupQuickStats()),
      commentPreviewProvider
          .overrideWith((ref, id) => Stream.value(comments[id] ?? const [])),
      postByIdProvider.overrideWith((ref, id) => Stream.value(originals[id])),
      publicProfileProvider
          .overrideWith((ref, uid) => Stream.value(FoodProfile.fromMap(uid, {
                'displayName': 'Nama Terkini $uid',
                'username': 'nama_$uid',
              }))),
    ];

late GoRouter _router;

Widget _app(Widget home, List<Override> overrides,
    {String lang = 'ms', ThemeData? theme}) {
  Widget page(String name, GoRouterState s) =>
      Scaffold(body: Text('$name:${s.pathParameters['id']}'));
  _router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => home),
    GoRoute(path: '/restaurant/:id', builder: (_, s) => page('kedai', s)),
    GoRoute(path: '/u/:id', builder: (_, s) => page('profil', s)),
    GoRoute(path: '/groups/:id', builder: (_, s) => page('grup', s)),
    GoRoute(path: '/social/post/:id', builder: (_, s) => page('siaran', s)),
  ]);
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp.router(
      theme: theme ?? AppTheme.light(),
      locale: Locale(lang),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: _router,
    ),
  );
}

Widget _opener(WallShare share, {Future<void> Function()? otherApps}) =>
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              showWallShareSheet(context, share, otherApps: otherApps),
          child: const Text('buka'),
        ),
      ),
    );

Future<void> _open(WidgetTester t, Widget app) async {
  await t.pumpWidget(app);
  await t.pump();
  await t.pump();
}

void main() {
  group('kad', () {
    test('kedai pergi dan balik tanpa hilang maklumat', () {
      final share = WallShare.read(WallShare.place(_shop()).toPayload())!;
      expect(share.kind, WallKind.place);
      expect(share.id, 'src-osm-1');
      expect(share.headline, 'Warung Satay Pak Mat');
      expect(share.subtitle, 'Satay · Jalan 7, Shah Alam');
      expect(share.category, 'Satay');
    });

    test('kandungan orang lain disemak sebelum dipapar atau dibuka', () {
      Map<String, Object?> card(Object? id, [Object? headline = 'Kedai']) =>
          {'card': 'place', 'cardId': id, 'headline': headline};
      expect(WallShare.read(card('src-1')), isNotNull);
      for (final bad in <Object?>[
        '',
        '../settings',
        'a/b',
        'x' * 129,
        'ada ruang',
        7,
        null,
        ['src-1'],
      ]) {
        expect(WallShare.read(card(bad)), isNull, reason: '$bad');
      }
      expect(WallShare.read(card('src-1', '')), isNull);
      expect(WallShare.read(card('src-1', 9)), isNull);
      expect(WallShare.read({'card': 'admin', 'cardId': 'src-1'}), isNull);
      expect(WallShare.read(null), isNull);
      expect(WallShare.read('teks'), isNull);
      expect(WallShare.read({'headline': 'Kad lama'}), isNull);
      final long = WallShare.read(card('src-1', 'k' * 5000))!;
      expect(long.headline.length, lessThanOrEqualTo(90));
    });

    test('siaran yang dikongsi hanya menyimpan pautan', () {
      expect(WallShare.post('abc').toPayload(),
          {'card': 'post', 'cardId': 'abc', 'headline': 'Feed Makan'});
    });

    test('siaran peribadi atau siaran grup tidak boleh dikongsi semula', () {
      const open = {'visibility': 'public', 'status': 'active'};
      expect(canShareToWall(open), isTrue);
      expect(canShareToWall({...open, 'visibility': 'group_only'}), isFalse);
      expect(canShareToWall({...open, 'visibility': 'private'}), isFalse);
      expect(
          canShareToWall({...open, 'visibility': 'followers_only'}), isFalse);
      expect(canShareToWall({...open, 'groupId': 'g1'}), isFalse);
      expect(canShareToWall({...open, 'status': 'hidden'}), isFalse);
      expect(canShareToWall({...open, 'type': 'auto'}), isFalse);
    });

    testWidgets('kad kedai dan profil membuka yang asal', (t) async {
      await _open(
          t,
          _app(
              Scaffold(
                body: Column(children: [
                  WallCard(share: WallShare.place(_shop())),
                  WallCard(
                      share: WallShare.profile(FoodProfile.fromMap(
                          'u9', const {'displayName': 'Nama Lama'}))),
                ]),
              ),
              _overrides(_Social())));
      // Nama profil ialah yang terkini, bukan yang disalin semasa dikongsi.
      expect(find.text('Nama Terkini u9'), findsOneWidget);
      expect(find.text('Nama Lama'), findsNothing);
      await t.tap(find.text('Warung Satay Pak Mat'));
      await t.pumpAndSettle();
      expect(find.text('kedai:src-osm-1'), findsOneWidget);
      _router.pop();
      await t.pumpAndSettle();
      await t.tap(find.text('Nama Terkini u9'));
      await t.pumpAndSettle();
      expect(find.text('profil:u9'), findsOneWidget);
    });

    testWidgets('kedai yang belum disemak ditanda pada kad', (t) async {
      await _open(
          t,
          _app(Scaffold(body: WallCard(share: WallShare.place(_shop()))),
              _overrides(_Social())));
      expect(find.text('Belum disahkan · Satay · Jalan 7, Shah Alam'),
          findsOneWidget);
    });

    test('aktiviti terkini menamakan kedai yang dikongsi tanpa nota', () {
      String latest(Object? payload) =>
          computeGroupStats(polls: const [], bills: const [], posts: [
            {'displayName': 'Ali', 'text': '', 'payload': payload}
          ]).latestActivityText;
      expect(latest(WallShare.place(_shop()).toPayload()),
          'Ali · Warung Satay Pak Mat');
      expect(latest(WallShare.post('abc').toPayload()), 'Ali');
      expect(latest({'card': 'place', 'headline': 9}), 'Ali');
      expect(latest(null), 'Ali');
    });

    testWidgets('siaran asal yang dipadam tidak meninggalkan kandungan',
        (t) async {
      await _open(
          t,
          _app(Scaffold(body: WallCard(share: WallShare.post('hilang'))),
              _overrides(_Social())));
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    });

    testWidgets('kad kongsi lama boleh dibaca dalam mod cerah', (t) async {
      AppColors.threadsDark = false;
      addTearDown(() => AppColors.threadsDark = true);
      final old = _post(1, more: {
        'postType': 'budget_insight',
        'payload': {'headline': 'Jimat RM20', 'subtitle': 'minggu ini'},
      });
      await _open(
          t, _app(Scaffold(body: PostCard(post: old)), _overrides(_Social())));
      final text = t.widget<Text>(find.text('Jimat RM20')).style!.color!;
      final box = t
          .widgetList<Container>(find.ancestor(
              of: find.text('Jimat RM20'), matching: find.byType(Container)))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .first;
      final a = text.computeLuminance() + 0.05;
      final b = box.color!.computeLuminance() + 0.05;
      expect(a > b ? a / b : b / a, greaterThan(4.5));
    });
  });

  group('lembaran kongsi', () {
    testWidgets('menyenaraikan grup peribadi; bukan yang baca sahaja/dipadam',
        (t) async {
      await _open(
          t, _app(_opener(WallShare.place(_shop())), _overrides(_Social())));
      await t.tap(find.text('buka'));
      await t.pumpAndSettle();
      expect(find.text('Geng Lunch'), findsOneWidget);
      expect(find.textContaining('Grup peribadi'), findsOneWidget);
      expect(find.text('Awam Shah Alam'), findsOneWidget);
      expect(find.text('Baca Sahaja'), findsNothing);
      expect(find.text('Sudah Dipadam'), findsNothing);
      final send =
          t.widget<FilledButton>(find.byKey(const Key('kongsi-hantar')));
      expect(send.onPressed, isNull, reason: 'belum memilih tempat');
    });

    testWidgets('menghantar kad dan nota ke grup yang dipilih', (t) async {
      final social = _Social();
      await _open(
          t, _app(_opener(WallShare.place(_shop())), _overrides(social)));
      await t.tap(find.text('buka'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('kongsi-nota')), ' Jom Jumaat? ');
      await t.tap(find.byKey(const Key('kongsi-ke-g1')));
      await t.pump();
      await t.tap(find.byKey(const Key('kongsi-hantar')));
      await t.pumpAndSettle();
      expect(social.sent, [
        {
          'to': 'g1',
          'text': 'Jom Jumaat?',
          'type': 'suggestion_result',
          'visibility': 'group_only',
          'placeId': 'src-osm-1',
          'card': 'place',
          'cardId': 'src-osm-1',
          'headline': 'Warung Satay Pak Mat',
          'subtitle': 'Satay · Jalan 7, Shah Alam',
          'category': 'Satay',
        }
      ]);
      expect(find.byType(WallShareSheet), findsNothing);
      expect(find.text('Sudah dikongsi ke Geng Lunch.'), findsOneWidget);
      await t.tap(find.text('Buka grup'));
      await t.pumpAndSettle();
      expect(find.text('grup:g1'), findsOneWidget);
    });

    testWidgets('sebahagian gagal: jujur, dan cubaan kedua tidak menduplikasi',
        (t) async {
      final social = _Social(down: {'g2'});
      await _open(
          t, _app(_opener(WallShare.place(_shop())), _overrides(social)));
      await t.tap(find.text('buka'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('kongsi-ke-g1')));
      await t.tap(find.byKey(const Key('kongsi-ke-g2')));
      await t.pump();
      await t.tap(find.byKey(const Key('kongsi-hantar')));
      await t.pumpAndSettle();
      expect(find.text('Dikongsi ke 1. Tidak berjaya: Awam Shah Alam.'),
          findsOneWidget);
      social.down = const {};
      await t.tap(find.byKey(const Key('kongsi-hantar')));
      await t.pumpAndSettle();
      expect([for (final s in social.sent) s['to']], ['g1', 'g2']);
      expect(find.text('Sudah dikongsi ke 2 tempat.'), findsOneWidget);
    });

    testWidgets('siaran tidak ditawarkan ke Feed Makan; kedai ditawarkan',
        (t) async {
      var outside = 0;
      await _open(
          t,
          _app(_opener(WallShare.post('abc'), otherApps: () async => outside++),
              _overrides(_Social())));
      await t.tap(find.text('buka'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('kongsi-ke-feed')), findsNothing);
      await t.tap(find.text('Aplikasi lain'));
      await t.pumpAndSettle();
      expect(outside, 1);
      expect(find.byType(WallShareSheet), findsNothing);
    });

    testWidgets('gagal memuatkan grup bukan "tiada grup"', (t) async {
      await _open(
          t,
          _app(_opener(WallShare.place(_shop())),
              _overrides(_Social(), mine: Stream.error(StateError('x')))));
      await t.tap(find.text('buka'));
      await t.pumpAndSettle();
      expect(find.text('Senarai grup tidak dapat dimuatkan.'), findsOneWidget);
      expect(find.text('Cipta grup'), findsNothing);
    });

    for (final lang in const ['ms', 'en', 'zh', 'ta']) {
      testWidgets('muat pada telefon kecil dengan teks besar ($lang)',
          (t) async {
        t.view.physicalSize = const Size(320, 560);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await _open(
            t,
            _app(_opener(WallShare.place(_shop()), otherApps: () async {}),
                _overrides(_Social()),
                lang: lang, theme: AppTheme.dark()));
        await t.tap(find.text('buka'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  });

  group('dinding', () {
    testWidgets('hanya siaran yang hampir kelihatan dibina', (t) async {
      await _open(
          t,
          _app(
              const GroupHubScreen(groupId: 'g1'),
              _overrides(_Social(),
                  posts: [for (var i = 0; i < 50; i++) _post(i)])));
      await t.pumpAndSettle();
      expect(find.byType(PostCard), findsWidgets);
      expect(find.byType(PostCard).evaluate().length, lessThan(15));
      await t.scrollUntilVisible(find.text('Siaran grup 49'), 600,
          scrollable: find
              .descendant(
                  of: find.byKey(const PageStorageKey('dinding-g1')),
                  matching: find.byType(Scrollable))
              .first);
      expect(find.text('Siaran grup 49'), findsOneWidget);
    });

    testWidgets('dua komen pertama, pautan ke semua, dan kotak menulis',
        (t) async {
      await _open(
          t,
          _app(
              const GroupHubScreen(groupId: 'g1'),
              _overrides(_Social(), posts: [
                _post(1, more: {'commentCount': 5}),
              ], comments: {
                'p1': [
                  FeedPostData(id: 'c1', data: const {
                    'authorUid': 'u7',
                    'displayName': 'Abu',
                    'text': 'Sedap gila',
                    'status': 'active',
                  }),
                  FeedPostData(id: 'c2', data: const {
                    'authorUid': 'u8',
                    'displayName': 'Mei',
                    'text': 'Jom!',
                    'status': 'active',
                  }),
                ],
              })));
      await t.pumpAndSettle();
      expect(find.textContaining('Sedap gila', findRichText: true),
          findsOneWidget);
      expect(find.byKey(const Key('tulis-komen-p1')), findsOneWidget);
      await t.ensureVisible(find.text('Lihat semua 5 komen'));
      await t.pumpAndSettle();
      await t.tap(find.text('Lihat semua 5 komen'));
      await t.pumpAndSettle();
      expect(find.text('siaran:p1'), findsOneWidget);
    });

    testWidgets('ahli: nama terkini, wajah, dan terus ke profil', (t) async {
      await _open(
          t,
          _app(const GroupHubScreen(groupId: 'g1'), [
            ..._overrides(_Social()),
            groupMembersProvider.overrideWith((ref, id) => Stream.value(const [
                  {'uid': 'u5', 'displayName': 'Nama Lama', 'role': 'member'},
                ])),
          ]));
      await t.pumpAndSettle();
      await t.tap(find.text('Ahli').last);
      await t.pumpAndSettle();
      expect(find.text('Nama Terkini u5'), findsOneWidget);
      expect(find.text('Nama Lama'), findsNothing);
      expect(find.byType(FoodAvatar), findsOneWidget);
      await t.tap(find.text('Nama Terkini u5'));
      await t.pumpAndSettle();
      expect(find.text('profil:u5'), findsOneWidget);
    });

    testWidgets('kongsi kedai: cari, pilih, tulis nota, hantar', (t) async {
      final social = _Social();
      final asked = <String>[];
      await _open(
          t,
          _app(const GroupHubScreen(groupId: 'g1'), [
            ..._overrides(social),
            shopIdeasProvider.overrideWith((ref) async => (
                  saved: const [
                    CheckinPlace(
                        placeId: 'PLC-1',
                        name: 'Roti Canai Kegemaran',
                        provider: 'makanmana'),
                  ],
                  near: const [
                    CheckinPlace(
                        placeId: 'src-osm-3',
                        name: 'Kedai Depan Rumah',
                        provider: 'makanmana',
                        areaLabel: 'Shah Alam'),
                  ],
                )),
            shopFinderProvider.overrideWithValue((query) async {
              asked.add(query);
              return const [
                CheckinPlace(name: 'Kedai Tanpa ID', provider: 'makanmana'),
                CheckinPlace(
                    placeId: 'src-osm-7',
                    name: 'Nasi Kandar Pelita',
                    provider: 'makanmana',
                    address: 'Seksyen 7'),
              ];
            }),
          ]));
      await t.pumpAndSettle();
      expect(find.text('Dinding ini masih kosong'), findsOneWidget);
      await t.tap(find.text('Kongsi kedai').first);
      await t.pumpAndSettle();
      // Sebelum menaip: yang disimpan dan yang dekat; pekan bila tiada alamat.
      expect(find.text('Kedai Disimpan'), findsOneWidget);
      expect(find.text('Roti Canai Kegemaran'), findsOneWidget);
      expect(find.text('Shah Alam · Belum disahkan'), findsOneWidget);
      await t.enterText(find.byKey(const Key('cari-kedai-dinding')), 'nasi');
      await t.pump(const Duration(milliseconds: 100));
      await t.enterText(
          find.byKey(const Key('cari-kedai-dinding')), 'nasi kandar');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(asked, ['nasi kandar'], reason: 'satu carian selepas berhenti');
      expect(find.text('Kedai Tanpa ID'), findsNothing);
      await t.tap(find.text('Nasi Kandar Pelita'));
      await t.pumpAndSettle();
      expect(find.text('Kongsi ke Geng Lunch'), findsOneWidget);
      await t.tap(find.byKey(const Key('kongsi-hantar')));
      await t.pumpAndSettle();
      expect(social.sent.single['to'], 'g1');
      expect(social.sent.single['cardId'], 'src-osm-7');
      expect(find.text('Sudah dikongsi ke Geng Lunch.'), findsOneWidget);
      expect(find.text('Buka grup'), findsNothing, reason: 'sudah di dalamnya');
    });
  });
}
