/// Front Page Redesign 1 — providers Notification Center (berskop UID).
///
/// KESELAMATAN AKAUN: setiap provider `watch(currentUidProvider)`. Bila UID
/// bertukar (tukar akaun) atau log keluar, provider di-rebuild → senarai lama
/// & kiraan belum-baca lama DIBUANG, listener lama berhenti, listener baharu
/// bermula. Tiada data akaun terdahulu bocor. Kiraan belum-baca SENTIASA dari
/// dokumen sebenar (tiada kiraan palsu).
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../social/own/own_threads.dart';
import '../social/social_providers.dart' show ownThreadsProvider;
import 'notification_model.dart';

/// Strim notifikasi pengguna semasa (users/{uid}/notifications, terbaru dulu).
/// WAVE 3 GATE 3G — keadaan kitaran hayat notifikasi yang DITULIS oleh klien.
///
/// Rules hanya menerima `status == 'read'` apabila medan itu disentuh, dan
/// hanya membenarkan set medan `['isRead','readAt','openedAt','status']`.
/// Klien lama menulis `isRead`+`readAt` SAHAJA, jadi bagi dokumen yang
/// tersimpan `status: 'unread'` hasil gabungan kekal 'unread' dan rules
/// MENOLAK tulisan itu — tanda-baca gagal senyap di produksi. Menulis status
/// sebenar di sini menjadikan permintaan itu jujur dan diterima.
const kNotificationStatusRead = 'read';

/// Kosong bila belum log masuk / Firebase belum sedia (fail-safe).
final notificationsStreamProvider =
    StreamProvider.autoDispose<List<MakanNotification>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const <MakanNotification>[]);
  }
  final q = FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .collection('notifications')
      .orderBy('createdAt', descending: true)
      .limit(30);
  final old = q.snapshots().map((snap) {
    final now = DateTime.now();
    final out = <MakanNotification>[];
    for (final d in snap.docs) {
      final n = MakanNotification.fromMap(d.id, d.data());
      // Sembunyi notifikasi luput (tidak dipapar, tidak dikira).
      if (n.expiresAt != null && n.expiresAt!.isBefore(now)) continue;
      // PROMPT 4A: rekod push-sahaja (In-App OFF) TIDAK dipapar & TIDAK dikira
      // dalam badge belum-baca; ia wujud hanya untuk resolusi ketuk push.
      if (!n.inAppVisible) continue;
      out.add(n);
    }
    return out;
  });
  final own = ref.watch(ownThreadsProvider);
  return own == null ? old : withThreadNotices(old, own.notices());
});

/// ID pemberitahuan yang datang daripada Threads sendiri.
const kThreadNoticePrefix = 'threads:';

/// Pemberitahuan Threads bersama pemberitahuan lain, yang terbaru dahulu. Satu
/// sumber yang tidak menjawab tidak menyembunyikan yang satu lagi.
Stream<List<MakanNotification>> withThreadNotices(
  Stream<List<MakanNotification>> others,
  Stream<List<ThreadNotice>> threads,
) =>
    Stream.multi((out) {
      List<MakanNotification>? other, mine;
      final failed = <Object>[];
      // Siaran yang dibawa dari Firebase membawa suka dan komennya sekali:
      // peristiwa yang sama hanya ditunjuk sekali.
      (String, String?, String?) about(MakanNotification n) =>
          (n.type.name, n.actorUid, n.entityId);
      void emit() {
        if (other == null && mine == null) {
          if (failed.length == 2) out.addError(failed.first);
          return;
        }
        final known = {...?mine?.map(about)};
        out.add([
          ...?mine,
          ...?other?.where((n) => !known.contains(about(n))),
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
      }

      final subscriptions = [
        others.listen((list) {
          other = list;
          emit();
        }, onError: (Object error) {
          failed.add(error);
          emit();
        }),
        threads.listen((list) {
          mine = [for (final n in list) threadNotice(n)];
          emit();
        }, onError: (Object error) {
          failed.add(error);
          emit();
        }),
      ];
      out.onCancel = () => Future.wait(subscriptions.map((s) => s.cancel()));
    });

MakanNotification threadNotice(ThreadNotice n) {
  final (type, key) = switch (n.kind) {
    'group_invite' => ('group_invite', 'notificationGroupInvite'),
    'group_accepted' => (
        'group_invite_accepted',
        'notificationGroupInviteAccepted'
      ),
    'bill' => ('tongtong_bill_created', 'notificationBill'),
    'like' => ('social_reaction', 'notificationSocialReaction'),
    final kind => (
        'social_$kind',
        'notificationSocial${kind[0].toUpperCase()}${kind.substring(1)}'
      ),
  };
  return MakanNotification.fromMap('$kThreadNoticePrefix${n.id}', {
    'type': type,
    'category': 'social',
    'titleKey': '${key}Title',
    'bodyKey': '${key}Body',
    'createdAt': n.at,
    'isRead': n.seen,
    'actorUid': n.actor,
    'entityId': n.postId ?? n.actor,
  });
}

/// Fetches one historical page after the live first page. This is intentionally
/// a one-shot query: only the newest 30 notifications need a realtime listener.
final olderNotificationsProvider = FutureProvider.autoDispose
    .family<List<MakanNotification>, NotificationPageCursor>(
  (ref, cursor) => ref.read(notificationRepositoryProvider).fetchOlder(cursor),
);

/// Kiraan belum-baca AUTHORITATIF (diterbit dari strim sebenar). 0 = tiada badge.
final unreadNotificationCountProvider = Provider.autoDispose<int>((ref) {
  final async = ref.watch(notificationsStreamProvider);
  return async.maybeWhen(
    data: (list) => list.where((n) => !n.isRead).length,
    orElse: () => 0,
  );
});

/// Label badge loceng dari kiraan sebenar: 0 → null (tiada badge); 1–99 →
/// nombor; 100+ → "99+". Diasingkan supaya boleh diuji unit.
String? notificationBadgeLabel(int count) {
  if (count <= 0) return null;
  if (count > 99) return '99+';
  return count.toString();
}

/// Repo tindakan keadaan-baca (hanya medan selamat pada notifikasi sendiri).
class NotificationRepository {
  NotificationRepository(
      {required this.uid, required this.firebaseReady, this.threads});
  final String uid;
  final bool firebaseReady;
  final OwnThreads? threads;

  /// Keadaan dibaca bagi pemberitahuan Threads disimpan bersama Threads.
  Future<void> _seen([String? id]) async {
    try {
      await threads?.seen(id);
    } catch (e) {
      debugPrint('MakanMana: tanda baca Threads gagal: $e');
    }
  }

  CollectionReference<Map<String, dynamic>>? get _col {
    if (!firebaseReady || uid.isEmpty) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notifications');
  }

  /// Tanda satu notifikasi dibaca (isRead + readAt + status). Rules
  /// membenarkan hanya state milik penerima; kandungan/destinasi tidak pernah
  /// boleh ditulis klien.
  Future<void> markRead(String id) async {
    if (id.startsWith(kThreadNoticePrefix)) {
      return _seen(id.substring(kThreadNoticePrefix.length));
    }
    final col = _col;
    if (col == null || id.isEmpty) return;
    try {
      await col.doc(id).set(
        {
          'isRead': true,
          'readAt': FieldValue.serverTimestamp(),
          // Keadaan kitaran hayat sebenar — bukan hanya bendera UI.
          'status': kNotificationStatusRead,
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('MakanMana: markRead gagal: $e');
    }
  }

  /// Tanda semua belum-baca sebagai dibaca (batch, medan keadaan-baca sahaja).
  /// Set medan sama seperti [markRead] — tiada medan lain disentuh.
  Future<void> markAllRead(Iterable<String> unreadIds) async {
    if (unreadIds.any((id) => id.startsWith(kThreadNoticePrefix))) {
      unawaited(_seen());
    }
    final col = _col;
    if (col == null) return;
    try {
      final batch = FirebaseFirestore.instance.batch();
      var n = 0;
      for (final id in unreadIds) {
        if (id.isEmpty || id.startsWith(kThreadNoticePrefix)) continue;
        batch.set(
          col.doc(id),
          {
            'isRead': true,
            'readAt': FieldValue.serverTimestamp(),
            'status': kNotificationStatusRead,
          },
          SetOptions(merge: true),
        );
        n++;
        if (n >= 400) break; // had selamat batch
      }
      if (n > 0) await batch.commit();
    } catch (e) {
      debugPrint('MakanMana: markAllRead gagal: $e');
    }
  }

  /// Loads one bounded page after [cursor], preserving Firestore's stable
  /// createdAt + document-id ordering. It never subscribes to old history.
  Future<List<MakanNotification>> fetchOlder(
      NotificationPageCursor cursor) async {
    final col = _col;
    if (col == null) return const [];
    try {
      final snap = await col
          .orderBy('createdAt', descending: true)
          .orderBy(FieldPath.documentId)
          .startAfter([
            Timestamp.fromDate(cursor.createdAt),
            cursor.id,
          ])
          .limit(30)
          .get();
      final now = DateTime.now();
      return snap.docs
          .map((doc) => MakanNotification.fromMap(doc.id, doc.data()))
          .where((n) => n.expiresAt == null || !n.expiresAt!.isBefore(now))
          .where((n) => n.inAppVisible) // PROMPT 4A: hide push-only records
          .toList(growable: false);
    } catch (e) {
      debugPrint('MakanMana: load older notifications gagal: $e');
      return const [];
    }
  }
}

/// Cursor contract for a later "load more" button. The live Home badge and
/// first Notification Center page intentionally share one 30-document stream;
/// no unbounded history listener is created.
class NotificationPageCursor {
  const NotificationPageCursor(this.createdAt, this.id);
  final DateTime createdAt;
  final String id;
}

NotificationPageCursor? notificationNextPageCursor(
  List<MakanNotification> notifications,
) {
  if (notifications.isEmpty) return null;
  final oldest = notifications.reduce(
    (a, b) => a.createdAt.isBefore(b.createdAt) ? a : b,
  );
  return NotificationPageCursor(oldest.createdAt, oldest.id);
}

final notificationRepositoryProvider =
    Provider.autoDispose<NotificationRepository>((ref) {
  return NotificationRepository(
    uid: ref.watch(currentUidProvider),
    firebaseReady: ref.watch(firebaseReadyProvider),
    threads: ref.watch(ownThreadsProvider),
  );
});
