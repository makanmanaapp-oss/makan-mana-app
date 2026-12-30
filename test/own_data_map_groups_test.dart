import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_groups.dart';

OwnDataMark mark(double lat, double lng, {int count = 1, String? id}) =>
    OwnDataMark(
      latitude: lat,
      longitude: lng,
      count: count,
      id: count == 1 ? id ?? '$lat,$lng' : null,
    );

double gap(OwnDataGroup a, OwnDataGroup b, double zoom) {
  final p = mapPixel(a.latitude, a.longitude, zoom),
      q = mapPixel(b.latitude, b.longitude, zoom);
  return math.sqrt(math.pow(p.x - q.x, 2) + math.pow(p.y - q.y, 2));
}

void main() {
  test('no shop is lost or counted twice at any zoom', () {
    for (var seed = 0; seed < 60; seed++) {
      final random = math.Random(seed);
      final marks = [
        for (var i = 0; i < 1 + random.nextInt(400); i++)
          mark(
            3 + random.nextDouble() * .06,
            101.5 + random.nextDouble() * .04,
            count: random.nextInt(4) == 0 ? 2 + random.nextInt(90) : 1,
            id: 'PLC-$i',
          ),
      ];
      final total = marks.fold(0, (sum, m) => sum + m.count);
      for (final zoom in [4.0, 10.0, 13.5, 14.5, 16.0, 18.0]) {
        final groups = groupMarks(marks, zoom);
        expect(groups.fold(0, (sum, g) => sum + g.count), total);
        expect({for (final g in groups) ...g.marks}, hasLength(marks.length));
        for (final g in groups) {
          expect(g.count, g.marks.fold(0, (sum, m) => sum + m.count));
          expect(g.single == null, g.count > 1);
        }
      }
    }
  });

  test('circles do not cover one another, and the order in does not matter',
      () {
    final random = math.Random(7);
    final marks = [
      for (var i = 0; i < 300; i++)
        mark(3 + random.nextDouble() * .05, 101.5 + random.nextDouble() * .03),
    ];
    var touching = 0, pairs = 0;
    for (final zoom in [12.0, 14.0, 14.5]) {
      final groups = groupMarks(marks, zoom);
      expect(groups.length, greaterThan(1));
      for (var i = 0; i < groups.length; i++) {
        for (var j = i + 1; j < groups.length; j++) {
          pairs++;
          if (gap(groups[i], groups[j], zoom) < 40) touching++;
        }
      }
      String text(List<OwnDataGroup> all) => ([
            for (final g in all) '${g.count}@${g.latitude.toStringAsFixed(9)}',
          ]..sort())
              .join('|');
      expect(text(groupMarks(marks.reversed.toList(), zoom)), text(groups));
    }
    expect(touching / pairs, lessThan(.005));
  });

  test('a lone shop keeps its exact point and can be opened', () {
    final far = groupMarks([mark(3, 101), mark(3.1, 101.1)], 14);
    expect(far, hasLength(2));
    expect(far.map((g) => g.single!.id), containsAll(['3.0,101.0']));
    expect(
      far.map((g) => (g.latitude, g.longitude)),
      containsAll([(3.0, 101.0), (3.1, 101.1)]),
    );
  });

  test('tapping a circle opens it; shops at one point become a list', () {
    const size = Size(390, 780), covered = EdgeInsets.only(bottom: 300);
    // Dua kedai 300 m jaraknya.
    final street = groupMarks([mark(3, 101), mark(3, 101.0027)], 13).single;
    final zoom = street.expandedZoom(13, size, covered)!;
    expect(zoom, greaterThan(14));
    expect(groupMarks(street.marks, zoom), hasLength(2));

    final mall = groupMarks(
      [for (var i = 0; i < 12; i++) mark(3, 101, id: 'PLC-$i')],
      16,
    ).single;
    expect(mall.expandedZoom(16, size, covered), isNull);
    expect(mall.ids, hasLength(12));

    // Petak pelayan: isinya belum diketahui, jadi peta mendekat dahulu.
    final cell = groupMarks([mark(3, 101, count: 40)], 10).single;
    expect(cell.ids, isNull);
    expect(cell.expandedZoom(10, size, covered), 12);
  });

  test('every tap gets closer until the shops separate or are listed', () {
    const size = Size(390, 780), covered = EdgeInsets.only(bottom: 300);
    for (var seed = 0; seed < 40; seed++) {
      final random = math.Random(seed);
      var marks = [
        for (var i = 0; i < 80; i++)
          mark(
            3 + random.nextDouble() * .004,
            101 + random.nextDouble() * .004,
            id: 'PLC-$i',
          ),
      ];
      var zoom = 9.0, taps = 0;
      while (true) {
        final big = groupMarks(marks, zoom)
            .reduce((a, b) => a.count >= b.count ? a : b);
        if (big.count == 1) break;
        final next = big.expandedZoom(zoom, size, covered);
        if (next == null) {
          expect(big.ids, isNotNull);
          break;
        }
        expect(next, greaterThan(zoom));
        zoom = next;
        marks = big.marks;
        expect(++taps, lessThan(8));
      }
    }
  });

  test('a circle can be opened at every zoom the map allows', () {
    const size = Size(390, 780), covered = EdgeInsets.only(bottom: 300);
    for (var step = 40; step <= 190; step++) {
      final zoom = step / 10;
      final p = mapPixel(3, 101, zoom), near = mapPoint(p.x + 22, p.y, zoom);
      for (final marks in [
        [mark(3, 101), mark(near.latitude, near.longitude)],
        [mark(3, 101, count: 9)],
        [mark(3, 101, id: 'a'), mark(3, 101, id: 'b')],
      ]) {
        final next =
            groupMarks(marks, zoom).single.expandedZoom(zoom, size, covered);
        if (next == null) continue; // Disenaraikan terus.
        expect(next, greaterThan(zoom), reason: '$zoom');
        expect(next, lessThanOrEqualTo(OwnDataGroup.maxZoom));
      }
    }
  });

  test('the counted area is only the map between the search box and the list',
      () {
    const size = Size(400, 800);
    const zoom = 14.0;
    final centre = mapPixel(3.1, 101.6, zoom);
    final nw = mapPoint(centre.x - 200, centre.y - 400, zoom);
    final se = mapPoint(centre.x + 200, centre.y + 400, zoom);
    final full =
        OwnDataBounds(se.latitude, nw.latitude, nw.longitude, se.longitude);
    const covered = EdgeInsets.only(top: 100, bottom: 300);
    final seen = uncoveredBounds(full, size, covered);
    expect(seen.west, closeTo(full.west, 1e-9));
    expect(seen.east, closeTo(full.east, 1e-9));
    expect(mapPixel(seen.north, 0, zoom).y, closeTo(centre.y - 300, .01));
    expect(mapPixel(seen.south, 0, zoom).y, closeTo(centre.y + 100, .01));
    expect(uncoveredBounds(full, size, EdgeInsets.zero), full);
    // Panel yang menutup semuanya masih memberi kawasan yang sah.
    expect(
      uncoveredBounds(full, size, const EdgeInsets.only(top: 600, bottom: 600))
          .valid,
      isTrue,
    );

    // Kamera diletakkan supaya titik itu di tengah bahagian yang kelihatan.
    final camera = cameraCentre(3.1, 101.6, zoom, covered);
    final c = mapPixel(camera.latitude, camera.longitude, zoom);
    expect(c.y - centre.y, closeTo(100, .01));
    expect(c.x, closeTo(centre.x, .01));
  });

  group('a tap finds what the finger is on', () {
    const zoom = 16.0;
    OwnDataMark shop(double lat, double lng, {String? name = 'Kedai'}) =>
        OwnDataMark(latitude: lat, longitude: lng, id: '$lat', name: name);
    OwnDataGroup? tapAt(
      List<OwnDataGroup> all,
      double lat,
      double lng,
      double dx,
      double dy, [
      double at = zoom,
    ]) {
      final p = mapPixel(lat, lng, at), q = mapPoint(p.x + dx, p.y + dy, at);
      return tappedGroup(all, q.latitude, q.longitude, at);
    }

    test('the picture, the tip and the name of a pin', () {
      final all = groupMarks([shop(3, 101)], zoom);
      for (final (dx, dy) in [
        (0.0, -34.0), // Tengah gambar.
        (17.0, -48.0),
        (-22.0, -34.0),
        (0.0, 0.0), // Hujung pin.
        (30.0, 14.0), // Nama.
      ]) {
        expect(tapAt(all, 3, 101, dx, dy), all.single, reason: '$dx,$dy');
      }
      for (final (dx, dy) in [
        (30.0, -34.0),
        (0.0, -65.0),
        (45.0, 14.0),
        (0.0, 32.0),
      ]) {
        expect(tapAt(all, 3, 101, dx, dy), isNull, reason: '$dx,$dy');
      }
      // Nama belum ditulis pada zum ini.
      expect(tapAt(groupMarks([shop(3, 101)], 15), 3, 101, 30, 14, 15), isNull);
      expect(tappedGroup(const [], 3, 101, zoom), isNull);
    });

    test('a circle over its whole size, a plain dot with a margin', () {
      final big = groupMarks([mark(3, 101, count: 5000)], zoom);
      expect(tapAt(big, 3, 101, 33, 0), big.single);
      expect(tapAt(big, 3, 101, 36, 0), isNull);
      final small = groupMarks([mark(3, 101, count: 2)], zoom);
      expect(tapAt(small, 3, 101, 0, 22), small.single);
      expect(tapAt(small, 3, 101, 0, 26), isNull);
      final dot = groupMarks([shop(3, 101, name: null)], zoom);
      expect(tapAt(dot, 3, 101, 15, 15), dot.single);
      expect(tapAt(dot, 3, 101, 0, -34), isNull);
    });

    test('of two that overlap, the one closest to the finger', () {
      final a = mapPixel(3, 101, zoom);
      final b = mapPoint(a.x + 40, a.y + 8, zoom);
      final marks = [shop(3, 101), shop(b.latitude, b.longitude)];
      for (final list in [marks, marks.reversed.toList()]) {
        final all = groupMarks(list, zoom);
        expect(all, hasLength(2));
        expect(tapAt(all, 3, 101, 15, -34)!.latitude, 3);
        expect(tapAt(all, 3, 101, 26, -30)!.latitude, isNot(3));
        // Gambar pin kedua menang ke atas nama pin pertama.
        expect(tapAt(all, 3, 101, 38, 4)!.latitude, isNot(3));
      }
    });
  });

  test('counts stay readable', () {
    expect(
      [0, 7, 999, 1430, 83500, 1234567].map(formatCount),
      ['0', '7', '999', '1,430', '83,500', '1,234,567'],
    );
    expect(
      [7, 1430, 9999, 44490, 83500, 120000].map(shortCount),
      ['7', '1,430', '9,999', '44.5k', '83.5k', '120k'],
    );
  });
}
