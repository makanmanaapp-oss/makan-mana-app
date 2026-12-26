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
/// only when they submit something.
Future<({int status, Object? body})> postOwnData(
  http.Client client,
  OwnDataSettings settings,
  String path,
  Map<String, Object?> body, {
  Duration timeout = const Duration(seconds: 8),
  String? bearer,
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
        'Content-Type': 'application/json',
        if (bearer != null) 'Authorization': 'Bearer $bearer',
      })
      ..body = jsonEncode(body);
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
  Future<List<OwnDataPlace>> _rpc(String name, Map<String, Object> body) async {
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
    if (value is! List || value.length > 100) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return value.map((row) {
      if (row is! Map<String, dynamic>) {
        throw const OwnDataException(OwnDataProblem.invalidResponse);
      }
      return OwnDataPlace.fromJson(row);
    }).toList(growable: false);
  }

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
    final term = filters.term.trim();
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
        if (filters.active) ...{
          'p_term': term,
          if (filters.priceRange case final priceRange?)
            'p_price_range': priceRange.name,
          'p_verified_halal': filters.verifiedHalal,
          if (filters.meal case final meal?) 'p_meal': meal.name,
        },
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
