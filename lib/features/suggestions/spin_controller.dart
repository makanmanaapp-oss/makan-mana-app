import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/providers/location_context_provider.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/utils/time_slot_utils.dart';
import '../../models/daily_usage.dart';
import '../../models/event_log.dart';
import '../../models/meal.dart';
import '../../models/place_summary.dart';
import '../../repositories/usage_repository.dart';
import 'suggestion_action_controller.dart';
import 'taste_engine.dart';

/// Hasil satu percubaan spin.
class SpinOutcome {
  /// Kedai sendiri: tiada kad, dengan sebab yang tepat.
  const SpinOutcome.none(TasteProblem this.problem)
      : blocked = false,
        place = null,
        emptyArea = problem == TasteProblem.empty,
        unavailable = problem != TasteProblem.empty;

  const SpinOutcome.blocked()
      : blocked = true,
        problem = null,
        place = null,
        emptyArea = false,
        unavailable = false;

  const SpinOutcome.success(this.place)
      : blocked = false,
        problem = null,
        emptyArea = false,
        unavailable = false;

  /// WAVE 4A — kawasan ini benar-benar tiada restoran yang ngam.
  const SpinOutcome.emptyArea()
      : blocked = false,
        problem = null,
        place = null,
        emptyArea = true,
        unavailable = false;

  /// WAVE 4A — perkhidmatan cadangan tidak dapat dilayan. Dahulu laluan ini
  /// memutar sepuluh restoran REKAAN dan merekodkannya sebagai cadangan.
  const SpinOutcome.unavailable()
      : blocked = false,
        problem = null,
        place = null,
        emptyArea = false,
        unavailable = true;

  final bool blocked;
  final TasteProblem? problem;
  final PlaceSummary? place;
  final bool emptyArea;
  final bool unavailable;

  bool get hasNoSuggestion => emptyArea || unavailable;
}

/// Orkestrasi spin Milestone 2 (client-side, data dummy):
/// had harian -> sesi -> calon -> rekod suggestion -> events.
/// Milestone 3 akan pindahkan logik ini ke Cloud Function getSuggestions.
class SpinController {
  SpinController(this._ref);

  final Ref _ref;

  String? _sessionId;
  final List<String> _shownPlaceIds = [];
  String? _currentSuggestionId;

  /// true jika sesi semasa diuruskan oleh Cloud Function (Milestone 3).
  bool _remoteSession = false;

  /// Calon dari pelayan (tempat sebenar) untuk reject-chain.
  List<PlaceSummary> _remoteCandidates = [];

  /// Phase 2.2D — contextHash opaque (kohort) untuk Reject/Next authoritative.
  String? _contextHash;
  String? get contextHash => _contextHash;

  /// Getter awam untuk SuggestionActionController (Prompt 7): baca id sesi
  /// spin semasa supaya skrin cadangan boleh kekalkan sessionId/suggestionId.
  String? get sessionId => _sessionId;
  String? get currentSuggestionId => _currentSuggestionId;
  bool get isRemoteSession => _remoteSession;
  List<PlaceSummary> get remoteCandidates =>
      List<PlaceSummary>.unmodifiable(_remoteCandidates);

  /// Susunan kad bagi spin terakhir (kedai sendiri sahaja).
  TasteDeck? get deck => _deck;
  TasteDeck? _deck;

  String get _uid =>
      _ref.read(authRepositoryProvider).currentUser?.uid ?? '';
  String get _plan => _ref.read(userPlanProvider).valueOrNull ?? 'free';
  String get _language =>
      _ref.read(languageProvider).languageCode;

  EventLog _event(
    String type, {
    PlaceSummary? place,
    String? mood,
    Map<String, dynamic> metadata = const {},
  }) =>
      EventLog(
        userId: _uid,
        eventType: type,
        timeSlot: TimeSlotUtils.now(),
        languageCode: _language,
        plan: _plan,
        placeId: place?.placeId,
        suggestionId: _currentSuggestionId,
        sessionId: _sessionId,
        mood: mood,
        metadata: metadata,
      );

  Future<void> logAppEvent(String type) =>
      _ref.read(eventRepositoryProvider).log(_event(type));

  Future<void> _before = Future<void>.value();

  /// Satu spin pada satu masa: yang ditinggalkan semasa berputar selesai dahulu,
  /// supaya sesinya tidak menimpa sesi yang baharu.
  Future<SpinOutcome> spin({String? mood}) {
    final run = _before.then((_) => _spin(mood: mood));
    _before = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  /// Cuba spin. Pulangkan blocked jika had percuma habis.
  /// Cuba Cloud Function dahulu (pelayan = penguat kuasa sebenar);
  /// fallback ke logik tempatan jika Functions belum sedia.
  Future<SpinOutcome> _spin({String? mood}) async {
    _deck = null;
    if (_ref.read(ownTasteProvider)) return _spinOwn(mood);
    // LOCATION CONSISTENCY HOTFIX — lokasi dari konteks AUTHORITATIF yang SAMA
    // dengan Home & Explore (provider menyelesaikan GPS + kemas kini Core Spine).
    // Menggantikan getPosition langsung supaya Spin, Home & Explore konsisten.
    final loc = await _ref.read(locationContextProvider.future);
    // Prompt 6: payload PENUH dari MakanManaUserContext (mood, radius,
    // budget, diet, allergy, cuisine, food memory) — sama seperti Home.
    // buildSuggestionRequestBase sudah mengandungi lat/lng/radius dari konteks
    // (dikemas kini oleh locationContextProvider), jadi konsisten dengan Home.
    final payload = _ref
        .read(makanManaUserContextProvider)
        .buildSuggestionRequestBase();
    payload['languageCode'] = _language;
    if (mood != null) payload['selectedMood'] = mood;
    if (loc.hasLocation) {
      payload['lat'] = loc.lat;
      payload['lng'] = loc.lng;
    }
    // Tanpa sebarang nilai lokasi: log peranti boleh dibaca pihak lain.
    debugPrint('MM-LOC spin: radiusM=${loc.radiusMeters} src=${loc.source}');
    final remote = await _ref
        .read(cloudSuggestionServiceProvider)
        .getSuggestions(payload: payload, mode: 'spin');
    if (remote != null) {
      if (remote.paywallRequired) return const SpinOutcome.blocked();
      // WAVE 4A — pelayan menjawab dengan JUJUR: tiada hasil, atau pembekal
      // tidak tersedia. Klien TIDAK menggantikannya dengan restoran rekaan.
      if (remote.hasNoSuggestion) {
        _remoteSession = false;
        _remoteCandidates = const [];
        return remote.isEmptyArea
            ? const SpinOutcome.emptyArea()
            : const SpinOutcome.unavailable();
      }
      _remoteSession = true;
      _sessionId = remote.sessionId;
      _currentSuggestionId = remote.suggestionId;
      _remoteCandidates = remote.candidates;
      _contextHash = remote.contextHash;
      // Phase 2.2D — jejak: sahkan contextHash authoritative diterima dari server.
      debugPrint('MM-A2 spin.remote: contextHash='
          '${remote.contextHash == null ? "NULL" : "SET(${remote.contextHash!.length})"} '
          'candidates=${remote.candidates.length} source=${remote.source}');
      _shownPlaceIds
        ..clear()
        ..add(remote.place!.placeId);
      _ref.read(currentSuggestionProvider.notifier).state = remote.place;
      return SpinOutcome.success(remote.place);
    }

    // ---- WAVE 4A: Functions tidak tersedia ----
    // Dahulu: spin tempatan atas sepuluh restoran REKAAN, direkod sebagai
    // cadangan sebenar dan boleh dibuka dalam peta. Kini kegagalan
    // dilaporkan dengan jujur: tiada kuota digunakan, tiada rekod dicipta.
    _remoteSession = false;
    _remoteCandidates = const [];
    final events = _ref.read(eventRepositoryProvider);
    await events.log(_event('spin_started', mood: mood));
    return const SpinOutcome.unavailable();
  }

  /// Spin daripada kedai sendiri. Had harian hanya digunakan apabila ada kad
  /// untuk ditunjuk; meleret dalam satu susunan tidak menggunakannya.
  Future<SpinOutcome> _spinOwn(String? mood) async {
    _remoteSession = false;
    _remoteCandidates = const [];
    _contextHash = null;
    _currentSuggestionId = null;
    final usage = _ref.read(usageRepositoryProvider);
    try {
      // Serentak: `_dailyUsage` tidak pernah gagal, jadi selamat ditunggu lepas.
      final usedToday = _dailyUsage(usage);
      final deck = await _ref
          .read(tasteEngineProvider)
          .open(cards: TasteEngine.spinCards, mood: mood, fresh: true);
      final used = await usedToday;
      if (used.spinLimit >= 0 && used.spinUsed >= used.spinLimit) {
        return const SpinOutcome.blocked();
      }
      final place = deck.draw();
      if (place == null) return const SpinOutcome.none(TasteProblem.allSeen);
      _deck = deck;
      _sessionId = 'own_${DateTime.now().millisecondsSinceEpoch}';
      _ref.read(currentSuggestionProvider.notifier).state = place;
      await usage.incrementSpin(_uid, _plan);
      unawaited(_ref
          .read(eventRepositoryProvider)
          .log(_event('suggestion_shown', place: place, mood: mood)));
      return SpinOutcome.success(place);
    } on TasteUnavailable catch (e) {
      return SpinOutcome.none(e.problem);
    } catch (e) {
      // Dialog pusingan menunggu jawapan ini; ia tidak boleh tergantung.
      debugPrint('MakanMana: spin gagal: $e');
      return const SpinOutcome.none(TasteProblem.unavailable);
    }
  }

  Future<DailyUsage> _dailyUsage(UsageRepository usage) async {
    try {
      return await usage.getToday(_uid, _plan);
    } catch (_) {
      return usage.today(_uid, _plan);
    }
  }

  /// Terima cadangan: rekod meal + kemas kini status + event.
  Future<void> accept(PlaceSummary place) async {
    if (_remoteSession) {
      // Pelayan uruskan meal + status + event dalam satu panggilan.
      final ok = await _ref.read(cloudSuggestionServiceProvider).submitFeedback(
            action: 'accept',
            suggestionId: _currentSuggestionId,
            placeId: place.placeId,
            sessionId: _sessionId,
            place: place,
          );
      if (ok) {
        _sessionId = null;
        return;
      }
      // Jatuh ke laluan tempatan jika pelayan tidak sampai.
    }
    final now = DateTime.now();
    await _ref.read(suggestionRepositoryProvider).updateStatus(
          _uid,
          _currentSuggestionId ?? '',
          status: 'accepted',
        );
    await _ref.read(mealRepositoryProvider).addMeal(
          _uid,
          Meal(
            placeId: place.placeId,
            placeNameSnapshot: place.name,
            cuisine: place.cuisine,
            emoji: place.emoji,
            timeSlot: TimeSlotUtils.forHour(now.hour),
            mealTime: now,
            matchScore: place.matchScore,
            priceLevel: place.priceLevel,
            priceEstimate: place.priceEstimate,
          ),
        );
    await _ref.read(eventRepositoryProvider).log(
          _event('suggestion_accept', place: place),
        );
    _ref.read(eventLoggerProvider).logMealLogged(
          source: 'suggestion',
          placeId: place.placeId,
          placeNameSnapshot: place.name,
          sourceMode: 'spin',
          fromSuggestion: true,
        );
    await _updateSession(finalAction: 'accept', acceptedPlaceId: place.placeId);
    _sessionId = null; // sesi tamat
  }

  /// Tolak dengan sebab. Laluannya sama dengan skrin cadangan
  /// ([SuggestionActionController]): kad semasa kekal sehingga ada jawapan, dan
  /// ketukan berganda tidak meminta dua kad. Null bila tiada kad seterusnya.
  Future<PlaceSummary?> reject(PlaceSummary place, String reasonKey) async {
    final action = _ref.read(suggestionActionControllerProvider.notifier);
    final showing = _ref.read(suggestionActionControllerProvider).place;
    if (showing?.placeId != place.placeId) {
      action.beginFromSpin(
        place,
        suggestionId: _currentSuggestionId,
        sessionId: _sessionId,
        contextHash: _contextHash,
        deck: _deck,
      );
    }
    await action.rejectWithReason(reasonKey);
    final now = _ref.read(suggestionActionControllerProvider);
    if (now.place == null || now.place!.placeId == place.placeId) return null;
    _currentSuggestionId = now.suggestionId;
    return now.place;
  }

  Future<void> _updateSession({
    String? finalAction,
    String? acceptedPlaceId,
  }) async {
    if (_sessionId == null) return;
    await _ref.read(suggestionRepositoryProvider).upsertSession(_sessionId!, {
      'userId': _uid,
      'shownPlaceIds': _shownPlaceIds,
      if (acceptedPlaceId != null) 'acceptedPlaceId': acceptedPlaceId,
      if (finalAction != null) 'finalAction': finalAction,
      'timeSlot': TimeSlotUtils.now(),
    });
  }
}
