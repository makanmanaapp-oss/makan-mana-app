import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/constants/plan_constants.dart';
import '../core/services/app_prefs.dart';
import '../core/utils/time_slot_utils.dart';
import '../models/daily_usage.dart';

/// daily_usage/{uid_yyyyMMdd} - kawal had spin percuma (3/hari).
class UsageRepository {
  UsageRepository({required this.firebaseReady, required this.prefs});

  final bool firebaseReady;
  final AppPrefs prefs;

  String _docId(String uid) => '${uid}_${TimeSlotUtils.dateKey(DateTime.now())}';

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      FirebaseFirestore.instance.collection('daily_usage').doc(_docId(uid));

  /// Kiraan telefon ini sahaja, apabila pelayan tidak dapat dibaca.
  DailyUsage today(String uid, String plan) {
    final date = TimeSlotUtils.dateKey(DateTime.now());
    return DailyUsage(
      userId: uid,
      date: date,
      plan: plan,
      spinUsed: firebaseReady && uid.isNotEmpty
          ? prefs.spinUsedFor(uid, date)
          : prefs.devSpinUsedFor(date),
      spinLimit: plan == 'free' ? PlanConstants.effectiveFreeSpinLimit : -1,
    );
  }

  Future<DailyUsage> getToday(String uid, String plan) async {
    // Debug build: had longgar untuk testing; release kekal 3 (Free).
    final limit =
        plan == 'free' ? PlanConstants.effectiveFreeSpinLimit : -1;
    final date = TimeSlotUtils.dateKey(DateTime.now());

    if (firebaseReady && uid.isNotEmpty) {
      // Kiraan telefon ini juga dikira: tulisan ke pelayan mungkin tertangguh.
      final here = prefs.spinUsedFor(uid, date);
      try {
        final snap = await _doc(uid).get().timeout(const Duration(seconds: 8));
        if (snap.exists && snap.data() != null) {
          final stored = DailyUsage.fromMap(snap.data()!);
          // Guna had semasa (bukan yang tersimpan) supaya perubahan
          // pelan/mod debug berkuat kuasa serta-merta.
          return DailyUsage(
            userId: stored.userId,
            date: stored.date,
            plan: plan,
            spinUsed: max(stored.spinUsed, here),
            spinLimit: limit,
            paywallShownCount: stored.paywallShownCount,
          );
        }
      } on TimeoutException {
        debugPrint('MakanMana: bacaan daily_usage timeout.');
      }
    }
    // Tiada rekod pelayan, pelayan tidak menjawab, atau mod dev.
    return today(uid, plan);
  }

  Future<void> incrementSpin(String uid, String plan) async {
    final date = TimeSlotUtils.dateKey(DateTime.now());
    final limit =
        plan == 'free' ? PlanConstants.effectiveFreeSpinLimit : -1;

    if (firebaseReady && uid.isNotEmpty) {
      await prefs.setSpinUsedFor(uid, date, prefs.spinUsedFor(uid, date) + 1);
      // Jangan tunggu ack pelayan - SDK queue dan sync sendiri.
      unawaited(_doc(uid).set({
        'userId': uid,
        'date': date,
        'plan': plan,
        'spinLimit': limit,
        'spinUsed': FieldValue.increment(1),
        'lastSpinAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).then(
        (v) {},
        onError: (Object e) =>
            debugPrint('MakanMana: daily_usage gagal: $e'),
      ));
      return;
    }
    await prefs.setDevSpinUsedFor(date, prefs.devSpinUsedFor(date) + 1);
  }

  Future<void> incrementPaywallShown(String uid) async {
    if (!firebaseReady || uid.isEmpty) return;
    unawaited(_doc(uid).set({
      'userId': uid,
      'date': TimeSlotUtils.dateKey(DateTime.now()),
      'paywallShownCount': FieldValue.increment(1),
    }, SetOptions(merge: true)).then(
      (v) {},
      onError: (Object e) =>
          debugPrint('MakanMana: paywall_shown gagal: $e'),
    ));
  }
}
