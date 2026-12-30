import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/painting.dart' show EdgeInsets;

import '../../../core/own_data/own_data_place.dart';

/// Kiraan peta tanpa enjin peta: koordinat Mercator pada jubin 512 px, yang sama
/// pada Android, iPhone dan web.
({double x, double y}) mapPixel(double lat, double lng, double zoom) {
  final world = 512 * math.pow(2, zoom);
  final s = math.sin(lat.clamp(-85.0, 85.0) * math.pi / 180);
  return (
    x: (lng + 180) / 360 * world,
    y: (.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * world,
  );
}

({double latitude, double longitude}) mapPoint(
  double x,
  double y,
  double zoom,
) {
  final world = 512 * math.pow(2, zoom);
  final n = math.pi * (1 - 2 * y / world);
  return (
    latitude: math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi,
    longitude: x / world * 360 - 180,
  );
}

/// Kawasan yang tinggal selepas bahagian [covered] dibuang daripada peta
/// bersaiz [size] yang memaparkan [full].
OwnDataBounds uncoveredBounds(
    OwnDataBounds full, Size size, EdgeInsets covered) {
  if (!full.valid || size.isEmpty || covered == EdgeInsets.zero) return full;
  // Selalu ada sekurang-kurangnya sejalur kecil peta.
  double part(double v, double whole) => (v / whole).clamp(0.0, .9);
  final top = part(covered.top, size.height),
      bottom = math.min(part(covered.bottom, size.height), .95 - top);
  final left = part(covered.left, size.width),
      right = math.min(part(covered.right, size.width), .95 - left);
  final a = mapPixel(full.north, full.west, 0),
      b = mapPixel(full.south, full.east, 0);
  final nw = mapPoint(
        a.x + (b.x - a.x) * left,
        a.y + (b.y - a.y) * top,
        0,
      ),
      se = mapPoint(
        b.x - (b.x - a.x) * right,
        b.y - (b.y - a.y) * bottom,
        0,
      );
  return OwnDataBounds(se.latitude, nw.latitude, nw.longitude, se.longitude);
}

/// Pusat kamera supaya titik itu berada di tengah bahagian yang kelihatan.
({double latitude, double longitude}) cameraCentre(
  double lat,
  double lng,
  double zoom,
  EdgeInsets covered,
) {
  final p = mapPixel(lat, lng, zoom);
  return mapPoint(
    p.x + (covered.right - covered.left) / 2,
    p.y + (covered.bottom - covered.top) / 2,
    zoom,
  );
}

/// Satu pin atau satu bulatan bernombor.
class OwnDataGroup {
  OwnDataGroup._(this.marks, this.count, this.latitude, this.longitude);
  final List<OwnDataMark> marks;
  final int count;
  final double latitude, longitude;

  OwnDataMark? get single => count == 1 ? marks.single : null;

  /// Kedai di dalamnya, atau null jika ada petak yang isinya belum diketahui.
  List<String>? get ids {
    final ids = [for (final m in marks) m.id];
    return ids.contains(null) ? null : ids.cast<String>();
  }

  /// Zum supaya bulatan ini berpecah, atau null jika kedainya bertindih.
  double? expandedZoom(double zoom, Size size, EdgeInsets covered) {
    if (zoom >= maxZoom - .5) return null;
    // Satu petak: pelayan akan memecahkannya apabila lebih dekat.
    if (marks.length == 1) return math.min(zoom + 2, maxZoom);
    var west = double.infinity, east = double.negativeInfinity;
    var north = double.infinity, south = double.negativeInfinity;
    for (final m in marks) {
      final p = mapPixel(m.latitude, m.longitude, 0);
      west = math.min(west, p.x);
      east = math.max(east, p.x);
      north = math.min(north, p.y);
      south = math.max(south, p.y);
    }
    final whole = math.max(east - west, south - north) * math.pow(2, maxZoom);
    if (whole < 24) return null;
    final width = math.max(80.0, size.width - covered.horizontal) * .7;
    final height = math.max(80.0, size.height - covered.vertical) * .7;
    double fit(double span, double room) =>
        span <= 0 ? double.infinity : math.log(room / span) / math.ln2;
    final z = math.min(fit(east - west, width), fit(south - north, height));
    return math.min(z.clamp(zoom + 1, zoom + 4), maxZoom);
  }

  static const maxZoom = 18.0;
}

/// Jarak minimum antara bulatan, dalam piksel.
double _spacing(double zoom) => zoom < 15
    ? 54
    : zoom < 17
        ? 38
        : 24;

/// Menggabungkan tanda yang terlalu rapat pada zum ini. Kedai tidak pernah
/// hilang: jumlah semua kumpulan sama dengan jumlah semua tanda.
List<OwnDataGroup> groupMarks(List<OwnDataMark> marks, double zoom) {
  final gap = _spacing(zoom);
  var groups = [
    for (final m in marks)
      OwnDataGroup._([m], m.count, m.latitude, m.longitude),
  ];
  // Tengah kumpulan beralih selepas digabung, jadi ulang sehingga stabil.
  for (var round = 0; round < 4; round++) {
    final next = _merge(groups, zoom, gap);
    if (next.length == groups.length) return next;
    groups = next;
  }
  return groups;
}

List<OwnDataGroup> _merge(List<OwnDataGroup> groups, double zoom, double gap) {
  final at = [
    for (final g in groups) mapPixel(g.latitude, g.longitude, zoom),
  ];
  // Yang terbesar menarik jirannya; susunan tetap supaya peta tidak berkelip.
  final order = [for (var i = 0; i < groups.length; i++) i]..sort((a, b) {
      final byCount = groups[b].count.compareTo(groups[a].count);
      if (byCount != 0) return byCount;
      final byLat = groups[b].latitude.compareTo(groups[a].latitude);
      return byLat != 0
          ? byLat
          : groups[a].longitude.compareTo(groups[b].longitude);
    });
  final cells = <(int, int), List<int>>{};
  for (final i in order) {
    (cells[((at[i].x / gap).floor(), (at[i].y / gap).floor())] ??= []).add(i);
  }
  final taken = List.filled(groups.length, false);
  final out = <OwnDataGroup>[];
  for (final i in order) {
    if (taken[i]) continue;
    taken[i] = true;
    final together = [groups[i]];
    final cx = (at[i].x / gap).floor(), cy = (at[i].y / gap).floor();
    for (var x = cx - 1; x <= cx + 1; x++) {
      for (var y = cy - 1; y <= cy + 1; y++) {
        for (final j in cells[(x, y)] ?? const <int>[]) {
          if (taken[j]) continue;
          final dx = at[i].x - at[j].x, dy = at[i].y - at[j].y;
          if (dx * dx + dy * dy > gap * gap) continue;
          taken[j] = true;
          together.add(groups[j]);
        }
      }
    }
    if (together.length == 1) {
      out.add(groups[i]);
      continue;
    }
    var count = 0, lat = 0.0, lng = 0.0;
    for (final g in together) {
      count += g.count;
      lat += g.latitude * g.count;
      lng += g.longitude * g.count;
    }
    out.add(
      OwnDataGroup._(
        [for (final g in together) ...g.marks],
        count,
        lat / count,
        lng / count,
      ),
    );
  }
  return out;
}

/// Jejari bulatan bernombor mengikut bilangan kedai di dalamnya.
const ownDataGroupRadii = <(int from, double radius)>[
  (0, 17),
  (10, 20),
  (100, 24),
  (1000, 28),
];

/// Tengah gambar pin berada sejauh ini di atas titik kedainya.
const ownDataPinCentre = 34.0;

/// Apa yang diketuk pada peta. Dikira sendiri kerana enjin peta mengabaikan
/// ketukan pin selagi jubin petanya belum habis dimuat, iaitu pada talian
/// perlahan. Jika bertindih, yang tengahnya paling dekat dengan jari dipilih.
OwnDataGroup? tappedGroup(
  Iterable<OwnDataGroup> groups,
  double lat,
  double lng,
  double zoom,
) {
  final tap = mapPixel(lat, lng, zoom);
  OwnDataGroup? best;
  var least = double.infinity;
  for (final g in groups) {
    final at = mapPixel(g.latitude, g.longitude, zoom);
    final dx = tap.x - at.x, dy = tap.y - at.y;
    double from(double up) => math.sqrt(dx * dx + math.pow(dy + up, 2));
    double score;
    if (g.count > 1) {
      final radius = ownDataGroupRadii.lastWhere((r) => g.count >= r.$1).$2 + 6;
      score = from(0) / radius;
    } else if (g.marks.single.name == null) {
      score = from(0) / 22;
    } else {
      score = from(ownDataPinCentre) / 26;
      if (score > 1 && from(0) <= 18) score = 1;
      // Nama di bawah pin juga boleh diketuk, jika tiada pin lain di situ.
      if (score > 1 && dx.abs() <= 40 && dy > 0 && dy <= 28) {
        score = 2 + dy / 28;
        if (zoom >= ownDataNamesFrom && score < least) {
          best = g;
          least = score;
        }
        continue;
      }
    }
    if (score <= 1 && score < least) {
      best = g;
      least = score;
    }
  }
  return best;
}

/// Nama kedai ditulis di bawah pin mulai zum ini.
const ownDataNamesFrom = 15.5;

/// 1,430 — koma ribuan sama dalam semua bahasa aplikasi.
String formatCount(int n) => n
    .toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// Muat di dalam bulatan: 1,430 atau 44.5k.
String shortCount(int n) => n < 10000
    ? formatCount(n)
    : n < 100000
        ? '${(n / 1000).toStringAsFixed(1)}k'
        : '${(n / 1000).round()}k';
