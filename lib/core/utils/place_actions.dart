import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/place_summary.dart';
import '../events/event_types.dart';
import '../providers.dart';
import 'map_navigation.dart';
import 'real_place.dart';

/// Tindakan & event berkaitan tempat (Prompt 4 + Prompt 8): buka peta + log
/// AI Brain melalui EventLogger pusat. Dikongsi oleh Suggestion Card dan
/// Restaurant Detail supaya satu logik.

/// Log `suggestion_viewed` (dipanggil bila skrin cadangan dibuka).
/// Tidak crash jika suggestionId hilang (kad dibuka dari nearby/dummy).
void logSuggestionViewed(
  WidgetRef ref,
  PlaceSummary place, {
  required String source,
  String? suggestionId,
  String? sessionId,
}) {
  ref.read(eventLoggerProvider).logSuggestionViewed(
        placeId: place.placeId,
        placeNameSnapshot: place.name,
        suggestionId: suggestionId,
        sessionId: sessionId,
        sourceScreen: source,
        resultSource: place.source,
        isSample: place.isSample,
        matchScore: place.matchScore.toDouble(),
      );
}

// WAVE 6 HOTFIX — `logRestaurantDetailViewed` was removed from here.
//
// It existed so ONE screen could announce a detail view, and that is exactly
// what went wrong: only the suggestion path ever called it, so a view arriving
// from Explore or search was never counted. The detail screen now emits its own
// view once, for every entry route. A per-caller helper would just invite the
// same partial wiring again.

/// Pilih aplikasi peta untuk tempat ini + log `open_map`.
///
/// WAVE 4A — tempat BUKAN-SEBENAR (contoh demo, data sintetik QA) TIDAK
/// PERNAH dibuka. Dahulu fungsi ini membina carian peta daripada nama
/// REKAAN + kawasan SEBENAR (cth. "Raju Banana Leaf Jalan Gasing, PJ"),
/// menghantar pengguna ke kedai sebenar yang namanya kebetulan serupa.
///
/// Memulangkan true jika peta benar-benar dibuka.
Future<bool> openPlaceInMaps(
  WidgetRef ref,
  PlaceSummary place, {
  required String source, // suggestion_card | restaurant_detail
  String? suggestionId,
  String? sessionId,
}) async {
  if (!isNavigablePlace(place)) {
    debugPrint('MakanMana: buka peta DISEKAT untuk tempat bukan-sebenar '
        '(${place.placeId})');
    return false;
  }

  ref.read(eventLoggerProvider).logEvent(
        EventType.openMap,
        placeId: place.placeId,
        placeNameSnapshot: place.name,
        suggestionId: suggestionId,
        sessionId: sessionId,
        sourceScreen: source,
        resultSource: place.source,
        isSample: place.isSample,
        metadata: {'distanceKm': place.distanceKm},
      );

  return showNavigationSheet(
    ref.context,
    MapDestination(
      name: place.name,
      address: place.address,
      lat: place.lat,
      lng: place.lng,
    ),
  );
}
