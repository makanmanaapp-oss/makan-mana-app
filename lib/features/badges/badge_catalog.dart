import 'package:flutter/foundation.dart';

import '../../core/widgets/food_badge.dart';

/// KPI setiap badge untuk Pemula, Pertengahan dan Legend.
///
/// Pelayan memegang angka yang sama (`own_data_private.badge_goals`) dan
/// menghantarnya bersama kiraan, jadi angka di sini hanya dipakai sebelum
/// jawapan pertama. Ujian memastikan kedua-duanya sama.
const kBadgeGoals = <BadgeArt, List<int>>{
  BadgeArt.kakiMakan: [5, 25, 100],
  BadgeArt.kelawarMakan: [1, 5, 20],
  BadgeArt.ayamBerkokok: [1, 10, 30],
  BadgeArt.tunaiJanji: [1, 10, 30],
  BadgeArt.penjejakGerai: [1, 5, 20],
  BadgeArt.lidahJujur: [3, 15, 50],
  BadgeArt.kameraDulu: [3, 15, 50],
  BadgeArt.kataOrangSedap: [10, 50, 200],
  BadgeArt.rajinSembang: [10, 50, 200],
  BadgeArt.adilTongTong: [1, 5, 15],
  BadgeArt.ikutTakdir: [5, 25, 100],
  BadgeArt.jimatBijak: [7, 30, 100],
};

/// 1 Pemula, 2 Pertengahan, 3 Legend.
const kBadgeLevels = 3;

/// Paling banyak badge yang boleh ditunjuk pada profil makanan.
const kBadgesShown = 3;

String badgeLevelKey(int level) => 'badgeLevel$level';

extension BadgeWords on BadgeArt {
  String get _title => '${name[0].toUpperCase()}${name.substring(1)}';
  String get nameKey => 'badgeName$_title';
  String get howKey => 'badgeHow$_title';
  String get unitKey => 'badgeUnit$_title';

  static BadgeArt? read(Object? id) =>
      BadgeArt.values.where((a) => a.name == id).firstOrNull;
}

/// Satu badge seseorang: kiraan, KPI dan peringkat yang sudah dicapai.
@immutable
class BadgeState {
  const BadgeState(
    this.art, {
    required this.goals,
    this.done = 0,
    this.reached = const [],
    this.seen = 0,
    this.shown,
  });

  BadgeState.none(BadgeArt art) : this(art, goals: kBadgeGoals[art]!);

  final BadgeArt art;
  final int done;
  final List<int> goals;

  /// Tarikh setiap peringkat dicapai, mengikut turutan.
  final List<DateTime> reached;

  /// Peringkat yang sudah diraikan.
  final int seen;

  /// Tempat pada profil makanan (1 hingga 3), atau null jika tidak ditunjuk.
  final int? shown;

  /// 0 belum, 1 Pemula, 2 Pertengahan, 3 Legend.
  int get level => reached.length;
  bool get fresh => level > seen;
  int goalOf(int level) => goals[level - 1];
  double progressTo(int level) => (done / goalOf(level)).clamp(0, 1).toDouble();

  static BadgeState? read(Map<String, dynamic> row) {
    final art = BadgeWords.read(row['id']);
    if (art == null) return null; // Badge yang lebih baharu daripada app ini.
    return BadgeState(
      art,
      goals: (row['goals'] as List).cast<int>(),
      done: row['done'] as int,
      reached: [
        for (final at in row['reached'] as List)
          DateTime.parse(at as String).toLocal(),
      ],
      seen: row['seen'] as int,
      shown: row['shown'] as int?,
    );
  }
}

/// Kesemua dua belas badge seseorang.
@immutable
class BadgeBoard {
  const BadgeBoard(this.badges);

  factory BadgeBoard.read(Map<String, dynamic> answer) {
    final got = {
      for (final row in (answer['badges'] as List).cast<Map<String, dynamic>>())
        if (BadgeState.read(row) case final badge?) badge.art: badge,
    };
    return BadgeBoard([
      for (final art in BadgeArt.values) got[art] ?? BadgeState.none(art),
    ]);
  }

  final List<BadgeState> badges;

  BadgeState operator [](BadgeArt art) => badges[art.index];

  int reachedAt(int level) => badges.where((b) => b.level >= level).length;
  bool get complete => reachedAt(kBadgeLevels) == badges.length;

  /// Yang belum diraikan.
  List<BadgeState> get fresh => [
        for (final b in badges)
          if (b.fresh) b
      ];

  /// Yang dipilih untuk profil makanan, mengikut susunannya.
  List<BadgeState> get shown => [
        for (final b in badges)
          if (b.shown != null) b
      ]..sort((a, b) => a.shown!.compareTo(b.shown!));

  /// Peringkat seterusnya yang paling hampir dicapai.
  BadgeState? get nearest {
    BadgeState? best;
    for (final b in badges) {
      if (b.level >= kBadgeLevels || b.done == 0) continue;
      if (best == null ||
          b.progressTo(b.level + 1) > best.progressTo(best.level + 1)) {
        best = b;
      }
    }
    return best;
  }

  BadgeBoard celebrated() => BadgeBoard([
        for (final b in badges)
          BadgeState(b.art,
              goals: b.goals,
              done: b.done,
              reached: b.reached,
              seen: b.level,
              shown: b.shown),
      ]);
}
