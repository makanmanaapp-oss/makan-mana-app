/// Kupon dalam Supabase sendiri: yang sedang berjalan bagi akaun ini, menebus
/// kod, dan membuat kod (pentadbir).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../../core/services/coupon_service.dart';
import '../saved_places/saved_places_providers.dart' show ownMyShopsProvider;
import 'coupon_status.dart';

@immutable
class OwnCoupon {
  const OwnCoupon(this.plan, this.expiresAt);

  OwnCoupon.read(Map<String, dynamic> answer)
      : plan = answer['plan'] as String?,
        expiresAt = switch (answer['expires_at']) {
          final String at => DateTime.parse(at).toLocal(),
          _ => null,
        };

  /// plus atau pro; null jika tiada kupon yang berjalan.
  final String? plan;
  final DateTime? expiresAt;

  Map<String, Object?> get wire =>
      {'plan': plan, 'expires_at': expiresAt?.toUtc().toIso8601String()};

  /// Pelan yang masih diberi oleh kupon ini.
  String? planAt(DateTime now) =>
      (expiresAt?.isAfter(now) ?? false) ? plan : null;

  /// Null jika akaun ini tidak pernah menebus kupon di sini.
  CouponTrialInfo? trialAt(DateTime now) => expiresAt == null
      ? null
      : CouponTrialInfo(
          isTrial: planAt(now) != null,
          isActive: planAt(now) != null,
          isExpired: planAt(now) == null,
          expiresAt: expiresAt,
        );
}

/// Kupon akaun ini, atau null jika data sendiri dimatikan. Jawapan terakhir
/// disimpan pada telefon supaya Pro tidak hilang apabila tiada talian.
final ownCouponProvider = StreamNotifierProvider<OwnCouponNotifier, OwnCoupon?>(
    OwnCouponNotifier.new);

class OwnCouponNotifier extends StreamNotifier<OwnCoupon?> {
  @override
  Stream<OwnCoupon?> build() async* {
    final uid = ref.watch(currentUidProvider);
    final shops = ref.watch(ownMyShopsProvider);
    if (uid.isEmpty || shops == null) {
      yield null;
      return;
    }
    final prefs = ref.watch(sharedPreferencesProvider), key = 'own_coupon_$uid';
    OwnCoupon? now;
    try {
      if (prefs.getString(key) case final saved?) {
        now = OwnCoupon.read(jsonDecode(saved) as Map<String, dynamic>);
        yield now;
      }
    } catch (_) {
      // Simpanan rosak: tanya pelayan.
    }
    try {
      now = OwnCoupon.read(await shops.coupons(uid, 'mine'));
      await prefs.setString(key, jsonEncode(now.wire));
    } catch (error) {
      debugPrint('MakanMana: kupon tidak dapat dibaca: $error');
    }
    yield now;
    // Pro berhenti tepat pada masanya walaupun app terus terbuka.
    final left = now?.expiresAt?.difference(DateTime.now());
    if (left != null && !left.isNegative && left < const Duration(days: 20)) {
      final end = Timer(left, ref.invalidateSelf);
      ref.onDispose(end.cancel);
    }
  }
}

/// [CouponService] yang menebus kod pada pelayan sendiri. Mesejnya ialah kunci
/// teks, supaya ia dipapar dalam bahasa pengguna.
class OwnCouponService extends CouponService {
  OwnCouponService(this._ref);
  final Ref _ref;

  @override
  Future<CouponResult> redeem(String code) async {
    final now =
        _ref.read(ownCouponProvider).valueOrNull?.planAt(DateTime.now());
    // Kupon tidak patut habis semasa langganan berbayar sedang berjalan.
    if (now == null && _ref.read(userPlanProvider).valueOrNull == 'pro') {
      throw const CouponException('couponHavePro');
    }
    final Map<String, dynamic> answer;
    try {
      answer = await _ref
          .read(ownMyShopsProvider)!
          .coupons(_ref.read(currentUidProvider), 'redeem', {'code': code});
    } on ShopException catch (e) {
      throw CouponException(switch (e.problem) {
        ShopProblem.limit => 'couponTooMany',
        ShopProblem.signIn => 'threadsSignIn',
        ShopProblem.blocked => 'threadsBlocked',
        _ => 'couponNoAnswer',
      });
    }
    if (answer['problem'] case final String problem) {
      throw CouponException(switch (problem) {
        'used' => 'couponUsed',
        'running' => 'couponRunning',
        'ended' => 'couponEnded',
        'full' => 'couponFull',
        _ => 'couponUnknown',
      });
    }
    final coupon = OwnCoupon.read(answer);
    _ref.invalidate(ownCouponProvider);
    return CouponResult(
      message: 'couponOwnSuccess',
      plan: coupon.plan ?? 'pro',
      expiresAtMs: coupon.expiresAt?.millisecondsSinceEpoch,
    );
  }

  /// Dibaca semula bersama app; pelayan lama masih diberitahu bagi langganan.
  @override
  void refreshPlanStatus() {
    _ref.invalidate(ownCouponProvider);
    super.refreshPlanStatus();
  }
}

/// Satu kod, seperti yang dilihat pentadbir.
class CouponCode {
  CouponCode.read(Map<String, dynamic> c)
      : code = c['code'] as String,
        plan = c['plan'] as String,
        days = c['days'] as int,
        max = c['max'] as int,
        uses = c['uses'] as int,
        running = c['running'] as int,
        until = switch (c['until']) {
          final String at => DateTime.parse(at).toLocal(),
          _ => null,
        },
        active = c['active'] as bool,
        note = c['note'] as String? ?? '';

  final String code, plan, note;
  final int days, max, uses, running;
  final DateTime? until;
  final bool active;
}

/// Semua kod; ralat jika bukan pentadbir.
final couponCodesProvider =
    AsyncNotifierProvider.autoDispose<CouponCodes, List<CouponCode>>(
        CouponCodes.new);

class CouponCodes extends AutoDisposeAsyncNotifier<List<CouponCode>> {
  @override
  Future<List<CouponCode>> build() => _ask('all');

  Future<List<CouponCode>> _ask(String action,
      [Map<String, Object?> item = const {}]) async {
    final shops = ref.read(ownMyShopsProvider);
    if (shops == null) throw const ShopException(ShopProblem.signIn);
    final answer =
        await shops.coupons(ref.read(currentUidProvider), action, item);
    return [
      for (final c in answer['coupons'] as List)
        CouponCode.read(c as Map<String, dynamic>),
    ];
  }

  /// Buat kod baharu, atau tukar kod yang sama.
  Future<void> put({
    required String code,
    required String plan,
    required int days,
    required int max,
    DateTime? until,
    bool active = true,
    String note = '',
  }) async {
    final all = await _ask('set', {
      'code': code,
      'plan': plan,
      'days': days,
      'max': max,
      'until': until?.toUtc().toIso8601String(),
      'active': active,
      'note': note,
    });
    state = AsyncData(all);
  }

  Future<void> turn(CouponCode c, {required bool on}) => put(
      code: c.code,
      plan: c.plan,
      days: c.days,
      max: c.max,
      until: c.until,
      active: on,
      note: c.note);
}
