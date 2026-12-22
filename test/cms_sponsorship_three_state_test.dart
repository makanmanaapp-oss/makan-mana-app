import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/features/cms/cms_banner.dart';
import 'package:makan_mana/features/cms/cms_content.dart';
import 'package:makan_mana/features/cms/featured_shop_card.dart';

/// ANDROID PUBLICATION CLOSURE — pendedahan tajaan mempunyai TIGA keadaan.
///
/// Pemilik mengesahkan penempatan BERBAYAR aktif wujud. Setiap baris CMS
/// produksi ditulis sebelum medan `sponsorship` wujud, dan kedua-dua pelayan
/// serta klien dahulu membaca ketiadaan itu sebagai "editorial" — iaitu
/// membentangkan penempatan berbayar sebagai pilihan MakanMana sendiri, tanpa
/// "Tajaan". Ujian ini mengunci peraturan baharu:
///
///   PAID       -> dikelaskan betul, dipapar DENGAN pendedahan apabila dipapar
///   EDITORIAL  -> dipaparkan, tanpa pendedahan (hanya bila DIISYTIHARKAN)
///   UNDECLARED -> tidak pernah dipaparkan
///
/// KELUARAN MENDAHULUKAN PENGGUNA: pemilik kemudian meluluskan sepanduk
/// MakanMana biasa untuk keluaran dan MENAHAN penempatan berbayar. Jadi baris
/// PAID ditahan juga oleh sempadan yang sama — melalui satu pemalar
/// [kPaidPlacementsReleased], bukan dengan membuang pelaksanaan "Tajaan",
/// yang masih diuji di bawah supaya ia kekal berfungsi untuk masa hadapan.
void main() {
  Map<String, dynamic> payload({Object? sponsorship = _absent, String id = 'c1'}) => {
        'contentId': id,
        'placement': 'home_top',
        'title': 'Tajuk',
        'subtitle': '',
        'body': '',
        'ctaLabel': '',
        'ctaDestination': '',
        'priority': 100,
        if (!identical(sponsorship, _absent)) 'sponsorship': sponsorship,
      };

  Map<String, dynamic> collection({Object? sponsorship = _absent, String id = 'k1'}) => {
        'collectionId': id,
        'title': 'Koleksi',
        'description': '',
        'canonicalPlaceIds': ['PLC-1'],
        'shops': const [],
        if (!identical(sponsorship, _absent)) 'sponsorship': sponsorship,
      };

  Widget host(Widget child) => ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ms'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );

  group('penghuraian tiga-keadaan', () {
    test('hanya pengisytiharan eksplisit dibaca sebagai pengisytiharan', () {
      expect(CmsSponsorship.parse('paid'), CmsSponsorship.paid);
      expect(CmsSponsorship.parse('editorial'), CmsSponsorship.editorial);
    });

    test('medan hilang, kosong, salah jenis atau tidak dikenali -> UNDECLARED', () {
      for (final junk in <Object?>[
        null, '', 'PAID', 'Sponsored', 'sponsored', 0, 1, true, <String>[], {},
        // Nilai wayar "undeclared" juga bukan pengisytiharan.
        'undeclared',
      ]) {
        expect(CmsSponsorship.parse(junk), CmsSponsorship.undeclared,
            reason: 'nilai $junk dibaca sebagai pengisytiharan');
      }
    });

    test('isDeclared / isPaid konsisten', () {
      expect(CmsSponsorship.paid.isPaid, isTrue);
      expect(CmsSponsorship.paid.isDeclared, isTrue);
      expect(CmsSponsorship.editorial.isPaid, isFalse);
      expect(CmsSponsorship.editorial.isDeclared, isTrue);
      expect(CmsSponsorship.undeclared.isPaid, isFalse);
      expect(CmsSponsorship.undeclared.isDeclared, isFalse);
    });
  });

  group('penapisan gagal-tertutup pada sempadan', () {
    test('A: penempatan BERBAYAR dikelaskan betul, tetapi DITAHAN keluaran ini',
        () {
      // Keputusan pemilik: sepanduk MakanMana biasa diluluskan untuk keluaran;
      // penempatan BERBAYAR kekal TAHAN. Jadi baris berbayar yang diisytihar
      // dengan betul pun tidak dipapar — bukan kerana ia tidak jujur, tetapi
      // kerana pengewangan bukan skop keluaran ini.
      final parsed = CmsContent.fromMap(payload(sponsorship: 'paid'))!;
      expect(parsed.sponsorship, CmsSponsorship.paid);
      expect(parsed.sponsorship.isDeclared, isTrue);
      expect(CmsContent.listFromMap([payload(sponsorship: 'paid')]), isEmpty);
    });

    test('suis skop keluaran ialah SATU pemalar, bukan kod dibuang', () {
      // Pelaksanaan pendedahan dikekalkan sepenuhnya untuk masa hadapan.
      expect(kPaidPlacementsReleased, isFalse);
      expect(CmsSponsorship.paid.isReleasable, kPaidPlacementsReleased);
      expect(CmsSponsorship.editorial.isReleasable, isTrue);
      expect(CmsSponsorship.undeclared.isReleasable, isFalse);
      // Gerbang keselamatan TIDAK bergantung pada suis itu.
      expect(CmsSponsorship.undeclared.isDeclared, isFalse);
      expect(CmsSponsorship.paid.isDeclared, isTrue);
    });

    test('B: penempatan editorial eksplisit dikekalkan', () {
      final list = CmsContent.listFromMap([payload(sponsorship: 'editorial')]);
      expect(list.single.sponsorship, CmsSponsorship.editorial);
    });

    test('C: medan tajaan HILANG -> tidak dipaparkan', () {
      expect(CmsContent.listFromMap([payload()]), isEmpty);
    });

    test('D: nilai tajaan TIDAK SAH -> tidak dipaparkan', () {
      expect(CmsContent.listFromMap([payload(sponsorship: 'Sponsored')]), isEmpty);
      expect(CmsContent.listFromMap([payload(sponsorship: 7)]), isEmpty);
    });

    test('F: senarai campuran -> hanya editorial, susunan dikekalkan', () {
      final list = CmsContent.listFromMap([
        payload(id: 'a', sponsorship: 'editorial'),
        payload(id: 'b'),
        payload(id: 'c', sponsorship: 'editorial'),
        payload(id: 'd', sponsorship: 'nonsense'),
        payload(id: 'e', sponsorship: 'paid'),
      ]);
      expect(list.map((c) => c.contentId), ['a', 'c']);
    });

    test('E: koleksi BERBAYAR ditahan keluaran ini', () {
      expect(CmsCollection.listFromMap([collection(sponsorship: 'paid')]),
          isEmpty);
      // Baris kurasi editorial tetap berfungsi seperti biasa.
      final ok =
          CmsCollection.listFromMap([collection(sponsorship: 'editorial')]);
      expect(ok.single.sponsorship, CmsSponsorship.editorial);
    });

    test('G: koleksi TIDAK DIISYTIHAR digugurkan SEPENUHNYA', () {
      expect(CmsCollection.listFromMap([collection()]), isEmpty);
      expect(CmsCollection.listFromMap([collection(sponsorship: 'x')]), isEmpty);
    });

    test('koleksi campuran -> hanya baris editorial', () {
      final list = CmsCollection.listFromMap([
        collection(id: 'k1', sponsorship: 'paid'),
        collection(id: 'k2'),
        collection(id: 'k3', sponsorship: 'editorial'),
      ]);
      expect(list.map((c) => c.collectionId), ['k3']);
    });

    test('H: respons backend LAMA yang dideploy -> tiada apa dipaparkan', () {
      // getCmsContent yang sedang dideploy tidak menghantar medan tajaan
      // LANGSUNG (disahkan daripada arkib sumber deploy). Setiap penempatan
      // ditahan sehingga backend yang mengisytiharkan tajaan dideploy.
      final legacy = [payload(id: 'l1'), payload(id: 'l2')];
      expect(CmsContent.listFromMap(legacy), isEmpty);
      expect(CmsCollection.listFromMap([collection(id: 'lk')]), isEmpty);
    });
  });

  group('pendedahan yang dilihat pengguna', () {
    testWidgets('BERBAYAR memaparkan pendedahan "Tajaan"', (tester) async {
      // Dilukis terus, memintas sempadan senarai: ini mengunci bahawa
      // pelaksanaan pendedahan DIKEKALKAN semasa penempatan berbayar ditahan.
      final paid = CmsContent.fromMap(payload(sponsorship: 'paid'))!;
      await tester.pumpWidget(host(CmsBannerList(items: [paid])));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cms-sponsored-label')), findsOneWidget);
      expect(find.text('Tajaan'), findsOneWidget);
    });

    testWidgets('EDITORIAL dipaparkan tanpa pendedahan', (tester) async {
      final editorial = CmsContent.fromMap(payload(sponsorship: 'editorial'))!;
      await tester.pumpWidget(host(CmsBannerList(items: [editorial])));
      await tester.pumpAndSettle();
      expect(find.text('Tajuk'), findsOneWidget);
      expect(find.byKey(const Key('cms-sponsored-label')), findsNothing);
    });

    testWidgets('pil TIDAK DIISYTIHAR tidak melukis apa-apa (pertahanan berlapis)',
        (tester) async {
      await tester.pumpWidget(host(const FeaturedShopSponsorPill(
        sponsorship: CmsSponsorship.undeclared,
      )));
      await tester.pumpAndSettle();
      expect(find.text('Tajaan'), findsNothing);
      expect(find.text('Pilihan MakanMana'), findsNothing);
      expect(find.byKey(const Key('featured-shop-editorial')), findsNothing);
      expect(find.byKey(const Key('featured-shop-paid')), findsNothing);
    });

    testWidgets('semua ditahan -> tiada bekas kosong dilukis', (tester) async {
      final items = CmsContent.listFromMap([payload(), payload(id: 'c2')]);
      await tester.pumpWidget(host(CmsBannerList(items: items)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cms-banner-list')), findsNothing);
      expect(find.text('Tajuk'), findsNothing);
    });

    test('label tajaan/editorial dikekalkan dalam KEEMPAT-EMPAT bahasa', () {
      // Bukan `t()` sahaja — `t()` berundur kepada Melayu, jadi kunci yang
      // hilang dalam zh/ta akan lulus secara palsu. Kehadiran kunci itu
      // sendiri yang diperiksa.
      for (final code in ['ms', 'en', 'zh', 'ta']) {
        final keys = AppLocalizations.keysForTesting(Locale(code));
        expect(keys, contains('featuredShopSponsored'), reason: code);
        expect(keys, contains('featuredShopEditorial'), reason: code);
        final l = AppLocalizations(Locale(code));
        expect(l.t('featuredShopSponsored').trim(), isNotEmpty, reason: code);
      }
    });
  });
}

const Object _absent = Object();
