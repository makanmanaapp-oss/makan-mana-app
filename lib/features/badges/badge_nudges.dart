import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/food_badge.dart';

/// Dari mana sesuatu badge dikira. Hanya sumber yang berubah dibaca semula.
enum BadgeSource {
  /// Pernah pergi, syor, ulasan dan kedai yang ditambah: dikira oleh pelayan
  /// sendiri.
  own({
    BadgeArt.tunaiJanji,
    BadgeArt.penjejakGerai,
    BadgeArt.lidahJujur,
    BadgeArt.sifuSeribu,
  }),
  posts({
    BadgeArt.kakiMakan,
    BadgeArt.kelawarMakan,
    BadgeArt.ayamBerkokok,
    BadgeArt.kameraDulu,
    BadgeArt.kataOrangSedap,
  }),
  comments({BadgeArt.rajinSembang}),
  bills({BadgeArt.adilTongTong}),
  spending({BadgeArt.jimatBijak}),

  /// Ulasan lama dalam Firestore, dari sebelum ulasan ada dalam Supabase.
  reviews({BadgeArt.lidahJujur}),

  /// Leretan spin: dikira dalam telefon, lihat `AppPrefs.spinLikesFor`.
  spins({BadgeArt.ikutTakdir});

  const BadgeSource(this.arts);
  final Set<BadgeArt> arts;
}

/// Isyarat bahawa sesuatu yang dikira baru sahaja berlaku, supaya badge baharu
/// muncul pada hari yang sama tanpa membaca semula semuanya.
class BadgeNudges {
  final _out = StreamController<Set<BadgeSource>>.broadcast();
  Stream<Set<BadgeSource>> get stream => _out.stream;
  void add(Set<BadgeSource> sources) => _out.add(sources);
}

final badgeNudgesProvider = Provider<BadgeNudges>((ref) {
  final nudges = BadgeNudges();
  ref.onDispose(nudges._out.close);
  return nudges;
});
