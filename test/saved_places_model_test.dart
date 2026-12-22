import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/saved_places/saved_places.dart';

import 'own_data_fixtures.dart';

void main() {
  group('PastedLink.normalize', () {
    test('takes the first http(s) URL from shared text and trims punctuation',
        () {
      expect(
        PastedLink.normalize('Restoran X\nhttps://maps.app.goo.gl/AbC123).'),
        'https://maps.app.goo.gl/AbC123',
      );
      expect(
        PastedLink.normalize(
            '  https://www.tiktok.com/@kedai/video/1?lang=ms  '),
        'https://www.tiktok.com/@kedai/video/1?lang=ms',
      );
    });

    test('lower-cases scheme and host, drops fragment and default port', () {
      expect(
        PastedLink.normalize('HTTPS://Maps.Google.COM:443/place/Kedai?q=1#top'),
        'https://maps.google.com/place/Kedai?q=1',
      );
      expect(
        PastedLink.normalize('http://Example.my:8080/a'),
        'http://example.my:8080/a',
      );
    });

    test('keeps path and query exactly, so different links stay distinct', () {
      expect(
        PastedLink.normalize('https://instagram.com/p/AbC/'),
        isNot(PastedLink.normalize('https://instagram.com/p/abc/')),
      );
    });

    test('refuses non-web schemes, credentials, empty, oversize, non-ASCII',
        () {
      for (final bad in [
        '',
        'nasi lemak sedap',
        'javascript:alert(1)',
        'ftp://files.example.com/a',
        'intent://maps',
        'https://user:secret@example.com/a',
        'https://${'a' * 2100}.com',
        'https://kedai.my/${'x' * 2100}',
        'https://',
      ]) {
        expect(PastedLink.normalize(bad), isNull, reason: bad);
      }
      expect(PastedLink.normalize('https://kedai.my/ñ'),
          'https://kedai.my/%C3%B1');
    });

    test('normalize is idempotent', () {
      const raw = 'Lihat https://Maps.App.Goo.gl/xYz#frag!';
      final once = PastedLink.normalize(raw)!;
      expect(PastedLink.normalize(once), once);
    });
  });

  test('link id is the lower-case hex SHA-256 of the normalised URL', () {
    const url = 'https://maps.app.goo.gl/AbC123';
    expect(PastedLink.idFor(url), sha256.convert(utf8.encode(url)).toString());
    expect(PastedLink.idFor(url), matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(PastedLink.hostOf(url), 'maps.app.goo.gl');
  });

  test('canonical IDs follow the registry and Firestore ID limits', () {
    expect(isSaveableCanonicalId('PLC-STEP9R-0002'), isTrue);
    for (final bad in ['', ' PLC-A', 'PLC-A ', 'a/b', '.', '..', '__x__']) {
      expect(isSaveableCanonicalId(bad), isFalse, reason: bad);
    }
    expect(isSaveableCanonicalId('x' * 256), isTrue);
    expect(isSaveableCanonicalId('x' * 257), isFalse);
  });

  group('records', () {
    test('saved outlet fields carry the public snapshot only', () {
      final fields = SavedOutlet.fieldsFor(ownPlace('PLC-B'));
      expect(fields.keys.toSet(), {'canonicalPlaceId', 'name', 'branch'});
      expect(fields['canonicalPlaceId'], 'PLC-B');
      final o = SavedOutlet.fromRecord('PLC-B', {
        ...fields,
        'savedAt': DateTime.utc(2026, 11, 9),
      })!;
      expect(o.name, 'Synthetic Cafe PLC-B');
      expect(o.branch, 'Bangi');
    });

    test('mismatched or malformed outlet records are rejected', () {
      expect(
          SavedOutlet.fromRecord(
              'PLC-B', {'canonicalPlaceId': 'PLC-C', 'name': 'x'}),
          isNull);
      expect(SavedOutlet.fromRecord('PLC-B', {'canonicalPlaceId': 'PLC-B'}),
          isNull);
      expect(
          SavedOutlet.fromRecord(
              'PLC-B', {'canonicalPlaceId': 'PLC-B', 'name': ' '}),
          isNull);
    });

    test('link records parse both statuses and reject forged IDs', () {
      const url = 'https://maps.app.goo.gl/AbC123';
      final id = PastedLink.idFor(url);
      final saved = SavedLink.fromRecord(id, {
        'url': url,
        'host': 'maps.app.goo.gl',
        'status': 'link_saved',
      })!;
      expect(saved.matched, isFalse);
      final matched = SavedLink.fromRecord(id, {
        'url': url,
        'host': 'maps.app.goo.gl',
        'status': 'matched',
        'matchedCanonicalPlaceId': 'PLC-B',
        'matchedName': 'Synthetic Cafe PLC-B',
      })!;
      expect(matched.matched, isTrue);
      expect(matched.matchedCanonicalId, 'PLC-B');
      expect(
        SavedLink.fromRecord('0' * 64, {
          'url': url,
          'host': 'maps.app.goo.gl',
          'status': 'link_saved',
        }),
        isNull,
      );
      expect(
        SavedLink.fromRecord(id, {
          'url': url,
          'host': 'maps.app.goo.gl',
          'status': 'matched',
        }),
        isNull,
      );
    });
  });
}
