import 'package:cloud_firestore/cloud_firestore.dart';

import '../own_data/own_data_place.dart';
import 'saved_places.dart';

/// Owner-only private records under `users/{uid}/saved_outlets` and
/// `users/{uid}/saved_links`. Every write matches the shape enforced by
/// `firestore.rules`; a rejected write surfaces as an error, never as success.
class FirestoreSavedPlacesStore implements SavedPlacesStore {
  FirestoreSavedPlacesStore(
    this.db, {
    this.timeout = const Duration(seconds: 10),
  });

  final FirebaseFirestore db;
  final Duration timeout;
  static const listLimit = 200;

  CollectionReference<Map<String, dynamic>> _col(String uid, String name) {
    if (uid.isEmpty) throw StateError('not_signed_in');
    return db.collection('users').doc(uid).collection(name);
  }

  static Map<String, dynamic> _plain(Map<String, dynamic> data) =>
      data.map((k, v) => MapEntry(k, v is Timestamp ? v.toDate() : v));

  @override
  Stream<List<SavedOutlet>> outlets(String uid) => _col(uid, 'saved_outlets')
      .orderBy('savedAt', descending: true)
      .limit(listLimit)
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              if (SavedOutlet.fromRecord(d.id, _plain(d.data())) case final o?)
                o,
          ]);

  @override
  Stream<List<SavedLink>> links(String uid) => _col(uid, 'saved_links')
      .orderBy('savedAt', descending: true)
      .limit(listLimit)
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              if (SavedLink.fromRecord(d.id, _plain(d.data())) case final l?) l,
          ]);

  /// Create-if-absent in one transaction: a repeated or concurrent save of the
  /// same document ID returns [SaveOutcome.alreadySaved] and writes nothing.
  /// (The rules also deny updates, so an overwrite cannot happen either way.)
  Future<SaveOutcome> _createIfAbsent(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, Object> fields,
  ) =>
      db.runTransaction<SaveOutcome>((tx) async {
        final snap = await tx.get(ref);
        if (snap.exists) return SaveOutcome.alreadySaved;
        tx.set(ref, {...fields, 'savedAt': FieldValue.serverTimestamp()});
        return SaveOutcome.saved;
      }).timeout(timeout);

  @override
  Future<SaveOutcome> saveOutlet(String uid, OwnDataPlace place) {
    if (!isSaveableCanonicalId(place.canonicalId)) {
      throw ArgumentError('invalid_canonical_id');
    }
    return _createIfAbsent(
      _col(uid, 'saved_outlets').doc(place.canonicalId),
      SavedOutlet.fieldsFor(place),
    );
  }

  @override
  Future<void> removeOutlet(String uid, String canonicalId) {
    if (!isSaveableCanonicalId(canonicalId)) {
      throw ArgumentError('invalid_canonical_id');
    }
    return _col(uid, 'saved_outlets')
        .doc(canonicalId)
        .delete()
        .timeout(timeout);
  }

  @override
  Future<SaveOutcome> saveLink(String uid, String normalizedUrl) {
    if (PastedLink.normalize(normalizedUrl) != normalizedUrl) {
      throw ArgumentError('link_not_normalized');
    }
    return _createIfAbsent(
      _col(uid, 'saved_links').doc(PastedLink.idFor(normalizedUrl)),
      {
        'url': normalizedUrl,
        'host': PastedLink.hostOf(normalizedUrl),
        'status': SavedLinkStatus.linkSaved.wire,
      },
    );
  }

  DocumentReference<Map<String, dynamic>> _link(String uid, String linkId) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(linkId)) {
      throw ArgumentError('invalid_link_id');
    }
    return _col(uid, 'saved_links').doc(linkId);
  }

  @override
  Future<void> matchLink(String uid, String linkId, OwnDataPlace place) {
    if (!isSaveableCanonicalId(place.canonicalId)) {
      throw ArgumentError('invalid_canonical_id');
    }
    final snapshot = SavedOutlet.fieldsFor(place);
    return _link(uid, linkId).update({
      'status': SavedLinkStatus.matched.wire,
      'matchedCanonicalPlaceId': place.canonicalId,
      'matchedName': snapshot['name']!,
      'matchedBranch': snapshot['branch'] ?? FieldValue.delete(),
      'matchedAt': FieldValue.serverTimestamp(),
    }).timeout(timeout);
  }

  @override
  Future<void> unmatchLink(String uid, String linkId) =>
      _link(uid, linkId).update({
        'status': SavedLinkStatus.linkSaved.wire,
        'matchedCanonicalPlaceId': FieldValue.delete(),
        'matchedName': FieldValue.delete(),
        'matchedBranch': FieldValue.delete(),
        'matchedAt': FieldValue.delete(),
      }).timeout(timeout);

  @override
  Future<void> removeLink(String uid, String linkId) =>
      _link(uid, linkId).delete().timeout(timeout);
}
