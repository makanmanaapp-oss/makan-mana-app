import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/own_data/own_data_place.dart';
import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../../core/saved_places/firestore_saved_places_store.dart';
import '../../core/saved_places/own_my_shops.dart';
import '../../core/saved_places/saved_places.dart';
import '../../core/saved_places/visited_places.dart';
import '../badges/badge_nudges.dart';
import '../explore/own_data/own_data_map_providers.dart';

/// Saved shops, visits, links and vouches in our own Supabase. Null while own
/// data is off, or before the sign-in that proves whose records they are.
final ownMyShopsProvider = Provider<OwnMyShops?>((ref) {
  final settings = ref.watch(ownDataSettingsProvider);
  if (!settings.enabled ||
      !settings.configured ||
      !ref.watch(firebaseReadyProvider)) {
    return null;
  }
  final client = http.Client();
  final shops = OwnMyShops(settings, client, ref.watch(ownDataIdTokenProvider));
  ref.onDispose(() {
    shops.dispose();
    client.close();
  });
  return shops;
});

/// Null until Firebase is ready: no private record is read or written before.
final savedPlacesStoreProvider = Provider<SavedPlacesStore?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  if (ref.watch(ownMyShopsProvider) case final own?) return own;
  return FirestoreSavedPlacesStore(FirebaseFirestore.instance);
});

/// Every stream watches the current UID, so an account switch rebuilds it and
/// the previous account's records are never shown to the next one.
final savedOutletsProvider =
    StreamProvider.autoDispose<List<SavedOutlet>>((ref) {
  final uid = ref.watch(currentUidProvider),
      store = ref.watch(savedPlacesStoreProvider);
  if (uid.isEmpty || store == null) return Stream.value(const []);
  return store.outlets(uid);
});

final savedLinksProvider = StreamProvider.autoDispose<List<SavedLink>>((ref) {
  final uid = ref.watch(currentUidProvider),
      store = ref.watch(savedPlacesStoreProvider);
  if (uid.isEmpty || store == null) return Stream.value(const []);
  return store.links(uid);
});

final visitedPlacesStoreProvider = Provider<VisitedPlacesStore?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  if (ref.watch(ownMyShopsProvider) case final own?) return own;
  return FirestoreVisitedPlacesStore(FirebaseFirestore.instance);
});

/// Canonical IDs the account marked "been there". Null while unavailable.
final visitedOutletsProvider = StreamProvider.autoDispose<Set<String>>((ref) {
  final uid = ref.watch(currentUidProvider),
      store = ref.watch(visitedPlacesStoreProvider);
  if (uid.isEmpty || store == null) return Stream.value(const {});
  return store.visited(uid);
});

/// Live public projection of a saved outlet. `null` = no longer published.
final savedOutletDetailProvider =
    FutureProvider.autoDispose.family<OwnDataPlace?, String>((ref, id) {
  ref.watch(currentUidProvider);
  return ref.watch(ownDataRepositoryProvider).detail(id);
});

enum SavedPlacesFailure { notSignedIn, withdrawn, invalidLink, failed }

class SavedPlacesError implements Exception {
  const SavedPlacesError(this.failure);
  final SavedPlacesFailure failure;
}

/// Write actions for the signed-in account. They resolve the UID at call time
/// and report failures as [SavedPlacesError] for honest UI messages.
class SavedPlacesActions {
  SavedPlacesActions(this.ref);
  final Ref ref;

  (String, SavedPlacesStore) _target() {
    final uid = ref.read(currentUidProvider),
        store = ref.read(savedPlacesStoreProvider);
    if (uid.isEmpty || store == null) {
      throw const SavedPlacesError(SavedPlacesFailure.notSignedIn);
    }
    return (uid, store);
  }

  Future<T> _run<T>(Future<T> Function(String, SavedPlacesStore) write) async {
    final (uid, store) = _target();
    try {
      return await write(uid, store);
    } on SavedPlacesError {
      rethrow;
    } on ShopException catch (e) {
      throw SavedPlacesError(switch (e.problem) {
        ShopProblem.signIn => SavedPlacesFailure.notSignedIn,
        ShopProblem.unavailable => SavedPlacesFailure.withdrawn,
        _ => SavedPlacesFailure.failed,
      });
    } catch (_) {
      throw const SavedPlacesError(SavedPlacesFailure.failed);
    }
  }

  Future<SaveOutcome> saveOutlet(OwnDataPlace place) =>
      _run((uid, store) => store.saveOutlet(uid, place));

  Future<void> removeOutlet(String canonicalId) =>
      _run((uid, store) => store.removeOutlet(uid, canonicalId));

  Future<void> setVisited(SavedOutlet outlet, {required bool visited}) =>
      _run((uid, _) async {
        final store = ref.read(visitedPlacesStoreProvider);
        if (store == null) {
          throw const SavedPlacesError(SavedPlacesFailure.notSignedIn);
        }
        await store.setVisited(uid, outlet, visited);
        ref.read(badgeNudgesProvider).add(const {
          BadgeSource.own,
          BadgeSource.posts,
        });
      });

  Future<SaveOutcome> saveLink(String pasted) {
    final normalized = PastedLink.normalize(pasted);
    if (normalized == null) {
      throw const SavedPlacesError(SavedPlacesFailure.invalidLink);
    }
    return _run((uid, store) => store.saveLink(uid, normalized));
  }

  /// Re-reads the outlet through the public detail RPC immediately before the
  /// write, so an outlet withdrawn since it was listed is never matched.
  Future<void> matchLink(String linkId, String canonicalId) async {
    _target();
    final OwnDataPlace? current;
    // Hold the auto-disposed repository (and its HTTP client) open for the
    // whole request instead of a bare read that may close it mid-flight.
    final repo = ref.listen(ownDataRepositoryProvider, (_, __) {});
    try {
      current = await repo.read().detail(canonicalId);
    } catch (_) {
      throw const SavedPlacesError(SavedPlacesFailure.failed);
    } finally {
      repo.close();
    }
    if (current == null) {
      throw const SavedPlacesError(SavedPlacesFailure.withdrawn);
    }
    await _run((uid, store) => store.matchLink(uid, linkId, current!));
  }

  Future<void> unmatchLink(String linkId) =>
      _run((uid, store) => store.unmatchLink(uid, linkId));

  Future<void> removeLink(String linkId) =>
      _run((uid, store) => store.removeLink(uid, linkId));
}

final savedPlacesActionsProvider =
    Provider<SavedPlacesActions>((ref) => SavedPlacesActions(ref));
