// Data kedai dan peta tidak lagi datang daripada Google. Log masuk Google,
// Firebase dan Google Play sengaja dikecualikan.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/location/malaysia_state_boundaries.dart';
import 'package:makan_mana/core/location/malaysia_state_hero_voice.dart';
import 'package:makan_mana/core/location/malaysia_state_resolver.dart';
import 'package:makan_mana/core/saved_places/link_platform.dart';
import 'package:makan_mana/core/utils/map_navigation.dart';

void main() {
  test('tiada perkhidmatan tempat atau peta Google dalam aplikasi', () {
    const banned = [
      'google.com/maps',
      'maps.googleapis.com',
      'places.googleapis.com',
      'package:geocoding',
      'package:google_maps',
      'Google Maps',
      'Google Places',
    ];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final text = f.readAsStringSync();
      for (final b in banned) {
        expect(text.contains(b), isFalse, reason: '${f.path}: $b');
      }
    }
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, isNot(contains('geocoding:')));
    expect(pubspec, isNot(contains('google_maps')));
  });

  group('negeri tanpa rangkaian', () {
    Future<String?> state(double lat, double lng) async =>
        (await const OfflineMalaysiaAdministrativeGeocoder().reverse(lat, lng))
            ?.administrativeArea;

    test('bandar utama jatuh dalam negeri yang betul', () async {
      const towns = {
        'Kuala Lumpur': (3.139, 101.6869),
        'Selangor': (3.0738, 101.5183), // Shah Alam
        'Putrajaya': (2.9264, 101.6964),
        'Johor': (1.4927, 103.7414),
        'Pulau Pinang': (5.4141, 100.3288),
        'Kedah': (6.1248, 100.3678),
        'Perlis': (6.4414, 100.1986),
        'Perak': (4.5975, 101.0901),
        'Kelantan': (6.1254, 102.2386),
        'Terengganu': (5.3296, 103.1370),
        'Pahang': (3.8077, 103.3260),
        'Negeri Sembilan': (2.7258, 101.9424),
        'Melaka': (2.2100, 102.2600),
        'Sabah': (5.9804, 116.0735),
        'Sarawak': (1.5533, 110.3592),
        'Labuan': (5.2831, 115.2308),
      };
      for (final MapEntry(key: name, value: (lat, lng)) in towns.entries) {
        expect(await state(lat, lng), name);
      }
    });

    test('pantai dan pulau peranginan', () async {
      expect(await state(2.5200, 101.7900), 'Negeri Sembilan'); // Port Dickson
      expect(await state(6.3200, 99.8400), 'Kedah'); // Langkawi
      expect(await state(5.8400, 118.1200), 'Sabah'); // Sandakan
      expect(await state(1.4556, 103.7615), 'Johor'); // Johor Bahru
    });

    test('luar Malaysia tidak diteka', () async {
      expect(await state(1.3000, 103.8500), isNull); // Singapura
      expect(await state(1.4382, 103.7890), isNull); // Woodlands
      expect(await state(6.0290, 101.9660), isNull); // Sungai Golok
      expect(await state(13.7563, 100.5018), isNull); // Bangkok
      expect(await state(4.9031, 114.9398), isNull); // Bandar Seri Begawan
      expect(await state(-6.2, 106.8), isNull); // Jakarta
    });

    test('setiap nama negeri dikenali oleh sapaan Home', () {
      expect(malaysiaStates, hasLength(16));
      for (final s in malaysiaStates) {
        expect(MalaysiaStateHeroVoice.phraseFor(s.name), isNotNull,
            reason: s.name);
      }
    });
  });

  group('navigasi', () {
    const place = MapDestination(
        name: 'Kedai & Kopi', address: 'Jalan 1', lat: 3.1, lng: 101.6);
    const noPoint = MapDestination(name: 'Kedai & Kopi', address: 'Jalan 1');
    test('koordinat tepat digunakan bila ada', () {
      expect(
          mapAppUri(MapApp.waze, place, platform: TargetPlatform.android)
              .toString(),
          'https://waze.com/ul?ll=3.1,101.6&navigate=yes');
      expect(
          mapAppUri(MapApp.phoneMap, place, platform: TargetPlatform.android)
              .toString(),
          'geo:3.1,101.6?q=3.1,101.6(Kedai%20%26%20Kopi)');
      expect(
          mapAppUri(MapApp.phoneMap, place, platform: TargetPlatform.iOS).host,
          'maps.apple.com');
    });
    test('tanpa koordinat, nama dan alamat dicari', () {
      expect(
          mapAppUri(MapApp.waze, noPoint, platform: TargetPlatform.iOS)
              .queryParameters['q'],
          'Kedai & Kopi Jalan 1');
      expect(shareMapLink(null, 101.6), isNull);
      expect(shareMapLink(3.1, 101.6), startsWith('https://www.openstreetmap.org/'));
    });
  });

  test('platform dikenali daripada hos, tanpa tertipu nama serupa', () {
    expect(LinkPlatform.fromHost('vt.tiktok.com'), LinkPlatform.tiktok);
    expect(LinkPlatform.fromHost('www.instagram.com'), LinkPlatform.instagram);
    expect(LinkPlatform.fromHost('fb.watch'), LinkPlatform.facebook);
    expect(LinkPlatform.fromHost('youtu.be'), LinkPlatform.youtube);
    expect(LinkPlatform.fromHost('nottiktok.com'), LinkPlatform.other);
    expect(LinkPlatform.fromHost('tiktok.com.evil.my'), LinkPlatform.other);
  });
}
