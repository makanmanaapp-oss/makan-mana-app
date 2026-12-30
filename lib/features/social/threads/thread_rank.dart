/// Susunan "Untuk Anda" dan "Trending", serta senarai yang tidak melompat
/// semasa dibaca. Semuanya tulen.
library;

import 'dart:math' as math;

import '../social_providers.dart';
import '../social_time.dart';
import 'thread_search.dart';
import 'threads_text.dart';

double _hoursOld(FeedPostData p, DateTime now) {
  final at = resolvePostCreatedAt(p.data).value;
  // Tiada masa: siaran sendiri yang baru dihantar, atau rekod lama yang rosak.
  if (at == null) return p.pending ? 0 : 24 * 365;
  return math.max(0, now.difference(at).inMinutes) / 60;
}

/// Susunan "Untuk Anda": yang baharu dahulu, dinaikkan oleh orang yang diikuti,
/// selera dalam profil dan sambutan. Kebaharuan sentiasa lebih berat, jadi
/// siaran popular minggu lepas tidak menutup siaran hari ini.
List<FeedPostData> rankForYou(
  List<FeedPostData> posts, {
  required DateTime now,
  Set<String> following = const {},
  Set<String> tasteWords = const {},
  String myUid = '',
}) {
  final scores = <String, double>{};
  for (final p in posts) {
    final d = p.data;
    var score = math.pow(.5, _hoursOld(p, now) / 18).toDouble();
    if (following.contains(d['authorUid'])) score *= 1.5;
    if (tasteWords.isNotEmpty && _mentions(d, tasteWords)) score *= 1.3;
    score *= 1 + math.min(.6, .15 * math.log(1 + engagementOf(d)));
    // Siaran yang baru saya hantar mesti kelihatan di atas.
    if (myUid.isNotEmpty && d['authorUid'] == myUid && _hoursOld(p, now) < .5) {
      score += 10;
    }
    scores[p.id] = score;
  }
  final left = [...posts]..sort((a, b) {
      final by = scores[b.id]!.compareTo(scores[a.id]!);
      return by != 0 ? by : a.id.compareTo(b.id);
    });
  // Tidak lebih dua siaran berturut-turut daripada orang yang sama, selagi ada
  // orang lain yang boleh diselitkan.
  final out = <FeedPostData>[];
  while (left.isNotEmpty) {
    final n = out.length;
    final author =
        n >= 2 && out[n - 1].data['authorUid'] == out[n - 2].data['authorUid']
            ? out[n - 1].data['authorUid']
            : null;
    final at = author == null
        ? 0
        : left.indexWhere((p) => p.data['authorUid'] != author);
    out.add(left.removeAt(math.max(0, at)));
  }
  return out;
}

bool _mentions(Map<String, dynamic> d, Set<String> words) {
  final text = foldText([
    d['text'],
    d['placeName'],
    d['menuName'],
    d['cuisine'],
  ].whereType<String>().join(' '));
  return words.any((w) => matchRanges(text, [w]).isNotEmpty);
}

/// Susunan "Trending": sambutan yang diterima, semakin ringan apabila siaran
/// semakin lama. Siaran tanpa sebarang sambutan tidak termasuk.
List<FeedPostData> rankTrending(
  Iterable<FeedPostData> posts, {
  required DateTime now,
  int limit = 40,
}) {
  final seen = <String>{};
  final scored = [
    for (final p in posts)
      if (seen.add(p.id) && engagementOf(p.data) > 0)
        (engagementOf(p.data) / math.pow(_hoursOld(p, now) + 6, 1.2), p),
  ]..sort((a, b) {
      final by = b.$1.compareTo(a.$1);
      return by != 0 ? by : a.$2.id.compareTo(b.$2.id);
    });
  return [for (final s in scored.take(limit)) s.$2];
}

/// Susunan yang sedang dibaca. Siaran baharu tidak menolak senarai ke bawah
/// ketika pengguna sedang membaca; ia menunggu sehingga diminta.
class FeedOrder {
  List<String> _shown = [];
  List<String> _waiting = [];

  List<String> get shown => List.unmodifiable(_shown);
  List<String> get waiting => List.unmodifiable(_waiting);

  void reset(Iterable<String> ids) {
    _shown = {...ids}.toList();
    _waiting = [];
  }

  /// [fresh] ialah siaran semasa, terkini dahulu; [older] siaran yang dimuat ke
  /// belakang. [hold] benar ketika pengguna sudah menatal ke bawah.
  void update({
    required Iterable<String> fresh,
    Iterable<String> older = const [],
    required bool hold,
  }) {
    final live = {...fresh}.toList();
    final all = {...live, ...older};
    _shown.removeWhere((id) => !all.contains(id));
    if (_shown.isEmpty) return reset(all);
    final known = _shown.toSet();
    // Hanya siaran di atas yang pertama dikenali itu baharu. Yang lain masuk
    // kerana siaran lain dipadam, jadi tempatnya di belakang.
    final first = live.indexWhere(known.contains);
    final incoming = first < 0 ? live : live.sublist(0, first);
    known.addAll(incoming);
    if (hold) {
      _waiting = incoming;
    } else {
      _shown = [...incoming, ..._shown];
      _waiting = [];
    }
    _shown.addAll(all.where((id) => !known.contains(id)));
  }

  /// Letakkan siaran yang menunggu di atas.
  void release() {
    _shown = [..._waiting, ..._shown];
    _waiting = [];
  }
}
