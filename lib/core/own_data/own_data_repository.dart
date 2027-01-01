import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:http/http.dart' as http;
import '../qa/qa_own_data_loopback.dart';
import 'own_data_place.dart';

class OwnDataSettings {
  const OwnDataSettings({
    required this.enabled,
    required this.origin,
    required this.publishableKey,
    this.qaLoopbackHttp = false,
  });
  const OwnDataSettings.environment({this.qaLoopbackHttp = false})
      : enabled = const bool.fromEnvironment('MM_OWN_DATA_EXPLORE'),
        origin = const String.fromEnvironment('MM_OWN_DATA_URL'),
        publishableKey = const String.fromEnvironment(
          'MM_OWN_DATA_PUBLISHABLE_KEY',
        );
  final bool enabled;
  final String origin, publishableKey;

  /// Granted only by the QA bootstrap (`bootstrapQaOwnDataLoopback`) after the
  /// emulator gate passed and the USB-tunnelled gateway answered from the phone.
  /// It never relaxes anything else: see [configured].
  final bool qaLoopbackHttp;

  bool get configured {
    final u = Uri.tryParse(origin);
    if (u == null ||
        !RegExp(r'^sb_publishable_[a-zA-Z0-9_-]+$').hasMatch(publishableKey)) {
      return false;
    }
    if (u.scheme == 'https') {
      return u.host.isNotEmpty &&
          u.userInfo.isEmpty &&
          (u.path.isEmpty || u.path == '/') &&
          !u.hasQuery &&
          !u.hasFragment;
    }
    // QA debug only: plain HTTP to exactly http://127.0.0.1:56321 over adb
    // reverse. `kDebugMode` is a compile-time false in release and profile
    // builds, so this branch cannot accept HTTP there whatever is passed in.
    return kDebugMode && qaLoopbackHttp && isQaOwnDataLoopbackOrigin(u);
  }
}

/// One bounded POST to our own Supabase: no redirects, a size limit and one
/// deadline for the whole exchange. [bearer] is the person's own sign-in, sent
/// only when they submit something. A [photo] is sent as it is, in place of
/// [body].
Future<({int status, Object? body})> postOwnData(
  http.Client client,
  OwnDataSettings settings,
  String path,
  Map<String, Object?> body, {
  Duration timeout = const Duration(seconds: 8),
  String? bearer,
  ({Uint8List bytes, String type})? photo,
}) async {
  const maxBytes = HttpOwnDataRepository.maxBytes;
  final abort = Completer<void>(), watch = Stopwatch()..start();
  StreamIterator<List<int>>? iterator;
  try {
    final request = http.AbortableRequest(
      'POST',
      Uri.parse(settings.origin).resolve(path),
      abortTrigger: abort.future,
    )
      ..followRedirects = false
      ..headers.addAll({
        'apikey': settings.publishableKey,
        'Content-Type': photo?.type ?? 'application/json',
        if (bearer != null) 'Authorization': 'Bearer $bearer',
      })
      ..bodyBytes = photo?.bytes ?? utf8.encode(jsonEncode(body));
    final response = await client.send(request).timeout(timeout);
    if (response.statusCode != 200) {
      return (status: response.statusCode, body: null);
    }
    if ((response.contentLength ?? 0) > maxBytes) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    iterator = StreamIterator(response.stream);
    final bytes = BytesBuilder(copy: false);
    while (true) {
      final remaining = timeout - watch.elapsed;
      if (remaining <= Duration.zero) {
        throw TimeoutException('own_data_timeout');
      }
      if (!await iterator.moveNext().timeout(remaining)) break;
      if (bytes.length + iterator.current.length > maxBytes) {
        throw const OwnDataException(OwnDataProblem.invalidResponse);
      }
      bytes.add(iterator.current);
    }
    return (status: 200, body: jsonDecode(utf8.decode(bytes.takeBytes())));
  } on OwnDataException {
    rethrow;
  } on FormatException {
    throw const OwnDataException(OwnDataProblem.invalidResponse);
  } catch (_) {
    throw const OwnDataException(OwnDataProblem.unavailable);
  } finally {
    if (!abort.isCompleted) abort.complete();
    await iterator?.cancel();
  }
}

/// Public PostgREST reads only. No provider lookup or stale cache fallback.
class HttpOwnDataRepository implements OwnDataRepository {
  HttpOwnDataRepository(
    this.settings,
    this.client, {
    this.timeout = const Duration(seconds: 8),
  }) {
    if (!settings.configured) {
      throw ArgumentError('own_data_public_configuration_required');
    }
  }
  final OwnDataSettings settings;
  final http.Client client;
  final Duration timeout;
  static const maxBytes = 1024 * 1024;

  /// Had pelayan untuk halaman terakhir senarai peta.
  static const maxOffset = 1000;

  Future<Object?> _call(String name, Map<String, Object> body) async {
    final (:status, body: value) = await postOwnData(
      client,
      settings,
      '/rest/v1/rpc/$name',
      body,
      timeout: timeout,
    );
    if (status != 200) {
      throw const OwnDataException(OwnDataProblem.unavailable);
    }
    return value;
  }

  static List<T> _rows<T>(
    Object? value,
    int max,
    T Function(Map<String, dynamic>) read,
  ) {
    if (value is! List || value.length > max) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return value.map((row) {
      if (row is! Map<String, dynamic>) {
        throw const OwnDataException(OwnDataProblem.invalidResponse);
      }
      return read(row);
    }).toList(growable: false);
  }

  Future<List<OwnDataPlace>> _rpc(
          String name, Map<String, Object> body) async =>
      _rows(await _call(name, body), 100, OwnDataPlace.fromJson);

  static Map<String, Object> _filters(OwnDataAreaFilters filters) => {
        if (filters.active) ...{
          'p_term': filters.term.trim(),
          if (filters.priceRange case final priceRange?)
            'p_price_range': priceRange.name,
          'p_verified_halal': filters.verifiedHalal,
          if (filters.meal case final meal?) 'p_meal': meal.name,
        },
      };

  @override
  Future<OwnDataPage> area(
    OwnDataBounds b, {
    String after = '',
    int limit = 50,
    OwnDataAreaFilters filters = const OwnDataAreaFilters(),
  }) async {
    if (!b.searchable) {
      throw const OwnDataException(OwnDataProblem.areaTooLarge);
    }
    if (limit < 1 || limit > 100 || after.length > 256) {
      throw ArgumentError('invalid_page_request');
    }
    if (!filters.validTerm) {
      throw ArgumentError('invalid_search_term');
    }
    final rows = await _rpc(
      'own_data_area_v2',
      {
        'p_south': b.south,
        'p_north': b.north,
        'p_west': b.west,
        'p_east': b.east,
        'p_after': after,
        'p_limit': limit,
        ..._filters(filters),
      },
    );
    if (rows.length > limit) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    var last = after;
    for (final p in rows) {
      if (!b.contains(p) ||
          !filters.acceptsPublishedFlags(p) ||
          compareCanonicalIds(p.canonicalId, last) <= 0) {
        throw const OwnDataException(OwnDataProblem.invalidResponse);
      }
      last = p.canonicalId;
    }
    return OwnDataPage(rows, rows.length == limit ? last : null);
  }

  @override
  Future<OwnDataMapAnswer> map(
    OwnDataBounds b, {
    ({double latitude, double longitude})? near,
    int limit = 30,
    int offset = 0,
    bool marks = true,
    OwnDataAreaFilters filters = const OwnDataAreaFilters(),
  }) async {
    if (!b.valid) throw const OwnDataException(OwnDataProblem.areaTooLarge);
    if (limit < 0 || limit > 100 || offset < 0 || offset > maxOffset) {
      throw ArgumentError('invalid_page_request');
    }
    if (!filters.validTerm) throw ArgumentError('invalid_search_term');
    // Lokasi pengguna dihantar anggaran 100 m sahaja, seperti carian lain.
    double about(double v) => (v * 1000).roundToDouble() / 1000;
    final value = await _call('own_data_map_v1', {
      'p_south': b.south,
      'p_north': b.north,
      'p_west': b.west,
      'p_east': b.east,
      if (near != null) ...{
        'p_lat': about(near.latitude),
        'p_lng': about(near.longitude),
      },
      'p_limit': limit,
      if (offset > 0) 'p_offset': offset,
      if (!marks) 'p_marks': false,
      ..._filters(filters),
    });
    if (value is! Map<String, dynamic>) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    final total = value['total'], reviewed = value['reviewed'];
    final places = _rows(value['places'], limit, OwnDataPlace.fromJson);
    final found = _rows(value['marks'], 4000, OwnDataMark.fromJson);
    if (total is! int ||
        reviewed is! bool ||
        total < places.length ||
        {for (final p in places) p.canonicalId}.length != places.length ||
        places
            .any((p) => !b.contains(p) || !filters.acceptsPublishedFlags(p)) ||
        (marks
            ? found.fold(0, (sum, m) => sum + m.count) != total
            : found.isNotEmpty)) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return OwnDataMapAnswer(
      total: total,
      hasReviewed: reviewed,
      marks: found,
      places: places,
    );
  }

  @override
  Future<OwnDataPlace?> detail(String id) async {
    if (id.trim().isEmpty || id.length > 256) {
      throw ArgumentError('invalid_canonical_id');
    }
    final rows = await _rpc('own_data_detail_v2', {'p_canonical_place_id': id});
    if (rows.length > 1 || (rows.isNotEmpty && rows.single.canonicalId != id)) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return rows.isEmpty ? null : rows.single;
  }
}
