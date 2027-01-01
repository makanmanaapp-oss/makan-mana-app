// Aduan pemilik 2027-01-01: gambar Threads kosong dan tiada cara mengikut
// seseorang dari siaran. Gambar gagal mesti menyatakan sebabnya dan boleh
// dicuba lagi; "Ikut" mesti ada pada siaran, dan berbalik jika pelayan menolak.
import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// Datang bersama cached_network_image, yang hanya boleh diuji melaluinya.
// ignore: depend_on_referenced_packages
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/constants/app_colors.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/services/social_service.dart';
import 'package:makan_mana/core/widgets/food_avatar.dart';
import 'package:makan_mana/core/widgets/makan_avatar.dart';
import 'package:makan_mana/features/social/food_profile.dart';
import 'package:makan_mana/features/social/post_card.dart';
import 'package:makan_mana/features/social/post_image.dart';
import 'package:makan_mana/features/social/social_providers.dart';
import 'package:makan_mana/repositories/auth_repository.dart';
import 'package:makan_mana/repositories/event_repository.dart';

import 'support/makanmana_golden_fonts.dart';

String _t(String key, [String lang = 'ms']) =>
    AppLocalizations(Locale(lang)).t(key);

class _User implements User {
  _User(this.uid);
  @override
  final String uid;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Auth extends AuthRepository {
  _Auth(this.uid) : super(firebaseReady: false);
  final String? uid;
  @override
  User? get currentUser => uid == null ? null : _User(uid!);
}

class _Social extends SocialService {
  _Social({this.refuses}) : super(firebaseReady: false);
  final String? refuses;
  final calls = <String>[];

  Future<bool> _did(String what, bool result) async {
    calls.add(what);
    if (refuses != null) {
      throw FirebaseFunctionsException(code: refuses!, message: 'x');
    }
    return result;
  }

  @override
  Future<bool> followUser(String targetUid) => _did('ikut $targetUid', true);
  @override
  Future<bool> unfollowUser(String targetUid) =>
      _did('henti $targetUid', false);
}

const _follow = Key('post-follow');

Future<StreamController<Set<String>>> _card(
  WidgetTester tester, {
  required SocialService social,
  String? me = 'saya',
  String author = 'dia',
  Set<String>? following = const {},
  Map<String, dynamic> more = const {},
  String lang = 'ms',
  double width = 390,
  double scale = 1,
  bool showFollow = true,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ids = StreamController<Set<String>>();
  addTearDown(ids.close);
  if (following != null) ids.add(following);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      firebaseReadyProvider.overrideWithValue(false),
      authRepositoryProvider.overrideWithValue(_Auth(me)),
      socialServiceProvider.overrideWithValue(social),
      eventRepositoryProvider
          .overrideWithValue(EventRepository(firebaseReady: false)),
      socialClockProvider
          .overrideWith((ref) => Stream.value(DateTime(2026, 1, 1))),
      myFollowingIdsProvider.overrideWith((ref) => ids.stream),
    ],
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
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: PostCard(
            showFollow: showFollow,
            post: FeedPostData(id: 'p1', data: {
              'authorUid': author,
              'displayName': 'Siti Nurhaliza Binti Tarudin',
              'text': 'Sedap',
              'visibility': 'public',
              'createdAt': Timestamp.fromDate(DateTime(2025, 10, 28)),
              ...more,
            }),
          ),
        ),
      ),
    ),
  ));
  await _settle(tester);
  return ids;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  final wasDark = AppColors.threadsDark;
  // Simpanan gambar memerlukan folder sebenar.
  late Directory folder;
  setUpAll(() async {
    AppColors.threadsDark = false;
    await loadMakanManaGoldenFonts();
    folder = Directory.systemTemp.createTempSync('gambar_threads');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => folder.path);
    // Mac memakai SQLite untuk simpanan ini, yang tiada dalam ujian.
    CachedNetworkImageProvider.defaultCacheManager =
        CacheManager(Config('ujian', repo: NonStoringObjectProvider()));
  });
  tearDownAll(() {
    AppColors.threadsDark = wasDark;
    folder.deleteSync(recursive: true);
  });

  group('Ikut dari siaran', () {
    testWidgets('satu ketikan mengikut, pautan hilang dan disahkan',
        (tester) async {
      final social = _Social();
      final ids = await _card(tester, social: social);
      expect(find.byKey(_follow), findsOneWidget);
      await tester.tap(find.byKey(_follow));
      await _settle(tester);
      expect(social.calls, ['ikut dia']);
      expect(find.byKey(_follow), findsNothing);
      expect(find.textContaining('Kini mengikuti Siti'), findsOneWidget);
      ids.add({'dia'});
      await _settle(tester);
      expect(find.byKey(_follow), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pelayan menolak: pautan kembali dan kod ralat disebut',
        (tester) async {
      await _card(tester, social: _Social(refuses: 'permission-denied'));
      await tester.tap(find.byKey(_follow));
      await _settle(tester);
      expect(find.byKey(_follow), findsOneWidget);
      expect(find.text('${_t('threadsFollowFailed')} (permission-denied)'),
          findsOneWidget);
    });

    testWidgets('tiada pautan pada siaran sendiri, kedai, atau yang diikut',
        (tester) async {
      Future<void> none(String why,
          {String? me = 'saya',
          String author = 'dia',
          Set<String>? following = const {},
          Map<String, dynamic> more = const {},
          bool showFollow = true}) async {
        await _card(tester,
            social: _Social(),
            me: me,
            author: author,
            following: following,
            more: more,
            showFollow: showFollow);
        expect(find.byKey(_follow), findsNothing, reason: why);
        await tester.pumpWidget(const SizedBox());
      }

      await none('siaran sendiri', author: 'saya');
      await none('sudah diikut', following: {'dia'});
      await none('senarai ikutan belum diketahui', following: null);
      await none('belum log masuk', me: null);
      await none('siaran kedai',
          more: {'authorType': 'restaurant', 'canonicalPlaceId': 'k1'});
      await none('pada profil', showFollow: false);
    });

    testWidgets('menu membolehkan berhenti mengikuti', (tester) async {
      final social = _Social();
      await _card(tester, social: social, following: {'dia'});
      await tester.tap(find.byIcon(Icons.more_horiz));
      await _settle(tester);
      await tester.tap(find.text(_t('threadsUnfollow')));
      await _settle(tester);
      expect(social.calls, ['henti dia']);
      expect(find.textContaining('Tidak lagi mengikuti'), findsOneWidget);
    });

    testWidgets('muat pada telefon kecil, tulisan besar, semua bahasa',
        (tester) async {
      for (final lang in ['ms', 'en', 'zh', 'ta']) {
        for (final (width, scale) in [
          (320.0, 1.0),
          (360.0, 1.3),
          (320.0, 2.0)
        ]) {
          await _card(tester,
              social: _Social(), lang: lang, width: width, scale: scale);
          expect(tester.takeException(), isNull, reason: '$lang $width $scale');
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });

  group('gambar yang gagal', () {
    test('kod ralat dipetik daripada pelayan sahaja', () {
      expect(failureCode(HttpException('Invalid statusCode: 402, uri = x')),
          ' (402)');
      expect(
          failureCode(NetworkImageLoadException(
              statusCode: 404, uri: Uri.parse('https://x'))),
          ' (404)');
      expect(
          failureCode(
              FirebaseFunctionsException(code: 'unavailable', message: 'x')),
          ' (unavailable)');
      expect(failureCode(const SocketException('tiada talian')), '');
    });

    testWidgets('foto profil gagal jatuh ke watak makanan, bukan kosong',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Center(
          child: MakanAvatar(displayName: 'Ammar', photoUrl: 'https://x/y.jpg'),
        ),
      ));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)));
      await _settle(tester);
      expect(find.byType(FoodAvatar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('gambar siaran gagal: sebab, dan butang cuba lagi',
        (tester) async {
      final failed = find.textContaining(_t('mediaLoadError'));
      // Simpanan gambar memakai fail sebenar, jadi masa sebenar perlu berjalan.
      Future<void> until(Finder what) async {
        for (var i = 0; i < 40 && what.evaluate().isEmpty; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await _card(tester,
          social: _Social(), more: {'imageUrl': 'https://x/gambar.jpg'});
      await until(failed);
      expect(find.text('${_t('mediaLoadError')} (400)'), findsOneWidget);
      expect(find.text('🖼️'), findsNothing);
      final before = tester.widget(find.byType(CachedNetworkImage)).key;
      await tester.tap(find.text(_t('retryAction')));
      await until(find.byWidgetPredicate(
          (w) => w is CachedNetworkImage && w.key != before));
      expect(tester.widget(find.byType(CachedNetworkImage)).key, isNot(before),
          reason: 'gambar dimuat semula');
      await until(failed);
      expect(failed, findsOneWidget);
      expect(tester.takeException(), isNull);
      // Pengemasan simpanan gambar berjalan selepas 10 saat.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 15));
    });
  });
}
