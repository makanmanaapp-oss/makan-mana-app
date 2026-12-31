import 'package:flutter/foundation.dart';

/// Apa yang diketahui tentang halal sebuah kedai. Tiada satu pun diteka
/// daripada nama kedai atau jenis makanannya.
enum HalalStatus {
  /// Sijil halal dilihat di kedai, atau tersenarai dalam direktori JAKIM.
  certified('certified'),

  /// Kedai, syarikatnya atau OpenStreetMap kata halal; belum disemak.
  claimed('claimed'),
  muslimOwned('muslim_owned'),
  porkFree('pork_free'),
  notHalal('not_halal');

  const HalalStatus(this.wire);
  final String wire;

  /// Yang boleh dijawab oleh orang: "kata kedai" bukan jawapan seseorang.
  static const answers = [certified, muslimOwned, porkFree, notHalal];

  static HalalStatus? of(Object? wire) =>
      values.where((s) => s.wire == wire).firstOrNull;
}

enum HalalOrigin {
  /// Direktori Halal Malaysia: sijil bagi premis ini, dengan tarikh tamat.
  jakim,
  website,
  page,
  openstreetmap,
  community,
  makanmana,
}

@immutable
class ShopHalal {
  const ShopHalal(
    this.status,
    this.origin, {
    this.source,
    this.answers = 0,
    this.checkedOn,
    this.expiresOn,
  });

  /// Null untuk apa-apa yang tidak dikenali, supaya satu perkataan baharu dari
  /// pelayan tidak mengosongkan peta.
  static ShopHalal? read(Object? row) {
    if (row is! Map) return null;
    final status = HalalStatus.of(row['status']);
    final origin =
        HalalOrigin.values.where((o) => o.name == row['origin']).firstOrNull;
    if (status == null || origin == null) return null;
    final source = row['source'], answers = row['answers'];
    DateTime? date(String key) => DateTime.tryParse('${row[key]}');
    return ShopHalal(
      status,
      origin,
      source: source is String ? source : null,
      answers: answers is int ? answers : 0,
      checkedOn: date('checked_on'),
      expiresOn: date('expires_on'),
    );
  }

  final HalalStatus status;
  final HalalOrigin origin;

  /// Laman rasmi syarikat, contohnya "zuscoffee.com".
  final String? source;
  final int answers;

  /// Bila sumber itu dibaca, dan hari terakhir sijil dalam direktori JAKIM.
  final DateTime? checkedOn, expiresOn;

  bool get checked =>
      status == HalalStatus.certified && origin == HalalOrigin.makanmana;
}
