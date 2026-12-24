import 'package:cloud_firestore/cloud_firestore.dart';

import 'saved_places.dart';

/// "Pernah pergi": rekod peribadi di `users/{uid}/visited_outlets`, berasingan
/// daripada simpanan supaya simpanan asal tidak pernah diubah.
abstract interface class VisitedPlacesStore {
  Stream<Set<String>> visited(String uid);
  Future<void> setVisited(String uid, SavedOutlet outlet, bool visited);
}

class FirestoreVisitedPlacesStore implements VisitedPlacesStore {
  FirestoreVisitedPlacesStore(
    this.db, {
    this.timeout = const Duration(seconds: 10),
  });

  final FirebaseFirestore db;
  final Duration timeout;

  CollectionReference<Map<String, dynamic>> _col(String uid) {
    if (uid.isEmpty) throw StateError('not_signed_in');
    return db.collection('users').doc(uid).collection('visited_outlets');
  }

  @override
  Stream<Set<String>> visited(String uid) => _col(uid)
      .limit(500)
      .snapshots()
      .map((s) => {for (final d in s.docs) d.id});

  @override
  Future<void> setVisited(String uid, SavedOutlet outlet, bool visited) {
    if (!isSaveableCanonicalId(outlet.canonicalId)) {
      throw ArgumentError('invalid_canonical_id');
    }
    final ref = _col(uid).doc(outlet.canonicalId);
    if (!visited) return ref.delete().timeout(timeout);
    return db.runTransaction((tx) async {
      if ((await tx.get(ref)).exists) return;
      tx.set(ref, {
        'canonicalPlaceId': outlet.canonicalId,
        'name': outlet.name,
        if (outlet.branch != null) 'branch': outlet.branch,
        'visitedAt': FieldValue.serverTimestamp(),
      });
    }).timeout(timeout);
  }
}
