// Gambar hiasan: setiap jenis kedai dalam data ada gambarnya, dan gambar itu
// tidak pernah mengaku sebagai gambar sebenar kedai.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/core/utils/shop_picture.dart';
import 'package:makan_mana/core/widgets/place_image.dart';
import 'package:makan_mana/features/explore/own_data/own_data_explore_screen.dart';

void main() {
  test('every type in the shop data has a fitting picture', () {
    const expected = <ShopPicture, List<String>>{
      ShopPicture.melayu: ['Masakan Malaysia'],
      ShopPicture.restoran: [
        'Restoran', 'Masakan Asia', 'Makanan & minuman', 'Medan selera', //
        'Kantin', 'Bufet', 'Vegetarian', 'Makanan sihat',
      ],
      ShopPicture.kafe: ['Kafe'],
      ShopPicture.kopi: ['Kopi'],
      ShopPicture.thai: ['Thai'],
      ShopPicture.cina: ['Cina', 'Dim sum', 'Taiwan'],
      ShopPicture.mamak: ['Mamak'],
      ShopPicture.mi: ['Mi', 'Sup', 'Vietnam'],
      ShopPicture.ayam: ['Ayam', 'Indonesia'],
      ShopPicture.segera: ['Burger', 'Makanan segera'],
      ShopPicture.sarapan: ['Sarapan', 'Kopitiam'],
      ShopPicture.bakeri: ['Bakeri', 'Donat', 'Sandwic'],
      ShopPicture.gerai: [
        'Gerai', 'Pasar malam', 'Pasar pagi', 'Pasar tani', 'Pasar awam', //
        'Lok-lok', 'Bakar-bakar',
      ],
      ShopPicture.india: ['India', 'Pakistan'],
      ShopPicture.laut: ['Makanan laut'],
      ShopPicture.jepun: ['Jepun', 'Korea'],
      ShopPicture.manis: ['Pencuci mulut', 'Aiskrim'],
      ShopPicture.minuman: ['Teh susu', 'Teh', 'Jus', 'Kedai serbaneka'],
      ShopPicture.barat: ['Barat', 'Pizza', 'Itali', 'Stik', 'Mexico'],
      ShopPicture.arab: ['Arab', 'Turki', 'Kebab'],
    };
    expect(expected.keys.toSet(), ShopPicture.values.toSet());
    expect(ShopPicture.values.length, 20);
    expected.forEach((picture, kinds) {
      for (final kind in kinds) {
        expect(ShopPicture.of('Kedai Ali', kind), picture, reason: kind);
      }
    });
  });

  test('a broad type looks at the name; a clear type does not', () {
    for (final (name, kind, picture) in [
      ('Restoran Nasi Kandar Hameeds', 'Restoran', ShopPicture.mamak),
      ('Warong Western Bajet', 'Masakan Malaysia', ShopPicture.barat),
      ('Mizi Tom Yam Simpang 4', null, ShopPicture.thai),
      ('Nasi Lemak Kak Ani', 'Masakan Malaysia', ShopPicture.sarapan),
      ('Gerai Satay Kajang', 'Gerai', ShopPicture.gerai),
      ('Riey Burger', 'Gerai', ShopPicture.segera),
      ('Secret Recipe SACC Mall', 'Restoran', ShopPicture.kafe),
      ('Mee Celop Fatimah', 'Restoran', ShopPicture.mi),
      ('Char Kuey Teow Mak Teh', 'Gerai', ShopPicture.mi),
      ('Nasi Briyani Gam 606', 'Restoran', ShopPicture.india),
      ('Warung Pak Din', 'Restoran', ShopPicture.melayu),
      ('銘記粥品', 'Restoran', ShopPicture.cina),
      ('Kopi Kuala Kemaman', 'Gerai', ShopPicture.kopi),
      ('Burger & Kopi', 'Kafe', ShopPicture.kafe),
      ('Anything', 'Japanese Restaurant', ShopPicture.jepun),
      ('', '', ShopPicture.restoran),
      // Pecahan perkataan bukan padanan.
      ('Kamil Maju', 'Restoran', ShopPicture.restoran),
      ('Chopin', 'Restoran', ShopPicture.restoran),
    ]) {
      expect(ShopPicture.of(name, kind), picture, reason: '$name / $kind');
    }
  });

  test('a meatless shop is never shown with meat', () {
    for (final (name, kind) in [
      ('Vegetarian Burger House', 'Burger'),
      ('Green Bowl', 'Vegetarian'),
      ('Vegan Satay', 'Gerai'),
      ('素食馆', 'Cina'),
    ]) {
      expect(ShopPicture.of(name, kind), ShopPicture.restoran, reason: name);
    }
  });

  test('all twenty files exist, are small and are in the app', () {
    var total = 0;
    for (final picture in ShopPicture.values) {
      final file = File(picture.asset);
      expect(file.existsSync(), isTrue, reason: picture.asset);
      total += file.lengthSync();
    }
    expect(total, lessThan(3 * 1024 * 1024));
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('- assets/images/shop_types/'),
    );
  });

  test('the pictures to pick from match the pictures of their shops', () {
    for (final (name, term, picture) in exploreTypes) {
      expect(ShopPicture.of('Kedai Ali', term), picture, reason: name);
      for (final locale in AppLocalizations.supportedLocales) {
        final key = 'exploreType$name';
        expect(AppLocalizations(locale).t(key), isNot(key));
      }
    }
  });

  Future<void> show(WidgetTester t, Widget child) async {
    await t.pumpWidget(MaterialApp(
      locale: const Locale('ms'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Center(child: child),
    ));
    await t.pump(); // Teks bahasa dimuat pada bingkai kedua.
  }

  String? shown(WidgetTester t) {
    final images = t.widgetList<Image>(find.byType(Image));
    if (images.isEmpty) return null;
    var provider = images.single.image;
    if (provider is ResizeImage) provider = provider.imageProvider;
    return (provider as AssetImage).assetName;
  }

  testWidgets('a large picture says it is not the shop; a small one is bare',
      (t) async {
    await show(
      t,
      const PlaceImage(
        name: 'Mamak 24',
        category: 'Mamak',
        width: 300,
        height: 160,
      ),
    );
    expect(shown(t), ShopPicture.mamak.asset);
    expect(find.text('Gambar hiasan'), findsOneWidget);
    await show(t, const PlaceImage(name: 'Mamak 24', width: 64, height: 64));
    expect(shown(t), ShopPicture.mamak.asset);
    expect(find.text('Gambar hiasan'), findsNothing);
  });

  testWidgets('something that is not a shop keeps its letter', (t) async {
    await show(
      t,
      const PlaceImage(name: 'R', shop: false, width: 84, height: 84),
    );
    expect(shown(t), isNull);
    expect(find.text('R'), findsOneWidget);
  });
}
