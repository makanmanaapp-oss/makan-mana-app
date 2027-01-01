import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../own_data/own_data_place.dart';
import '../own_data/own_data_repository.dart';
import '../own_data/shop_submission.dart';
import '../vouches/place_vouch.dart';
import 'saved_places.dart';
import 'visited_places.dart';

typedef _Mine = ({
  String uid,
  List<SavedOutlet> outlets,
  List<SavedLink> links,
  Set<String> visited,
});

/// "Kedai saya" dalam Supabase MakanMana sendiri: kedai disimpan, pernah pergi,
/// pautan dan syor. Peraturan sebenar ada pada pangkalan data
/// (`own_data_mine_v1`); setiap perubahan dijawab dengan senarai terkini.
class OwnMyShops
    implements SavedPlacesStore, VisitedPlacesStore, PlaceVouchRepository {
  OwnMyShops(this.settings, this.client, this.idToken);

  final OwnDataSettings settings;
  final http.Client client;

  /// Bukti log masuk semasa, atau null jika tetamu.
  final Future<String?> Function() idToken;

  final _changes = StreamController<_Mine>.broadcast();
  _Mine? _now;
  Future<void>? _loading;

  /// Senarai dibaca dan diubah satu demi satu, jadi jawapan lama tidak boleh
  /// menindih yang baharu.
  Future<void> _queue = Future.value();

  void dispose() => unawaited(_changes.close());

  Future<T> _inOrder<T>(Future<T> Function() job) {
    final result = _queue.then((_) => job());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _load(String uid) => _loading ??= _inOrder(
        () => _change(uid, 'list', const {}),
      ).whenComplete(() => _loading = null);

  Stream<T> _watch<T>(String uid, T Function(_Mine) pick) =>
      Stream.multi((out) {
        final changes = _changes.stream
            .where((mine) => mine.uid == uid)
            .listen((mine) => out.add(pick(mine)));
        out.onCancel = changes.cancel;
        if (_now case final now? when now.uid == uid) out.add(pick(now));
        _load(uid).then<void>((_) {},
            onError: (Object error, StackTrace stack) {
          // Senarai yang sudah dipaparkan lebih berguna daripada ralat.
          if (_now?.uid != uid && !out.isClosed) out.addError(error, stack);
        });
      });

  @override
  Stream<List<SavedOutlet>> outlets(String uid) =>
      _watch(uid, (mine) => mine.outlets);

  @override
  Stream<List<SavedLink>> links(String uid) =>
      _watch(uid, (mine) => mine.links);

  @override
  Stream<Set<String>> visited(String uid) =>
      _watch(uid, (mine) => mine.visited);

  @override
  Future<SaveOutcome> saveOutlet(String uid, OwnDataPlace place) =>
      _write(uid, 'save', {'id': place.canonicalId});

  @override
  Future<void> removeOutlet(String uid, String canonicalId) =>
      _write(uid, 'unsave', {'id': canonicalId});

  @override
  Future<void> setVisited(String uid, SavedOutlet outlet, bool visited) =>
      _write(uid, visited ? 'visit' : 'unvisit', {'id': outlet.canonicalId});

  @override
  Future<SaveOutcome> saveLink(String uid, String normalizedUrl) =>
      _write(uid, 'link', {'url': normalizedUrl});

  @override
  Future<void> matchLink(String uid, String linkId, OwnDataPlace place) =>
      _write(uid, 'match', {'id': linkId, 'place_id': place.canonicalId});

  @override
  Future<void> unmatchLink(String uid, String linkId) =>
      _write(uid, 'unmatch', {'id': linkId});

  @override
  Future<void> removeLink(String uid, String linkId) =>
      _write(uid, 'unlink', {'id': linkId});

  /// Untuk pemadaman akaun: buang semua rekod orang ini daripada Supabase.
  /// Threads dahulu: gambar dan siaran ialah yang dilihat orang lain.
  Future<void> forget(String uid) async {
    await threads(uid, 'forget');
    await _write(uid, 'forget', const {});
  }

  /// Badge orang ini (`own_data_badges_v1`): kiraan, KPI dan yang ditunjuk.
  Future<Map<String, dynamic>> badges(
    String uid,
    String action, [
    Map<String, Object?> item = const {},
  ]) =>
      _ask(uid, action, item, about: 'badges');

  /// Ulasan kedai (`own_data_reviews_v1`): baca, check-in, tulis, padam, lapor.
  Future<Map<String, dynamic>> reviews(
    String uid,
    String action, [
    Map<String, Object?> item = const {},
  ]) =>
      _ask(uid, action, item, about: 'reviews');

  /// Fakta kedai (`own_data_facts_v1`): halal, waktu, dan apa yang belum ada.
  Future<Map<String, dynamic>> facts(
    String uid,
    String action, [
    Map<String, Object?> item = const {},
  ]) =>
      _ask(uid, action, item, about: 'facts');

  /// Threads (`own_data_threads_v1`): siaran, suka, komen, ikut dan profil.
  Future<Map<String, dynamic>> threads(
    String uid,
    String action, [
    Map<String, Object?> item = const {},
  ]) =>
      _ask(uid, action, item, about: 'threads');

  /// Grup (`own_data_groups_v1`): ahli, jemputan, undian, status dan bil.
  Future<Map<String, dynamic>> groups(
    String uid,
    String action, [
    Map<String, Object?> item = const {},
  ]) =>
      _ask(uid, action, item, about: 'groups');

  /// Simpan gambar untuk siaran atau profil; jawapannya ialah tempat gambar itu.
  Future<String> photo(String uid, Uint8List bytes, String type) async {
    final answer =
        await _ask(uid, '', const {}, photo: (bytes: bytes, type: type));
    if (answer['path'] case final String path) return path;
    throw const ShopException(ShopProblem.tryAgain);
  }

  /// Kupon (`own_data_coupons_v1`): yang sedang berjalan, dan menebus kod.
  Future<Map<String, dynamic>> coupons(
    String uid,
    String action, [
    Map<String, Object?> item = const {},
  ]) =>
      _ask(uid, action, item, about: 'coupons');

  @override
  Future<VouchSnapshot> read(String uid, String canonicalId) async =>
      _vouches(await _ask(uid, 'vouches', {'id': canonicalId}));

  @override
  Future<VouchSnapshot> set(
    String uid,
    String canonicalId,
    PlaceVouch? vouch,
  ) async =>
      _vouches(await _ask(uid, vouch == null ? 'unvouch' : 'vouch', {
        'id': canonicalId,
        if (vouch != null) ...{
          'recommend': vouch.recommend,
          'tags': [for (final tag in vouch.tags) tag.wire],
        },
      }));

  static VouchSnapshot _vouches(Map<String, dynamic> answer) => (
        mine: PlaceVouch.fromMap(answer['mine'] as Map<String, dynamic>?),
        stats: VouchStats.fromMap(answer['stats'] as Map<String, dynamic>),
      );

  Future<SaveOutcome> _write(
    String uid,
    String action,
    Map<String, Object?> item,
  ) =>
      _inOrder(() => _change(uid, action, item));

  Future<SaveOutcome> _change(
    String uid,
    String action,
    Map<String, Object?> item,
  ) async {
    final answer = await _ask(uid, action, item);
    final _Mine mine;
    try {
      final shops = (answer['shops'] as List).cast<Map<String, dynamic>>();
      mine = (
        uid: uid,
        outlets: [
          for (final shop in shops)
            if (shop['saved_at'] != null)
              if (_outlet(shop) case final outlet?) outlet,
        ],
        links: [
          for (final link
              in (answer['links'] as List).cast<Map<String, dynamic>>())
            if (_link(link) case final saved?) saved,
        ],
        visited: {
          for (final shop in shops)
            if (shop['visited_at'] != null) shop['id'] as String,
        },
      );
    } catch (_) {
      throw const ShopException(ShopProblem.tryAgain);
    }
    _now = mine;
    if (!_changes.isClosed) _changes.add(mine);
    return answer['added'] == false
        ? SaveOutcome.alreadySaved
        : SaveOutcome.saved;
  }

  static String? _short(Object? text, int max) => text is String
      ? (text.length > max ? text.substring(0, max) : text)
      : null;

  static DateTime? _time(Object? value) =>
      value is String ? DateTime.parse(value).toLocal() : null;

  static SavedOutlet? _outlet(Map<String, dynamic> shop) {
    final id = shop['id'] as String;
    return SavedOutlet.fromRecord(id, {
      'canonicalPlaceId': id,
      'name': _short(shop['name'], SavedOutlet.maxName),
      'branch': _short(shop['branch'], SavedOutlet.maxBranch),
      'savedAt': _time(shop['saved_at']),
    });
  }

  static SavedLink? _link(Map<String, dynamic> link) {
    final url = link['url'] as String, place = link['place_id'];
    return SavedLink.fromRecord(link['id'] as String, {
      'url': url,
      'host': PastedLink.hostOf(url),
      'status':
          (place == null ? SavedLinkStatus.linkSaved : SavedLinkStatus.matched)
              .wire,
      'matchedCanonicalPlaceId': place,
      'matchedName': _short(link['name'], SavedOutlet.maxName),
      'matchedBranch': _short(link['branch'], SavedOutlet.maxBranch),
      'savedAt': _time(link['saved_at']),
    });
  }

  /// Akaun yang memiliki bukti log masuk ini. Pelayan yang mengesahkannya; ini
  /// hanya memastikan pertukaran akaun tidak menulis pada akaun yang salah.
  static String? _subject(String token) {
    try {
      final parts = token.split('.');
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return (claims as Map<String, dynamic>)['sub'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _ask(
    String uid,
    String action,
    Map<String, Object?> item, {
    String? about,
    ({Uint8List bytes, String type})? photo,
  }) async {
    final String? token;
    try {
      token = await idToken().timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ShopException(ShopProblem.tryAgain);
    }
    if (uid.isEmpty || token == null || _subject(token) != uid) {
      throw const ShopException(ShopProblem.signIn);
    }
    final int status;
    final Object? body;
    try {
      (:status, :body) = await postOwnData(
        client,
        settings,
        '/functions/v1/kedai-saya',
        {if (about != null) 'about': about, 'action': action, 'item': item},
        bearer: token,
        photo: photo,
        // Talian perlahan perlu masa untuk gambar; siaran lama dibawa sekali.
        timeout: Duration(
            seconds: photo != null
                ? 45
                : action == 'bring'
                    ? 90
                    : 12),
      );
    } catch (_) {
      throw const ShopException(ShopProblem.tryAgain);
    }
    if (status == 200 && body is Map<String, dynamic>) return body;
    throw ShopException(switch (status) {
      400 => ShopProblem.invalid,
      401 => ShopProblem.signIn,
      403 => ShopProblem.blocked,
      404 => ShopProblem.unavailable,
      409 => about == 'threads' ? ShopProblem.taken : ShopProblem.far,
      425 => ShopProblem.early,
      429 => ShopProblem.limit,
      _ => ShopProblem.tryAgain,
    });
  }
}
