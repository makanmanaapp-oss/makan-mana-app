import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/events/event_types.dart';
import '../../core/providers.dart';
import '../../core/services/cloud_suggestion_service.dart';
import '../../core/utils/real_place.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/utils/time_slot_utils.dart';
import '../../models/meal.dart';
import '../../models/place_summary.dart';
import '../../core/taste/taste_memory.dart';
import '../badges/badge_nudges.dart';
import 'taste_engine.dart';

/// Asal cadangan yang sedang dipapar (menentukan tingkah laku accept/reject).
/// spin    = sesi spin sebenar (had spin, sessionId + suggestionId pelayan).
/// preview = Home AI Pick (mode preview: TIADA had, mungkin tiada suggestionId).
/// nearby  = dibuka dari senarai berdekatan / laluan generik.
/// sample  = data contoh/mock/demo (JANGAN latih sebagai pembelajaran sebenar).
enum SuggestionOrigin { spin, preview, nearby, sample }

/// Keadaan gelung tindakan cadangan (Prompt 7). Menjejak calon semasa,
/// alternatif tempatan, id sesi, dan bendera pemprosesan untuk elak
/// meal berganda / tekan dua kali.
@immutable
class SuggestionActionState {
  const SuggestionActionState({
    this.place,
    this.origin = SuggestionOrigin.nearby,
    this.suggestionId,
    this.sessionId,
    this.source,
    this.isSample = false,
    this.alternatives = const [],
    this.rejectedPlaceIds = const [],
    this.shownPlaceIds = const [],
    this.acceptedPlaceId,
    this.processing = false,
    this.accepted = false,
    this.noMore = false,
    this.rejectError = false,
    this.mood,
    this.radiusMeters,
    this.rankPosition,
    this.candidateCount,
    this.contextHash,
    this.swipe = false,
    this.upNext,
    this.previous,
  });

  final PlaceSummary? place;
  final SuggestionOrigin origin;
  final String? suggestionId;
  final String? sessionId;
  final String? source;
  final bool isSample;
  final List<PlaceSummary> alternatives;
  final List<String> rejectedPlaceIds;
  final List<String> shownPlaceIds;
  final String? acceptedPlaceId;

  /// Sedang memproses accept/reject (butang dimatikan sementara).
  final bool processing;

  /// Sudah accept — elak submit berganda / meal berganda.
  final bool accepted;

  /// Semua alternatif tempatan habis (papar keadaan kosong).
  final bool noMore;

  /// Phase Master-fix — Reject authoritative (Algorithm 2) gagal SEMENTARA
  /// (rangkaian/pelayan). UI papar keadaan "cuba lagi" JUJUR. TIDAK PERNAH
  /// jatuh ke tempat dummy dalam sesi Algorithm 2 (kekalkan kad semasa).
  final bool rejectError;

  final String? mood;
  final int? radiusMeters;
  final int? rankPosition;
  final int? candidateCount;

  /// Phase 2.2D — contextHash opaque untuk Reject/Next authoritative (server).
  final String? contextHash;

  /// Kad daripada kedai sendiri: boleh dileret, dan disusun dalam telefon.
  final bool swipe;

  /// Kad di belakang kad semasa.
  final PlaceSummary? upNext;

  /// Kad terakhir yang ditolak, selagi ia boleh dikembalikan.
  final PlaceSummary? previous;

  bool get isSpin => origin == SuggestionOrigin.spin;

  SuggestionActionState copyWith({
    PlaceSummary? place,
    SuggestionOrigin? origin,
    Object? suggestionId = _sentinel,
    Object? sessionId = _sentinel,
    String? source,
    bool? isSample,
    List<PlaceSummary>? alternatives,
    List<String>? rejectedPlaceIds,
    List<String>? shownPlaceIds,
    Object? acceptedPlaceId = _sentinel,
    bool? processing,
    bool? accepted,
    bool? noMore,
    bool? rejectError,
    String? mood,
    int? radiusMeters,
    int? rankPosition,
    int? candidateCount,
    Object? contextHash = _sentinel,
    Object? upNext = _sentinel,
    Object? previous = _sentinel,
  }) {
    return SuggestionActionState(
      place: place ?? this.place,
      origin: origin ?? this.origin,
      suggestionId:
          suggestionId == _sentinel ? this.suggestionId : suggestionId as String?,
      sessionId: sessionId == _sentinel ? this.sessionId : sessionId as String?,
      source: source ?? this.source,
      isSample: isSample ?? this.isSample,
      alternatives: alternatives ?? this.alternatives,
      rejectedPlaceIds: rejectedPlaceIds ?? this.rejectedPlaceIds,
      shownPlaceIds: shownPlaceIds ?? this.shownPlaceIds,
      acceptedPlaceId: acceptedPlaceId == _sentinel
          ? this.acceptedPlaceId
          : acceptedPlaceId as String?,
      processing: processing ?? this.processing,
      accepted: accepted ?? this.accepted,
      noMore: noMore ?? this.noMore,
      rejectError: rejectError ?? this.rejectError,
      mood: mood ?? this.mood,
      radiusMeters: radiusMeters ?? this.radiusMeters,
      rankPosition: rankPosition ?? this.rankPosition,
      candidateCount: candidateCount ?? this.candidateCount,
      contextHash:
          contextHash == _sentinel ? this.contextHash : contextHash as String?,
      swipe: swipe,
      upNext: upNext == _sentinel ? this.upNext : upNext as PlaceSummary?,
      previous:
          previous == _sentinel ? this.previous : previous as PlaceSummary?,
    );
  }

  static const _sentinel = Object();
}

/// Pemilik tunggal gelung Accept/Reject/Next untuk Suggestion Screen (Prompt 7).
/// Menyatukan spin (sebenar), preview (Home) dan sample supaya setiap satu
/// dikendalikan dengan selamat & jujur.
class SuggestionActionController extends StateNotifier<SuggestionActionState> {
  SuggestionActionController(this._ref)
      : super(const SuggestionActionState());

  final Ref _ref;

  String get _uid => _ref.read(authRepositoryProvider).currentUser?.uid ?? '';

  // ---------- Kad kedai sendiri (leret) ----------

  TasteEngine get _taste => _ref.read(tasteEngineProvider);
  TasteDeck? _deck;
  Future<void>? _opening;
  TasteMemory? _beforeReject;
  final Set<String> _liked = {};

  /// Mula menyusun kad di belakang [place]. [deck] sudah sedia untuk spin.
  void _startDeck(PlaceSummary place, TasteDeck? deck) {
    _deck = null;
    _beforeReject = null;
    _liked.clear();
    if (!state.swipe) {
      _opening = null;
      return;
    }
    _taste.shown(place);
    if (deck != null) {
      _deck = deck;
      _opening = null;
      state = state.copyWith(upNext: deck.draw());
      return;
    }
    _opening = () async {
      try {
        final opened =
            await _taste.open(cards: TasteEngine.homeCards, first: place);
        if (!mounted || state.place?.placeId != place.placeId) return;
        _deck = opened;
        state = state.copyWith(upNext: opened.draw());
      } on TasteUnavailable {
        // Kad ini masih boleh dibuka; cuma tiada kad seterusnya.
      }
    }();
  }

  bool _canSwipe(PlaceSummary place) =>
      !place.isSample && _ref.read(ownTasteProvider);

  /// Berminat dengan kad semasa. Skrin membuka profil kedai selepas ini.
  void like() {
    final s = state, place = s.place;
    if (place == null || !s.swipe) return;
    _settle();
    if (!_liked.add(place.placeId)) return;
    _taste.like(place);
    final uid = _ref.read(currentUidProvider);
    if (uid.isNotEmpty) {
      final prefs = _ref.read(appPrefsProvider);
      unawaited(prefs.setSpinLikesFor(uid, prefs.spinLikesFor(uid) + 1));
      _ref.read(badgeNudgesProvider).add(const {BadgeSource.spins});
    }
    _ref.read(eventLoggerProvider).logEvent(
          EventType.suggestionLiked,
          placeId: place.placeId,
          placeNameSnapshot: place.name,
          sessionId: s.sessionId,
          sourceScreen: SourceScreen.suggestion,
          sourceMode: _mode(s),
          resultSource: s.source,
        );
  }

  /// Penolakan sebelum ini muktamad sebaik sahaja kad ini dipilih.
  void _settle() {
    _beforeReject = null;
    if (state.previous != null) state = state.copyWith(previous: null);
  }

  /// Kembalikan kad yang baru ditolak, dan lupakan penolakan itu.
  void undoReject() {
    final s = state, back = s.previous, before = _beforeReject;
    if (back == null || before == null || s.processing || s.accepted) return;
    final waiting = s.upNext;
    if (!s.noMore && waiting != null) _deck?.putBack(waiting);
    _taste.restore(before);
    _beforeReject = null;
    state = s.copyWith(
      place: back,
      upNext: s.noMore ? null : s.place,
      previous: null,
      noMore: false,
      rejectedPlaceIds: [
        for (final id in s.rejectedPlaceIds)
          if (id != back.placeId) id
      ],
    );
    _ref.read(currentSuggestionProvider.notifier).state = back;
  }

  /// Sebab bagi kad yang sudah dileret ke kiri: ganti kesan penolakan biasa.
  void explainReject(String reasonId) {
    final back = state.previous, before = _beforeReject, now = state.place;
    if (back == null || before == null) return;
    _taste.restore(before);
    _taste.reject(back, reasonId);
    if (now != null && !state.noMore) _taste.shown(now);
    state = state.copyWith(previous: null);
    _beforeReject = null;
    _logReject(state, back, reasonId);
  }

  Future<void> _rejectOwn(String reasonId) async {
    var s = state;
    final place = s.place!;
    if (_deck == null && _opening != null) {
      state = s.copyWith(processing: true);
      await _opening;
      if (!mounted || state.place?.placeId != place.placeId) return;
      s = state;
    }
    _beforeReject = _taste.reject(place, reasonId);
    if (reasonId != 'swipe') _logReject(s, place, reasonId);
    final next = s.upNext ?? _deck?.draw();
    final rejected = [...s.rejectedPlaceIds, place.placeId];
    if (next == null) {
      state = s.copyWith(
          processing: false,
          rejectedPlaceIds: rejected,
          previous: place,
          noMore: true);
      _ref.read(eventLoggerProvider).logNoMoreSuggestions(
          sessionId: s.sessionId, sourceMode: _mode(s));
      return;
    }
    _taste.shown(next);
    state = s.copyWith(
      place: next,
      upNext: _deck?.draw(),
      previous: place,
      processing: false,
      rejectedPlaceIds: rejected,
      shownPlaceIds: [...s.shownPlaceIds, next.placeId],
      rankPosition: (s.rankPosition ?? 1) + 1,
      noMore: false,
      rejectError: false,
    );
    if (reasonId == 'swipe') _logReject(s, place, reasonId);
    _ref.read(currentSuggestionProvider.notifier).state = next;
  }

  void _logReject(SuggestionActionState s, PlaceSummary place, String reason) =>
      _ref.read(eventLoggerProvider).logOwnShopRejected(
            placeId: place.placeId,
            placeNameSnapshot: place.name,
            reason: reason,
            origin: s.origin.name,
            sessionId: s.sessionId,
            sourceMode: _mode(s),
            resultSource: s.source,
          );

  static String _mode(SuggestionActionState s) => switch (s.origin) {
        SuggestionOrigin.spin => SourceMode.spin,
        SuggestionOrigin.preview => SourceMode.preview,
        SuggestionOrigin.sample => SourceMode.sample,
        SuggestionOrigin.nearby => SourceMode.manual,
      };

  Future<bool> _acceptOwn(SuggestionActionState s, PlaceSummary place) async {
    await _addLocalMeal(place, source: 'suggestion');
    _settle();
    _taste.ate(place);
    final logger = _ref.read(eventLoggerProvider);
    logger.logEvent(
      EventType.suggestionAccept,
      placeId: place.placeId,
      placeNameSnapshot: place.name,
      sessionId: s.sessionId,
      sourceScreen: SourceScreen.suggestion,
      sourceMode: _mode(s),
      resultSource: s.source,
      matchScore: place.matchScore.toDouble(),
    );
    logger.logMealLogged(
      source: 'suggestion',
      placeId: place.placeId,
      placeNameSnapshot: place.name,
      sourceMode: _mode(s),
      fromSuggestion: true,
    );
    return true;
  }

  // ---------- Titik masuk ----------

  /// Dari Spin: sesi pelayan sebenar (sessionId + suggestionId).
  void beginFromSpin(
    PlaceSummary place, {
    String? suggestionId,
    String? sessionId,
    String? source,
    List<PlaceSummary> alternatives = const [],
    String? mood,
    int? radiusMeters,
    String? contextHash,
    TasteDeck? deck,
  }) {
    final ctx = _ref.read(makanManaUserContextProvider);
    state = SuggestionActionState(
      swipe: _canSwipe(place),
      place: place,
      origin: SuggestionOrigin.spin,
      suggestionId: suggestionId,
      sessionId: sessionId,
      source: source ?? place.source,
      isSample: place.isSample,
      alternatives: alternatives,
      shownPlaceIds: [place.placeId],
      mood: mood ?? ctx.selectedMood,
      radiusMeters: radiusMeters ?? ctx.effectiveRadiusMeters,
      rankPosition: 1,
      candidateCount: alternatives.length + 1,
      contextHash: contextHash,
    );
    _ref.read(currentSuggestionProvider.notifier).state = place;
    _startDeck(place, deck);
  }

  /// Dari Home AI Pick (mode preview). Mungkin tiada suggestionId/sessionId.
  void beginFromPreview(
    PlaceSummary place, {
    List<PlaceSummary> alternatives = const [],
    String? source,
    String? sessionId,
    String? suggestionId,
    String? contextHash,
    bool isSample = false,
    String? mood,
    int? radiusMeters,
  }) {
    final ctx = _ref.read(makanManaUserContextProvider);
    final sample = isSample || place.isSample;
    state = SuggestionActionState(
      swipe: !sample && _canSwipe(place),
      place: place,
      origin: sample ? SuggestionOrigin.sample : SuggestionOrigin.preview,
      source: source ?? place.source,
      isSample: sample,
      alternatives: alternatives,
      sessionId: sessionId,
      suggestionId: suggestionId,
      contextHash: contextHash,
      shownPlaceIds: [place.placeId],
      mood: mood ?? ctx.selectedMood,
      radiusMeters: radiusMeters ?? ctx.effectiveRadiusMeters,
      rankPosition: 1,
      candidateCount: alternatives.length + 1,
    );
    _ref.read(currentSuggestionProvider.notifier).state = place;
    _startDeck(place, null);
  }

  /// Laluan generik (nearby / explore / meal plan) — tempat tunggal tanpa sesi.
  /// Digunakan juga oleh Suggestion Screen untuk menyegerak jika keadaan basi.
  void beginFromPlace(PlaceSummary place, {String? source}) {
    final ctx = _ref.read(makanManaUserContextProvider);
    state = SuggestionActionState(
      swipe: _canSwipe(place),
      place: place,
      origin: place.isSample ? SuggestionOrigin.sample : SuggestionOrigin.nearby,
      source: source ?? place.source,
      isSample: place.isSample,
      shownPlaceIds: [place.placeId],
      mood: ctx.selectedMood,
      radiusMeters: ctx.effectiveRadiusMeters,
      rankPosition: 1,
      candidateCount: 1,
    );
    _ref.read(currentSuggestionProvider.notifier).state = place;
    _startDeck(place, null);
  }

  // ---------- Accept ----------

  /// Terima cadangan. Pulangkan true jika berjaya diproses.
  /// Sample TIDAK boleh melalui laluan ini — gunakan [logSampleManually].
  Future<bool> accept() async {
    final s = state;
    final place = s.place;
    if (place == null || s.processing || s.accepted) return false;
    if (s.isSample) return false; // dikendali secara manual sahaja
    state = s.copyWith(processing: true);
    try {
        final ok = s.swipe ? await _acceptOwn(s, place) : await _ref.read(cloudSuggestionServiceProvider).submitFeedback(
              action: 'accept',
              suggestionId: s.suggestionId,
              placeId: place.placeId,
              sessionId: s.sessionId,
              place: place,
              source: s.source,
              mood: s.mood,
              radiusMeters: s.radiusMeters,
              matchScore: place.matchScore,
              negativeSignals: place.negativeSignals,
              metadata: {
                'sourceScreen': 'suggestion_screen',
                'origin': s.origin.name,
                if (s.rankPosition != null) 'rankPosition': s.rankPosition,
                if (s.candidateCount != null)
                  'candidateCount': s.candidateCount,
                'isSample': false,
              },
            );
        if (!ok) {
          state = s.copyWith(processing: false);
          return false;
        }
      state = state.copyWith(
        processing: false,
        accepted: true,
        acceptedPlaceId: place.placeId,
      );
      // Prompt 9: kemas kini Food Memory (throttled, fire-and-forget).
      if (!s.swipe) _ref.read(userBrainServiceProvider).recalculate();
      return true;
    } catch (e) {
      debugPrint('MakanMana: accept gagal: $e');
      state = state.copyWith(processing: false);
      return false;
    }
  }

  /// Sample/mock: log manual sahaja (BUKAN accept sebenar, tiada latihan AI,
  /// tiada status suggestion, tiada feed).
  Future<bool> logSampleManually() async {
    final s = state;
    final place = s.place;
    if (place == null || s.processing || s.accepted) return false;
    state = s.copyWith(processing: true);
    try {
      await _addLocalMeal(place, source: 'sample_manual_log');
      final logger = _ref.read(eventLoggerProvider);
      // Sample: log tindakan manual eksplisit + meal (ditanda isSample) —
      // BUKAN accept sebenar, tidak melatih AI Brain sebagai pilihan hidup.
      logger.logEvent(
        EventType.sampleManualLog,
        placeId: place.placeId,
        placeNameSnapshot: place.name,
        sourceScreen: SourceScreen.suggestion,
        sourceMode: SourceMode.sample,
        resultSource: s.source,
        isSample: true,
      );
      logger.logMealLogged(
        source: 'sample_manual_log',
        placeId: place.placeId,
        placeNameSnapshot: place.name,
        sourceMode: SourceMode.sample,
        fromSuggestion: true,
        isSample: true,
      );
      state = state.copyWith(
        processing: false,
        accepted: true,
        acceptedPlaceId: place.placeId,
      );
      return true;
    } catch (e) {
      debugPrint('MakanMana: sample manual log gagal: $e');
      state = state.copyWith(processing: false);
      return false;
    }
  }

  // ---------- Reject / Next ----------

  /// Tolak dengan [reasonId] kanonik (cth. too_far). Untuk sesi spin kohort:
  /// GUNA baris alternatif AUTHORITATIF pelayan (nextSuggestion). Selainnya:
  /// alternatif tempatan (offline-safe). TIDAK panggil getSuggestions semula.
  Future<void> rejectWithReason(String reasonId) async {
    final s = state;
    final place = s.place;
    if (place == null || s.processing || s.accepted || s.noMore) return;
    if (s.swipe) return _rejectOwn(reasonId);

    // Phase 2.2D — jejak runtime (debug sahaja) untuk bukti peranti sebenar:
    // dedah SAMA ADA laluan authoritative pelayan atau fallback tempatan diambil.
    debugPrint('MM-A2 reject: isSpin=${s.isSpin} '
        'contextHash=${s.contextHash == null ? "NULL" : "SET(${s.contextHash!.length})"} '
        'reason=$reasonId place=${place.placeId}');

    // Phase 2.2D — Reject/Next AUTHORITATIF (kohort): server consume alternatif
    // seterusnya (TIADA search/rank/provider). Guard double-tap; fallback tempatan
    // bila offline / bukan kohort / gagal. Klien TIDAK hantar array authoritative.
    if (!s.isSample && s.contextHash != null) {
      if (s.processing) return; // guard double-tap (advance sekali sahaja)
      state = s.copyWith(processing: true);
      final actionId =
          CloudSuggestionService.newRequestId();
      final res = await _ref.read(cloudSuggestionServiceProvider).nextSuggestion(
            action: 'reject',
            contextHash: s.contextHash!,
            actionId: actionId,
            sessionId: s.sessionId,
            suggestionId: s.suggestionId,
            placeId: place.placeId,
            reason: reasonId,
          );
      if (!mounted || state.place?.placeId != place.placeId || state.contextHash != s.contextHash) return;
      debugPrint('MM-A2 reject.server: actionId=$actionId '
          'responseSource=${res?['responseSource']} '
          'providerQueryCount=${res?['providerQueryCount']} '
          'rankingExecuted=${res?['rankingExecuted']} '
          'alternativesRemaining=${res?['alternativesRemaining']} '
          'poolExhausted=${res?['poolExhausted']} '
          'nextPlace=${(res?['nextPlace'] is Map) ? (res!['nextPlace'] as Map)['placeId'] : null}');
      final nextMap = res?['nextPlace'];
      final fictional = nextMap is Map &&
          isFictionalPlaceId(nextMap['placeId'] as String?);
      if (res != null &&
          res['actionAccepted'] == true &&
          nextMap is Map &&
          !fictional) {
        final next =
            PlaceSummary.fromMap(Map<String, dynamic>.from(nextMap));
        state = s.copyWith(
          place: next,
          processing: false,
          suggestionId: res['suggestionId'] as String?,
          rejectedPlaceIds: [...s.rejectedPlaceIds, place.placeId],
          shownPlaceIds: [...s.shownPlaceIds, next.placeId],
          accepted: false,
          noMore: false,
          rejectError: false,
        );
        _ref.read(currentSuggestionProvider.notifier).state = next;
        _ref.read(userBrainServiceProvider).recalculate();
        return;
      }
      if (res != null && (res['poolExhausted'] == true || fictional)) {
        state = s.copyWith(
          processing: false,
          rejectedPlaceIds: [...s.rejectedPlaceIds, place.placeId],
          noMore: true,
          rejectError: false,
        );
        return;
      }
      // SESI ALGORITHM 2: laluan authoritative gagal SEMENTARA (rangkaian/pelayan)
      // atau ditolak server (cth. legacy_local). JANGAN jatuh ke fallback tempatan /
      // dummy dalam sesi Algorithm 2 (locked E.8/E.9/F). Kekalkan kad semasa +
      // papar keadaan "cuba lagi" JUJUR; pengguna boleh Reject semula.
      debugPrint('MM-A2 reject: ALGO2 authoritative gagal — RETRY state '
          '(TIADA dummy/local fallback dalam sesi Algorithm 2). '
          'responseSource=${res?['responseSource']}');
      state = s.copyWith(processing: false, rejectError: true);
      return;
    }

    // Real legacy/manual cards cannot advance through a local shortlist.
    // Persist the reject and end this selection; a new request uses the server.
    if (!s.isSample) {
      state = s.copyWith(processing: true);
      final ok = await _ref.read(cloudSuggestionServiceProvider).submitFeedback(
        action: 'reject', suggestionId: s.suggestionId,
        placeId: place.placeId, reason: reasonId,
      );
      if (!mounted || state.place?.placeId != place.placeId) return;
      state = s.copyWith(processing: false, noMore: ok, rejectError: !ok,
        rejectedPlaceIds: ok ? [...s.rejectedPlaceIds, place.placeId] : s.rejectedPlaceIds);
      return;
    }

    // Preview / nearby / sample: hanya alternatif tempatan. Tiada kuota.
    final rejected = [...s.rejectedPlaceIds, place.placeId];
    final isPreview = s.origin == SuggestionOrigin.preview;
    if (!s.isSample) {
      // Skip ringan (bukan reject cadangan sebenar kerana tiada suggestionId).
      _ref.read(eventLoggerProvider).logEvent(
            EventType.suggestionSkipped,
            placeId: place.placeId,
            placeNameSnapshot: place.name,
            sessionId: s.sessionId,
            sourceScreen: SourceScreen.suggestion,
            sourceMode: isPreview ? SourceMode.preview : SourceMode.manual,
            resultSource: s.source,
            isPreview: isPreview,
            metadata: {
              'reason': reasonId,
              'origin': s.origin.name,
              'noSuggestionId': s.suggestionId == null,
            },
          );
    }
    final next = _nextLocalAlternative(rejected, s.shownPlaceIds);
    if (next == null) {
      state = s.copyWith(rejectedPlaceIds: rejected, noMore: true);
      _ref.read(eventLoggerProvider).logNoMoreSuggestions(
            sessionId: s.sessionId,
            sourceMode: s.isSample
                ? SourceMode.sample
                : (isPreview ? SourceMode.preview : SourceMode.manual),
          );
      return;
    }
    state = s.copyWith(
      place: next,
      rejectedPlaceIds: rejected,
      shownPlaceIds: [...s.shownPlaceIds, next.placeId],
      rankPosition: (s.rankPosition ?? 1) + 1,
      noMore: false,
      accepted: false,
    );
    _ref.read(currentSuggestionProvider.notifier).state = next;
  }

  PlaceSummary? _nextLocalAlternative(
      List<String> rejected, List<String> shown) {
    for (final p in state.alternatives) {
      if (!rejected.contains(p.placeId) && !shown.contains(p.placeId)) {
        return p;
      }
    }
    return null;
  }

  // ---------- Pembantu ----------

  Future<void> _addLocalMeal(PlaceSummary place,
      {required String source}) async {
    final now = DateTime.now();
    await _ref.read(mealRepositoryProvider).addMeal(
          _uid,
          Meal(
            placeId: place.placeId,
            placeNameSnapshot: place.name,
            cuisine: place.cuisine,
            emoji: place.emoji,
            timeSlot: TimeSlotUtils.forHour(now.hour),
            mealTime: now,
            source: source,
            // Sample tidak menyumbang skor padanan sebenar.
            matchScore: place.isSample ? null : place.matchScore,
            priceLevel: place.priceLevel,
            priceEstimate: place.priceEstimate,
          ),
        );
  }

}
