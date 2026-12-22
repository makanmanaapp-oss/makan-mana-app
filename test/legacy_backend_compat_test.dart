import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/utils/real_place.dart';
import 'package:makan_mana/models/place_summary.dart';
import 'package:makan_mana/models/places_outcome.dart';

/// ANDROID RELEASE GATE — keserasian dengan BACKEND YANG SEDANG DIDEPLOY.
///
/// Fungsi produksi terakhir dideploy 13–14 September 2026, sebelum Wave 4A.
/// Apabila Places gagal, kunci hilang atau kawasan kosong, ia masih memulangkan
/// `{status: "OK", source: "dummy", places: [DUMMY_PLACES...]}`. Tanda `dummy`
/// berada di peringkat ATAS; setiap tempat tiada `source`, jadi `isSample`
/// palsu. Tanpa pertahanan klien, aplikasi baharu memaparkan restoran REKAAN
/// sebagai kedai sebenar sehingga backend dideploy — dibuktikan secara empirik
/// sebelum pembaikan ini.
void main() {
  Map<String, dynamic> dummy(String id, String name, String address) => {
        'placeId': id,
        'name': name,
        'address': address,
        'cuisine': 'Melayu',
      };

  /// Muatan TEPAT backend produksi 13 Sep apabila Places gagal.
  final legacyFailure = <String, dynamic>{
    'status': 'OK',
    'source': 'dummy',
    'places': [
      dummy('dummy_nasi_lemak_bonda', 'Nasi Lemak Bonda',
          'Jalan Merah 3, Taman Sentosa'),
      dummy('dummy_banana_leaf_raju', 'Raju Banana Leaf', 'Jalan Gasing, PJ'),
    ],
  };

  group('Home Nearby terhadap backend LAMA', () {
    test('respons SEMUA-rekaan -> tidak tersedia, bukan restoran', () {
      final o = PlacesOutcome.fromMap(legacyFailure);
      expect(o.places, isEmpty,
          reason: 'restoran rekaan dipaparkan sebagai kedai sebenar');
      expect(o.isUnavailable, isTrue);
      expect(o.isEmptyArea, isFalse,
          reason: 'kegagalan tidak boleh berkata "tiada restoran di sini"');
      expect(o.retryable, isTrue);
    });

    test('respons campuran -> tempat sebenar SAHAJA, mengikut susunan', () {
      final o = PlacesOutcome.fromMap({
        'status': 'OK',
        'places': [
          {'placeId': 'ChIJ_a', 'name': 'A'},
          dummy('dummy_x', 'Rekaan', 'Jalan Gasing, PJ'),
          {'placeId': 'ChIJ_b', 'name': 'B'},
        ],
      });
      expect(o.places.map((p) => p.placeId), ['ChIJ_a', 'ChIJ_b']);
      expect(o.hasPlaces, isTrue);
    });

    test('respons sebenar TIDAK berubah', () {
      final o = PlacesOutcome.fromMap({
        'status': 'OK',
        'places': [
          {'placeId': 'ChIJ_a', 'name': 'A'},
        ],
      });
      expect(o.places.single.placeId, 'ChIJ_a');
    });

    test('data sintetik QA berlabel TIDAK dibuang', () {
      final o = PlacesOutcome.fromMap({
        'status': 'OK',
        'places': [
          {
            'placeId': 'qa_synthetic_01',
            'name': '[SINTETIK QA] Kedai Ujian 01',
            'source': 'qa_synthetic',
          },
        ],
      });
      expect(o.places.single.placeId, 'qa_synthetic_01');
      expect(o.places.single.isSample, isTrue);
    });
  });

  group('identiti rekaan', () {
    test('hanya dummy_ dikira rekaan; sintetik dan sebenar tidak', () {
      expect(isFictionalPlaceId('dummy_nasi_lemak_bonda'), isTrue);
      expect(isFictionalPlaceId('qa_synthetic_01'), isFalse);
      expect(isFictionalPlaceId('ChIJ_x'), isFalse);
      expect(isFictionalPlaceId(null), isFalse);
    });

    test('withoutFictionalPlaces mengekalkan susunan', () {
      PlaceSummary p(String id) =>
          PlaceSummary.fromMap({'placeId': id, 'name': id});
      expect(
          withoutFictionalPlaces([p('a'), p('dummy_1'), p('b')])
              .map((x) => x.placeId),
          ['a', 'b']);
    });
  });

  group('pendawaian — setiap laluan yang menerima tempat daripada pelayan', () {
    final service =
        File('lib/core/services/cloud_suggestion_service.dart').readAsStringSync();
    final controller = File(
            'lib/features/suggestions/suggestion_action_controller.dart')
        .readAsStringSync();

    test('Explore: halaman tidak tersedia -> ralat boleh dipulihkan', () {
      expect(
          service.contains(
              "if (data['status'] == PlacesStatus.unavailable) return null;"),
          isTrue);
    });

    test('Explore: halaman SEMUA-rekaan -> ralat, bukan kad restoran', () {
      expect(service.contains('withoutFictionalPlaces(raw)'), isTrue);
      expect(service.contains('if (raw.isNotEmpty && places.isEmpty) return null;'),
          isTrue);
    });

    test('Home AI Pick + Spin: primer rekaan -> tidak tersedia', () {
      expect(service.contains('isFictionalPlaceId(placeOut.placeId)'), isTrue);
      expect(service.contains('withoutFictionalPlaces(rawAlts.map(parse))'),
          isTrue);
    });

    test('Reject/Next: alternatif sesi rekaan -> kolam habis', () {
      expect(controller.contains("isFictionalPlaceId(nextMap['placeId']"),
          isTrue);
    });
  });
}
