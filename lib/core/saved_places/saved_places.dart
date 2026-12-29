import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../own_data/own_data_place.dart';

/// Step11: private saved places.
///
/// Two record kinds, both readable ONLY by the signed-in account. With our own
/// data they live in Supabase (`OwnMyShops`), otherwise in Firestore under
/// `users/{uid}/...`:
///
/// * [SavedOutlet] — a published Master Registry outlet, keyed by its existing
///   canonical place ID. The document ID IS the canonical ID, so saving the
///   same outlet again can never create a second record.
/// * [SavedLink] — a pasted link kept as a personal record even when no outlet
///   is known. Keyed by the SHA-256 of the normalised URL (also checked by the
///   rules), so pasting the same link again cannot duplicate it. The user may
///   match it to an outlet manually; nothing is fetched from the link itself.

/// Firestore document IDs may not contain `/`, be `.`/`..` or look like
/// `__x__`. Registry IDs are trimmed text of 1–256 characters (Control Center
/// constraint), so an ID outside both rules cannot be saved.
bool isSaveableCanonicalId(String id) =>
    id.isNotEmpty &&
    id.length <= 256 &&
    id.trim() == id &&
    !id.contains('/') &&
    id != '.' &&
    id != '..' &&
    !(id.startsWith('__') && id.endsWith('__'));

String? _text(Object? value, int max) =>
    value is String && value.trim().isNotEmpty && value.length <= max
        ? value
        : null;

/// Stores convert their own timestamp type to [DateTime] before parsing.
DateTime? _time(Object? value) => value is DateTime ? value : null;

class SavedOutlet {
  const SavedOutlet({
    required this.canonicalId,
    required this.name,
    this.branch,
    this.savedAt,
  });

  final String canonicalId, name;
  final String? branch;

  /// Null while the server timestamp of a fresh save is still pending.
  final DateTime? savedAt;

  static const maxName = 200, maxBranch = 512;

  /// The public snapshot kept with the record, shown if the outlet is later
  /// withdrawn so the user still recognises what they saved.
  static Map<String, Object> fieldsFor(OwnDataPlace place) => {
        'canonicalPlaceId': place.canonicalId,
        'name': place.name.length > maxName
            ? place.name.substring(0, maxName)
            : place.name,
        if (place.branch case final b? when b.length <= maxBranch) 'branch': b,
      };

  /// Rejects records that do not match the rules' shape instead of guessing.
  static SavedOutlet? fromRecord(String id, Map<String, dynamic> data) {
    final name = _text(data['name'], maxName);
    if (!isSaveableCanonicalId(id) ||
        data['canonicalPlaceId'] != id ||
        name == null) {
      return null;
    }
    return SavedOutlet(
      canonicalId: id,
      name: name,
      branch: _text(data['branch'], maxBranch),
      savedAt: _time(data['savedAt']),
    );
  }
}

enum SavedLinkStatus {
  linkSaved('link_saved'),
  matched('matched');

  const SavedLinkStatus(this.wire);
  final String wire;
}

class SavedLink {
  const SavedLink({
    required this.id,
    required this.url,
    required this.host,
    required this.status,
    this.matchedCanonicalId,
    this.matchedName,
    this.matchedBranch,
    this.savedAt,
  });

  final String id, url, host;
  final SavedLinkStatus status;
  final String? matchedCanonicalId, matchedName, matchedBranch;
  final DateTime? savedAt;

  bool get matched => status == SavedLinkStatus.matched;

  static SavedLink? fromRecord(String id, Map<String, dynamic> data) {
    final url = data['url'], host = _text(data['host'], 253);
    if (url is! String ||
        host == null ||
        PastedLink.normalize(url) != url ||
        PastedLink.idFor(url) != id) {
      return null;
    }
    final wire = data['status'];
    if (wire == SavedLinkStatus.linkSaved.wire) {
      return SavedLink(
        id: id,
        url: url,
        host: host,
        status: SavedLinkStatus.linkSaved,
        savedAt: _time(data['savedAt']),
      );
    }
    final matchedId = data['matchedCanonicalPlaceId'],
        matchedName = _text(data['matchedName'], SavedOutlet.maxName);
    if (wire != SavedLinkStatus.matched.wire ||
        matchedId is! String ||
        !isSaveableCanonicalId(matchedId) ||
        matchedName == null) {
      return null;
    }
    return SavedLink(
      id: id,
      url: url,
      host: host,
      status: SavedLinkStatus.matched,
      matchedCanonicalId: matchedId,
      matchedName: matchedName,
      matchedBranch: _text(data['matchedBranch'], SavedOutlet.maxBranch),
      savedAt: _time(data['savedAt']),
    );
  }
}

/// Pasted link handling: storage only. The link is never opened, fetched or
/// parsed for place data in this phase.
class PastedLink {
  PastedLink._();

  static const maxLength = 2048;
  static final _firstUrl = RegExp(r'https?://\S+', caseSensitive: false);
  static const _trailing = '.,;:!?)]}>\'"';

  /// Normalised `http(s)` URL, or null when the text holds no storable link.
  ///
  /// Shared text such as "Restoran X https://maps.app.goo.gl/abc" is accepted:
  /// the first http(s) URL is taken and trailing punctuation removed. Scheme
  /// and host are lower-cased, the default port and the `#fragment` dropped.
  /// Path and query are kept as pasted. Links carrying credentials
  /// (`user:pass@host`) are refused rather than stored.
  static String? normalize(String raw) {
    if (raw.length > maxLength * 4) return null;
    final match = _firstUrl.firstMatch(raw);
    if (match == null) return null;
    var text = match.group(0)!;
    while (text.isNotEmpty && _trailing.contains(text[text.length - 1])) {
      text = text.substring(0, text.length - 1);
    }
    final uri = Uri.tryParse(text);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty ||
        uri.host.length > 253 ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    // Dart's Uri already lower-cases scheme and host and drops the default
    // port of the scheme; the explicit replace documents the contract.
    final out = uri
        .replace(
          scheme: uri.scheme.toLowerCase(),
          host: uri.host.toLowerCase(),
        )
        .removeFragment()
        .toString();
    // Printable ASCII only (no spaces), the same check as firestore.rules.
    if (out.length > maxLength || !RegExp(r'^[!-~]+$').hasMatch(out)) {
      return null;
    }
    return out;
  }

  /// Lower-case hex SHA-256 of the normalised URL: the record's document ID.
  static String idFor(String normalizedUrl) =>
      sha256.convert(utf8.encode(normalizedUrl)).toString();

  static String hostOf(String normalizedUrl) => Uri.parse(normalizedUrl).host;
}

/// Outcome of a save that may hit an existing record.
enum SaveOutcome { saved, alreadySaved }

/// Storage port for the private records: `OwnMyShops` on our own Supabase, or
/// Firestore while own data is off. Tests use an in-memory fake with the same
/// semantics.
abstract interface class SavedPlacesStore {
  Stream<List<SavedOutlet>> outlets(String uid);
  Stream<List<SavedLink>> links(String uid);

  /// Create-if-absent: never overwrites or duplicates an existing record.
  Future<SaveOutcome> saveOutlet(String uid, OwnDataPlace place);
  Future<void> removeOutlet(String uid, String canonicalId);

  /// [normalizedUrl] must come from [PastedLink.normalize]. Create-if-absent.
  Future<SaveOutcome> saveLink(String uid, String normalizedUrl);

  /// Marks the link as matched to a published outlet the caller has just
  /// re-confirmed through the public detail read.
  Future<void> matchLink(String uid, String linkId, OwnDataPlace place);
  Future<void> unmatchLink(String uid, String linkId);
  Future<void> removeLink(String uid, String linkId);
}
