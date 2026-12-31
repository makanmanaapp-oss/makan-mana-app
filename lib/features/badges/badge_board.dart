import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/saved_places/own_my_shops.dart';
import '../../core/widgets/food_badge.dart';
import '../saved_places/saved_places_providers.dart';
import 'badge_catalog.dart';
import 'badge_counts.dart';
import 'badge_nudges.dart';

/// Badge akaun semasa. Null jika tetamu atau pangkalan data sendiri dimatikan.
final badgeBoardProvider =
    AsyncNotifierProvider<BadgeBoardNotifier, BadgeBoard?>(
        BadgeBoardNotifier.new);

class BadgeBoardNotifier extends AsyncNotifier<BadgeBoard?> {
  /// Suka daripada orang lain bertambah tanpa isyarat, jadi semuanya dikira
  /// semula sekali sehari, atau apabila halaman badge dibuka.
  static const _daily = Duration(hours: 20), _onOpen = Duration(minutes: 10);

  OwnMyShops? _own;
  String _uid = '';

  /// Bertambah setiap kali akaun bertukar: jawapan untuk yang lama dibuang.
  int _round = 0;
  final _due = <BadgeSource>{};
  Future<void>? _counting;

  @override
  Future<BadgeBoard?> build() async {
    _own = ref.watch(ownMyShopsProvider);
    _uid = ref.watch(currentUidProvider);
    final round = ++_round;
    _due.clear();
    _counting = null;
    ref.onDispose(() => _round++);
    final own = _own;
    if (own == null || _uid.isEmpty) return null;
    final board = BadgeBoard.read(await own.badges(_uid, 'sync'));
    if (round == _round) {
      // Selepas papan ini dipaparkan, bukan sebelumnya.
      Timer.run(() {
        if (round == _round) unawaited(_countIfOlder(_daily));
      });
    }
    return board;
  }

  Future<void> _countIfOlder(Duration age) async {
    final last = ref.read(appPrefsProvider).badgesCountedAt(_uid);
    if (last != null && DateTime.now().difference(last).abs() < age) return;
    await recount(BadgeSource.values.toSet());
  }

  /// Halaman badge dibuka.
  Future<void> opened() async {
    if (state.valueOrNull != null) await _countIfOlder(_onOpen);
  }

  /// Kira semula [sources], satu pusingan pada satu masa.
  Future<void> recount(Set<BadgeSource> sources) {
    if (_own == null || _uid.isEmpty) return Future.value();
    _due.addAll(sources);
    final round = _round;
    return _counting ??= _work(round).whenComplete(() {
      if (round == _round) _counting = null;
    });
  }

  Future<void> _work(int round) async {
    final own = _own!, uid = _uid, prefs = ref.read(appPrefsProvider);
    try {
      // Jawapan pertama tidak boleh tiba kemudian dan menimpa kiraan ini.
      await future;
    } catch (_) {
      // Permulaan yang gagal dibaiki oleh kiraan ini jika rangkaian sudah ada.
    }
    while (_due.isNotEmpty && round == _round) {
      final sources = {..._due};
      _due.clear();
      try {
        final before = state.valueOrNull;
        // Legend ialah peringkat terakhir: tiada apa lagi untuk dibaca.
        final open = {
          for (final s in sources)
            if (before == null ||
                s.arts.any((a) => before[a].level < kBadgeLevels))
              s,
        };
        final counts = await ref.read(badgeFactsProvider)(uid, open);
        if (round != _round) return;
        final swipes = prefs.spinLikesFor(uid);
        final answer = await own.badges(uid, 'sync', {
          'counts': {
            for (final MapEntry(:key, :value) in counts.entries)
              if (value > 0) key.name: value.clamp(0, 999999),
            if (swipes > 0 && before != null)
              BadgeArt.ikutTakdir.name:
                  (before[BadgeArt.ikutTakdir].done + swipes).clamp(0, 999999),
          },
        });
        if (round != _round) return;
        if (swipes > 0 && before != null) {
          await prefs.setSpinLikesFor(uid, prefs.spinLikesFor(uid) - swipes);
        }
        if (sources.length == BadgeSource.values.length) {
          await prefs.setBadgesCountedAt(uid, DateTime.now());
        }
        if (round != _round) return;
        state = AsyncData(BadgeBoard.read(answer));
      } catch (e) {
        // Badge yang sudah dipaparkan kekal; kiraan ini dicuba lagi kemudian.
        debugPrint('MakanMana: kiraan badge gagal: $e');
        return;
      }
    }
  }

  /// Semua badge baharu sudah diraikan. Ditanda di sini dahulu supaya ucapan
  /// yang sama tidak keluar dua kali jika rangkaian lambat.
  Future<void> celebrated() async {
    final own = _own, board = state.valueOrNull, uid = _uid;
    if (own == null || board == null || board.fresh.isEmpty) return;
    state = AsyncData(board.celebrated());
    try {
      await own.badges(uid, 'seen');
    } catch (e) {
      debugPrint('MakanMana: badge dilihat gagal disimpan: $e');
    }
  }

  /// Pilih badge yang ditunjuk pada profil makanan. Melontar jika gagal.
  Future<void> show(List<BadgeArt> arts) async {
    final own = _own, uid = _uid, round = _round;
    if (own == null) return;
    final answer = await own.badges(uid, 'show', {
      'badges': [for (final a in arts) a.name],
    });
    if (round != _round) return;
    state = AsyncData(BadgeBoard.read(answer));
  }
}

typedef ShownBadge = ({BadgeArt art, int level});

/// Badge yang dipilih seseorang untuk profil makanannya.
final shownBadgesProvider = FutureProvider.autoDispose
    .family<List<ShownBadge>, String>((ref, uid) async {
  final own = ref.watch(ownMyShopsProvider), me = ref.watch(currentUidProvider);
  if (own == null || me.isEmpty || uid.isEmpty) return const [];
  if (uid == me) {
    final board = await ref.watch(badgeBoardProvider.future);
    return [
      for (final b in board?.shown ?? const <BadgeState>[])
        (art: b.art, level: b.level),
    ];
  }
  final answer = await own.badges(me, 'of', {'id': uid});
  return [
    for (final row in (answer['badges'] as List).cast<Map<String, dynamic>>())
      if (BadgeWords.read(row['id']) case final art?)
        if (row['level'] case final int level
            when level >= 1 && level <= kBadgeLevels)
          (art: art, level: level),
  ];
});
