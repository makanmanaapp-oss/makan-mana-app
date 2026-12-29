import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/event_log.dart';
import '../events/event_types.dart';
import '../providers.dart';
import '../providers/makanmana_user_context_provider.dart';
import '../utils/time_slot_utils.dart';
import '../utils/real_place.dart';

/// Pusat log event AI Brain (Prompt 8). SATU kontrak untuk semua penulisan
/// event client. Melampirkan medan konteks biasa dari MakanManaUserContext,
/// membersih metadata sensitif, dan menulis ke events/{eventId} secara
/// fire-and-forget. TIDAK PERNAH melempar ke UI.
class EventLogger {
  EventLogger(this._ref);

  final Ref _ref;

  /// Kunci metadata sensitif yang TIDAK boleh dilog mentah (privasi).
  static const _sensitiveKeys = {
    'allergies',
    'allergyList',
    'dislikedFoods',
    'medicalConditions',
    'medicalCondition',
    'injury',
    'injuryNote',
    'bodyStats',
    'weightKg',
    'heightCm',
    'bmi',
    'phone',
    'phoneNumber',
    'email',
    'lat',
    'lng',
    'latitude',
    'longitude',
    'receipt',
    'receiptText',
    'ocrText',
  };

  static const _daysOfWeek = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
  ];

  String get _uid => _ref.read(authRepositoryProvider).currentUser?.uid ?? '';

  /// Log satu event. Semua parameter selain [eventType] adalah pilihan.
  /// Kegagalan log tidak boleh menyekat aliran pengguna.
  void logEvent(
    String eventType, {
    String? sourceScreen,
    String? sessionId,
    String? suggestionId,
    String? placeId,
    String? placeNameSnapshot,
    String? sourceMode,
    String? resultSource,
    bool isSample = false,
    bool isPreview = false,
    double? matchScore,
    List<String>? negativeSignals,
    Map<String, dynamic>? metadata,
  }) {
    try {
      // WAVE 4A — tindakan pada tempat BUKAN-SEBENAR (contoh demo, sintetik QA)
      // tidak pernah menjadi isyarat citarasa. Ini ialah titik cekik tunggal
      // klien; pelayan menguatkuasakan perkara sama dalam `submitFeedback`.
      if (placeId != null && !isRealPlaceId(placeId)) {
        debugPrint('MakanMana EventLogger: $eventType DILANGKAU '
            '(tempat bukan-sebenar)');
        return;
      }
      final ctx = _ref.read(makanManaUserContextProvider);
      final now = DateTime.now();
      _ref.read(eventRepositoryProvider).log(
            EventLog(
              userId: _uid,
              eventType: eventType,
              timeSlot: TimeSlotUtils.now(),
              languageCode: ctx.languageCode,
              plan: ctx.plan,
              mood: ctx.selectedMood,
              source: 'client',
              sourceScreen: sourceScreen,
              dayOfWeek: _daysOfWeek[(now.weekday - 1) % 7],
              radiusKm: ctx.effectiveRadiusKm,
              radiusMeters: ctx.effectiveRadiusMeters,
              locationGrid: coarseArea(ctx.currentLat, ctx.currentLng),
              sessionId: sessionId,
              suggestionId: suggestionId,
              placeId: placeId,
              placeNameSnapshot: placeNameSnapshot,
              sourceMode: sourceMode,
              resultSource: resultSource,
              isSample: isSample,
              isPreview: isPreview,
              matchScore: matchScore,
              negativeSignals: negativeSignals ?? const [],
              clientTimestampMs: now.millisecondsSinceEpoch,
              metadata: _sanitize(metadata),
            ),
          );
    } catch (e) {
      // Log tidak boleh menjatuhkan UI.
      debugPrint('MakanMana EventLogger: $eventType gagal: $e');
    }
  }

  // ---------------- Kaedah pembantu ----------------

  void logScreenView(String screenName) =>
      logEvent(EventType.screenView, sourceScreen: screenName);

  void logSuggestionViewed({
    required String placeId,
    String? placeNameSnapshot,
    String? suggestionId,
    String? sessionId,
    String? sourceScreen,
    String? sourceMode,
    String? resultSource,
    bool isSample = false,
    bool isPreview = false,
    double? matchScore,
  }) =>
      logEvent(
        EventType.suggestionViewed,
        placeId: placeId,
        placeNameSnapshot: placeNameSnapshot,
        suggestionId: suggestionId,
        sessionId: sessionId,
        sourceScreen: sourceScreen ?? SourceScreen.suggestion,
        sourceMode: sourceMode,
        resultSource: resultSource,
        isSample: isSample,
        isPreview: isPreview,
        matchScore: matchScore,
      );

  void logPreviewShown({
    required String placeId,
    String? placeNameSnapshot,
    String? resultSource,
    double? matchScore,
    int? rankPosition,
    int? candidateCount,
    bool isSample = false,
  }) =>
      logEvent(
        EventType.suggestionPreviewShown,
        placeId: placeId,
        placeNameSnapshot: placeNameSnapshot,
        sourceScreen: SourceScreen.home,
        sourceMode: SourceMode.preview,
        resultSource: resultSource,
        isPreview: true,
        isSample: isSample,
        matchScore: matchScore,
        metadata: {
          if (rankPosition != null) 'rankPosition': rankPosition,
          if (candidateCount != null) 'candidateCount': candidateCount,
        },
      );

  /// Kad kedai sendiri yang ditolak. Kad daripada pelayan TIDAK menggunakan
  /// ini: `nextSuggestion` sudah merekod penolakannya sendiri.
  void logOwnShopRejected({
    required String placeId,
    required String placeNameSnapshot,
    required String reason,
    required String origin,
    String? sessionId,
    String? sourceMode,
    String? resultSource,
  }) =>
      logEvent(
        EventType.suggestionReject,
        placeId: placeId,
        placeNameSnapshot: placeNameSnapshot,
        sessionId: sessionId,
        sourceScreen: SourceScreen.suggestion,
        sourceMode: sourceMode,
        resultSource: resultSource,
        metadata: {'reason': reason, 'origin': origin},
      );

  void logNoMoreSuggestions({String? sessionId, String? sourceMode}) =>
      logEvent(
        EventType.noMoreSuggestions,
        sessionId: sessionId,
        sourceScreen: SourceScreen.suggestion,
        sourceMode: sourceMode,
      );

  void logMealLogged({
    required String source,
    String? placeId,
    String? placeNameSnapshot,
    String? sourceMode,
    bool fromSuggestion = false,
    bool isSample = false,
    String? mealId,
  }) =>
      logEvent(
        EventType.mealLogged,
        placeId: placeId,
        placeNameSnapshot: placeNameSnapshot,
        sourceMode: sourceMode,
        isSample: isSample,
        metadata: {
          'source': source,
          'fromSuggestion': fromSuggestion,
          if (mealId != null) 'mealId': mealId,
        },
      );

  // ---------------- Dalaman ----------------

  /// Grid lokasi KASAR (~1km) — bukan lat/lng tepat (privasi).
  /// Kawasan kira-kira 2 km × 2 km. Aktiviti disimpan bersama akaun, jadi grid
  /// carian yang lebih halus (~110 m) tidak boleh direkod di sini: polisi
  /// privasi dan borang stor menjanjikan lokasi anggaran sahaja.
  @visibleForTesting
  static String? coarseArea(double? lat, double? lng) {
    if (lat == null || lng == null) return null;
    String step(double v) => ((v * 50).round() / 50).toStringAsFixed(2);
    return '${step(lat)},${step(lng)}';
  }

  /// Buang kunci sensitif; tukar senarai alahan kepada kiraan sahaja.
  Map<String, dynamic> _sanitize(Map<String, dynamic>? input) {
    if (input == null || input.isEmpty) return const {};
    final out = <String, dynamic>{};
    input.forEach((key, value) {
      if (_sensitiveKeys.contains(key)) {
        // Simpan isyarat tanpa butiran sensitif.
        if ((key == 'allergies' || key == 'allergyList') && value is List) {
          out['allergyFlagCount'] = value.length;
        }
        return;
      }
      out[key] = value;
    });
    return out;
  }
}
