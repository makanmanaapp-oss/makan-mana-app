import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/providers/location_context_provider.dart';
import 'package:makan_mana/core/services/cloud_suggestion_service.dart';
import 'package:makan_mana/core/services/user_brain_service.dart';
import 'package:makan_mana/models/place_summary.dart';

const _context = 'aaaaaaaaaaaaaaaaaaaaaaaa';

PlaceSummary _place(String id, {String? source}) => PlaceSummary(
  placeId: id,
  name: 'Fixture $id',
  cuisine: 'cafe',
  emoji: '🍽️',
  rating: 4,
  userRatingCount: 10,
  priceLevel: 2,
  distanceKm: 1,
  isOpen: true,
  address: 'Fixture address',
  matchScore: 70,
  matchReasonKeys: const [],
  source: source,
);

class _Server extends CloudSuggestionService {
  _Server() : super(firebaseReady: false);

  final next = Completer<Map<String, dynamic>?>();
  final feedback = Completer<bool>();
  int nextCalls = 0;
  int feedbackCalls = 0;
  String? rejectedPlace;
  String? rejectedReason;

  @override
  Future<CloudSpinResult?> getSuggestions({
    required Map<String, dynamic> payload,
    String mode = 'spin',
    String? requestId,
  }) async => CloudSpinResult(
    paywallRequired: false,
    place: _place('first'),
    sessionId: _context,
    suggestionId: 'initial-suggestion',
    contextHash: _context,
    candidates: [_place('local-trap')],
    source: 'makanmana_pool',
  );

  @override
  Future<Map<String, dynamic>?> nextSuggestion({
    required String action,
    required String contextHash,
    required String actionId,
    String? sessionId,
    String? suggestionId,
    String? placeId,
    String? reason,
  }) {
    nextCalls++;
    rejectedPlace = placeId;
    rejectedReason = reason;
    return next.future;
  }

  @override
  Future<bool> submitFeedback({
    required String action,
    String? eventId,
    String? suggestionId,
    String? placeId,
    String? sessionId,
    String? reason,
    PlaceSummary? place,
    String? source,
    String? mood,
    int? radiusMeters,
    int? matchScore,
    List<String>? negativeSignals,
    Map<String, dynamic>? metadata,
  }) {
    feedbackCalls++;
    rejectedPlace = placeId;
    rejectedReason = reason;
    return feedback.future;
  }
}

class _Brain extends UserBrainService {
  _Brain() : super(firebaseReady: false);
  int calls = 0;
  @override
  Future<bool> recalculate({bool force = false}) async {
    calls++;
    return true;
  }
}

Map<String, dynamic> _accepted(String id) => {
  'actionAccepted': true,
  'nextPlace': {'placeId': id, 'name': 'Server $id'},
  'suggestionId': 'server-suggestion',
};

void main() {
  late ProviderContainer container;
  late _Server server;
  late _Brain brain;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    server = _Server();
    brain = _Brain();
    container = ProviderContainer(
      overrides: [
        firebaseReadyProvider.overrideWithValue(false),
        sharedPreferencesProvider.overrideWithValue(prefs),
        cloudSuggestionServiceProvider.overrideWithValue(server),
        userBrainServiceProvider.overrideWithValue(brain),
        locationContextProvider.overrideWith(
          (ref) async => const LocationRequestContext(
            lat: 4.6,
            lng: 101.1,
            radiusMeters: 3000,
          ),
        ),
      ],
    );
  });
  tearDown(() => container.dispose());

  void begin() => container
      .read(suggestionActionControllerProvider.notifier)
      .beginFromPreview(
        _place('first'),
        sessionId: _context,
        suggestionId: 'initial-suggestion',
        contextHash: _context,
        alternatives: [_place('local-trap')],
      );

  test(
    'Home reject waits for server and double tap issues one request',
    () async {
      begin();
      final controller = container.read(
        suggestionActionControllerProvider.notifier,
      );
      final pending = controller.rejectWithReason('too_far');
      await controller.rejectWithReason('too_far');
      expect(server.nextCalls, 1);
      expect(brain.calls, 0);
      expect(container.read(currentSuggestionProvider)?.placeId, 'first');
      expect(
        container.read(suggestionActionControllerProvider).processing,
        isTrue,
      );

      server.next.complete(_accepted('server-choice'));
      await pending;
      expect(server.rejectedPlace, 'first');
      expect(server.rejectedReason, 'too_far');
      expect(
        container.read(currentSuggestionProvider)?.placeId,
        'server-choice',
      );
      expect(
        container.read(suggestionActionControllerProvider).suggestionId,
        'server-suggestion',
      );
      expect(brain.calls, 1);
      expect(server.feedbackCalls, 0);
    },
  );

  test(
    'network failure preserves current card and never uses local fallback',
    () async {
      begin();
      server.next.complete(null);
      await container
          .read(suggestionActionControllerProvider.notifier)
          .rejectWithReason('not_mood');
      final state = container.read(suggestionActionControllerProvider);
      expect(state.place?.placeId, 'first');
      expect(state.rejectError, isTrue);
      expect(state.processing, isFalse);
      expect(state.noMore, isFalse);
      expect(container.read(currentSuggestionProvider)?.placeId, 'first');
      expect(brain.calls, 0);
    },
  );

  test(
    'exhausted server pool ends selection despite a local alternative',
    () async {
      begin();
      server.next.complete({'actionAccepted': true, 'poolExhausted': true});
      await container
          .read(suggestionActionControllerProvider.notifier)
          .rejectWithReason('not_mood');
      final state = container.read(suggestionActionControllerProvider);
      expect(state.noMore, isTrue);
      expect(state.place?.placeId, isNot('local-trap'));
      expect(state.rejectedPlaceIds, ['first']);
    },
  );

  test(
    'a fictional response cannot become the current recommendation',
    () async {
      begin();
      server.next.complete(_accepted('dummy_legacy'));
      await container
          .read(suggestionActionControllerProvider.notifier)
          .rejectWithReason('not_mood');
      expect(container.read(suggestionActionControllerProvider).noMore, isTrue);
      expect(container.read(currentSuggestionProvider)?.placeId, 'first');
    },
  );

  test('late acknowledgement cannot replace a newer card', () async {
    begin();
    final controller = container.read(
      suggestionActionControllerProvider.notifier,
    );
    final pending = controller.rejectWithReason('not_mood');
    controller.beginFromSpin(_place('new-card'), contextHash: 'b' * 24);
    server.next.complete(_accepted('stale-server-card'));
    await pending;
    expect(container.read(currentSuggestionProvider)?.placeId, 'new-card');
    expect(
      container.read(suggestionActionControllerProvider).place?.placeId,
      'new-card',
    );
    expect(brain.calls, 0);
  });

  test(
    'a real legacy card persists reject before ending its selection',
    () async {
      container
          .read(suggestionActionControllerProvider.notifier)
          .beginFromPreview(
            _place('legacy'),
            alternatives: [_place('local-trap')],
          );
      final pending = container
          .read(suggestionActionControllerProvider.notifier)
          .rejectWithReason('too_expensive');
      expect(server.feedbackCalls, 1);
      expect(
        container.read(suggestionActionControllerProvider).processing,
        isTrue,
      );
      server.feedback.complete(true);
      await pending;
      expect(server.nextCalls, 0);
      expect(server.rejectedPlace, 'legacy');
      expect(container.read(suggestionActionControllerProvider).noMore, isTrue);
      expect(
        container.read(suggestionActionControllerProvider).place?.placeId,
        'legacy',
      );
    },
  );

  test('failed legacy feedback keeps the card retryable', () async {
    container
        .read(suggestionActionControllerProvider.notifier)
        .beginFromPlace(_place('legacy'));
    server.feedback.complete(false);
    await container
        .read(suggestionActionControllerProvider.notifier)
        .rejectWithReason('not_mood');
    expect(
      container.read(suggestionActionControllerProvider).rejectError,
      isTrue,
    );
    expect(container.read(suggestionActionControllerProvider).noMore, isFalse);
    expect(container.read(currentSuggestionProvider)?.placeId, 'legacy');
  });

  test('legacy Spin entry point also waits for authoritative Next', () async {
    final spin = container.read(spinControllerProvider);
    final result = await spin.spin();
    expect(result.place?.placeId, 'first');
    final pending = spin.reject(result.place!, 'too_far');
    await spin.reject(result.place!, 'too_far');
    expect(server.nextCalls, 1);
    expect(container.read(currentSuggestionProvider)?.placeId, 'first');
    server.next.complete(_accepted('server-spin-choice'));
    expect((await pending)?.placeId, 'server-spin-choice');
    expect(
      container.read(currentSuggestionProvider)?.placeId,
      'server-spin-choice',
    );
    expect(spin.currentSuggestionId, 'server-suggestion');
  });

  test(
    'legacy Spin network failure does not clear or advance current card',
    () async {
      final spin = container.read(spinControllerProvider);
      final result = await spin.spin();
      server.next.complete(null);
      expect(await spin.reject(result.place!, 'not_mood'), isNull);
      expect(container.read(currentSuggestionProvider)?.placeId, 'first');
    },
  );

  test(
    'explicit sample alternatives remain local and do not train live memory',
    () async {
      container
          .read(suggestionActionControllerProvider.notifier)
          .beginFromPreview(
            _place('qa_synthetic_1', source: 'qa_synthetic'),
            isSample: true,
            alternatives: [_place('qa_synthetic_2', source: 'qa_synthetic')],
          );
      await container
          .read(suggestionActionControllerProvider.notifier)
          .rejectWithReason('not_mood');
      expect(
        container.read(currentSuggestionProvider)?.placeId,
        'qa_synthetic_2',
      );
      expect(server.nextCalls, 0);
      expect(server.feedbackCalls, 0);
      expect(brain.calls, 0);
    },
  );
}
