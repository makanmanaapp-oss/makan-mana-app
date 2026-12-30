/// Carian Threads. Semua fungsi di sini tulen: siaran masuk, hasil keluar.
library;

import 'dart:math' as math;

import '../social_providers.dart';
import '../social_time.dart';
import 'threads_text.dart';

/// Apa yang ditaip pengguna: perkataan biasa, #tag dan @nama.
class ThreadQuery {
  const ThreadQuery(this.words, this.tags, this.names);

  factory ThreadQuery.parse(String raw) {
    final words = <String>{}, tags = <String>{}, names = <String>{};
    for (final piece in raw.trim().split(RegExp(r'\s+')).take(maxWords)) {
      final rest = piece.length > 1 ? foldText(piece.substring(1)) : '';
      if (piece.startsWith('#') && rest.isNotEmpty) {
        tags.add(rest);
      } else if (piece.startsWith('@') && rest.isNotEmpty) {
        names.add(rest);
      } else {
        words.addAll(foldedWords(piece));
      }
    }
    return ThreadQuery(words.toList(), tags.toList(), names.toList());
  }

  static const maxWords = 8;

  final List<String> words, tags, names;

  bool get isEmpty => words.isEmpty && tags.isEmpty && names.isEmpty;

  /// Untuk ditonjolkan dalam teks siaran.
  List<String> get highlights => [...words, ...tags, ...names];
}

enum ThreadSort { best, latest }

class ThreadHits {
  const ThreadHits(this.posts, {this.near = false});

  final List<FeedPostData> posts;

  /// Tiada padanan tepat; ini siaran yang ejaannya hampir sama.
  final bool near;
}

class _Field {
  _Field(String raw, this.weight) : text = foldText(raw);
  final String text;
  final double weight;
}

String _str(Object? value) => value is String ? value : '';

/// Teks yang sudah dilipat bagi setiap siaran, supaya menaip tidak melipat
/// ratusan siaran semula pada setiap huruf.
final _folded = Expando<List<_Field>>();

List<_Field> _fields(Map<String, dynamic> d) => _folded[d] ??= _foldFields(d);

List<_Field> _foldFields(Map<String, dynamic> d) {
  final payload = d['payload'] is Map ? d['payload'] as Map : const {};
  final poll = d['poll'] is Map ? d['poll'] as Map : const {};
  final options = poll['options'];
  final moods = d['moodTags'];
  return [
    for (final (raw, weight) in [
      ('${_str(d['placeName'])} ${_str(payload['placeName'])}', 6.0),
      (_str(d['menuName']), 5.0),
      (_str(d['text']), 5.0),
      ('${_str(d['displayName'])} ${_str(d['username'])}', 4.0),
      (
        '${_str(poll['question'])} ${_str(payload['headline'])} '
            '${_str(payload['title'])}',
        4.0
      ),
      ('${_str(d['areaLabel'])} ${_str(d['placeAddress'])}', 3.0),
      (
        [
          _str(d['cuisine']),
          _str(payload['subtitle']),
          if (moods is List) ...moods.whereType<String>(),
          if (options is List)
            for (final o in options)
              o is Map ? _str(o['label'] ?? o['text']) : _str(o),
        ].join(' '),
        3.0
      ),
    ])
      if (raw.trim().isNotEmpty) _Field(raw, weight),
  ];
}

/// Sejauh mana [word] sepadan: 1 perkataan penuh, 0.8 permulaan, 0.5 di dalam.
double _strength(String text, String word) {
  var best = 0.0;
  for (var at = text.indexOf(word); at >= 0; at = text.indexOf(word, at + 1)) {
    if (!matchesAt(text, word, at)) continue;
    final starts = at == 0 || _isGap(text[at - 1]);
    final end = at + word.length;
    final ends = end == text.length || _isGap(text[end]);
    best = math.max(best, starts ? (ends ? 1 : .8) : .5);
    if (best == 1) break;
  }
  return best;
}

final _gap = RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true);
bool _isGap(String char) => _gap.hasMatch(char);

/// Teks yang membawa tag: siaran itu sendiri dan tag suasana.
Set<String> _postTags(Map<String, dynamic> d) => {
      ...tagsIn(_str(d['text'])),
      if (d['moodTags'] is List)
        for (final t in (d['moodTags'] as List).whereType<String>())
          foldText(t).replaceAll(RegExp(r'^#|\s+'), ''),
    };

/// Null jika siaran tidak sepadan dengan SEMUA bahagian carian.
double? _score(Map<String, dynamic> d, ThreadQuery q, {required bool near}) {
  var score = 0.0;
  if (q.tags.isNotEmpty) {
    final tags = _postTags(d);
    for (final tag in q.tags) {
      if (tags.contains(tag)) {
        score += 6;
      } else if (tags.any((t) => t.startsWith(tag))) {
        score += 3;
      } else {
        return null;
      }
    }
  }
  if (q.names.isNotEmpty) {
    final username = foldText(_str(d['username']));
    final author = '$username ${foldText(_str(d['displayName']))}';
    final text = foldText(_str(d['text']));
    for (final name in q.names) {
      if (username == name) {
        score += 8;
      } else if (_strength(author, name) > 0) {
        score += 4;
      } else if (text.contains('@$name')) {
        score += 3;
      } else {
        return null;
      }
    }
  }
  if (q.words.isEmpty) return score;
  final fields = _fields(d);
  for (final word in q.words) {
    var best = 0.0;
    for (final f in fields) {
      best = math.max(best, f.weight * _strength(f.text, word));
    }
    if (best == 0 && near && word.length >= 4) {
      for (final f in fields) {
        if (f.text.split(_gap).any((w) => _oneSlip(word, w))) {
          best = math.max(best, f.weight * .3);
        }
      }
    }
    if (best == 0) return null;
    score += best;
  }
  if (q.words.length > 1) {
    final phrase = q.words.join(' ');
    if (fields.any((f) => f.text.contains(phrase))) score += 6;
  }
  return score;
}

/// Beza satu kesilapan menaip: satu huruf lebih, kurang, salah atau tertukar.
/// Permulaan perkataan yang lebih panjang juga diterima ("lemk" -> "lemak").
bool _oneSlip(String typed, String word) {
  if (word.length < typed.length - 1) return false;
  for (final n in {typed.length - 1, typed.length, typed.length + 1}) {
    if (n <= word.length && (n == word.length || n >= typed.length)) {
      if (_slips(typed, word.substring(0, n))) return true;
    }
  }
  return false;
}

bool _slips(String a, String b) {
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  if (i == 0) return false; // Huruf pertama mesti betul.
  String from(String s, int at) => at >= s.length ? '' : s.substring(at);
  if (a.length == b.length) {
    if (from(a, i + 1) == from(b, i + 1)) return true;
    return i + 1 < a.length &&
        a[i] == b[i + 1] &&
        a[i + 1] == b[i] &&
        from(a, i + 2) == from(b, i + 2);
  }
  return a.length > b.length
      ? from(a, i + 1) == from(b, i)
      : from(a, i) == from(b, i + 1);
}

int engagementOf(Map<String, dynamic> d) {
  int n(String key) => math.max(0, (d[key] as num?)?.toInt() ?? 0);
  return n('likeCount') +
      2 * n('commentCount') +
      3 * (n('repostCount') + n('quoteCount'));
}

/// Siaran yang sepadan. Padanan ejaan hampir hanya dicuba apabila tiada yang
/// tepat, dan hasilnya ditanda.
ThreadHits searchThreads(
  Iterable<FeedPostData> posts,
  ThreadQuery query, {
  required DateTime now,
  ThreadSort sort = ThreadSort.best,
}) {
  if (query.isEmpty) return const ThreadHits([]);
  // Repost biasa tiada kandungan sendiri; siaran asalnya yang dicari.
  final pool = [
    for (final p in posts)
      if (p.data['postType'] != 'repost') p,
  ];
  List<FeedPostData> run({required bool near}) {
    final scored = <(double, DateTime, FeedPostData)>[];
    for (final p in pool) {
      final match = _score(p.data, query, near: near);
      if (match == null) continue;
      final at = resolvePostCreatedAt(p.data).value ?? DateTime(1970);
      final days = math.max(0, now.difference(at).inMinutes) / 1440;
      scored.add((
        match +
            3 * math.pow(.5, days / 14) +
            .6 * math.log(1 + engagementOf(p.data)),
        at,
        p
      ));
    }
    scored.sort((a, b) {
      if (sort == ThreadSort.best && a.$1 != b.$1) return b.$1.compareTo(a.$1);
      final byTime = b.$2.compareTo(a.$2);
      return byTime != 0 ? byTime : a.$3.id.compareTo(b.$3.id);
    });
    return [for (final s in scored) s.$3];
  }

  final exact = run(near: false);
  if (exact.isNotEmpty) return ThreadHits(exact);
  final close = run(near: true);
  return ThreadHits(close, near: close.isNotEmpty);
}

/// Tag dan kedai yang paling ramai orang sebut dalam [posts]. Seorang dikira
/// sekali sahaja bagi setiap satu.
({List<String> tags, List<String> places}) popularIn(
  Iterable<FeedPostData> posts, {
  int limit = 8,
}) {
  final tags = <String, Set<String>>{};
  final places = <String, (String, Set<String>)>{};
  for (final p in posts) {
    final author = _str(p.data['authorUid']);
    for (final tag in tagsIn(_str(p.data['text']))) {
      tags.putIfAbsent(tag, () => {}).add(author);
    }
    final place = _str(p.data['placeName']).trim();
    if (place.isNotEmpty) {
      places.putIfAbsent(foldText(place), () => (place, {})).$2.add(author);
    }
  }
  List<K> top<K>(Iterable<(K, int)> counted) => ([...counted.indexed]
        ..sort((a, b) => a.$2.$2 != b.$2.$2 ? b.$2.$2 - a.$2.$2 : a.$1 - b.$1))
      .take(limit)
      .map((e) => e.$2.$1)
      .toList();
  return (
    tags: top(tags.entries.map((e) => (e.key, e.value.length))),
    places: top(places.values.map((e) => (e.$1, e.$2.length))),
  );
}
