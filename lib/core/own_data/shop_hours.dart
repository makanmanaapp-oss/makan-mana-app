import 'own_data_place.dart';

/// Satu tempoh buka, dalam minit dari tengah malam. `close` boleh melepasi
/// 1440: 18:00–02:00 ialah (1080, 1560).
typedef OpenSpan = ({int open, int close});

const dayMinutes = 1440;

/// Waktu operasi seminggu, Isnin dahulu. Setiap hari ialah null (tidak
/// diketahui), kosong (tutup) atau senarai tempoh buka.
class ShopHours {
  const ShopHours({
    required this.days,
    required this.origin,
    required this.answers,
  });

  final List<List<OpenSpan>?> days;

  final HoursOrigin origin;

  /// Berapa orang sudah menjawab, termasuk yang belum sepadan.
  final int answers;

  bool get known => days.any((d) => d != null);

  factory ShopHours.fromJson(Map<String, dynamic> row) {
    Never invalid() =>
        throw const OwnDataException(OwnDataProblem.invalidResponse);
    final origin = HoursOrigin.values.asNameMap()[row['origin']],
        answers = row['answers'];
    if (origin == null || answers is! int) invalid();
    return ShopHours(
      origin: origin,
      answers: answers,
      days: parseDays(row['hours']),
    );
  }

  static List<List<OpenSpan>?> parseDays(Object? hours) {
    Never invalid() =>
        throw const OwnDataException(OwnDataProblem.invalidResponse);
    if (hours is! List || hours.length != 7) invalid();
    return [
      for (final day in hours)
        if (day == null)
          null
        else if (day is List)
          [
            for (final span in day)
              if (span case [final int open, final int close]
                  when open >= 0 &&
                      open < dayMinutes &&
                      close > open &&
                      close - open <= dayMinutes)
                (open: open, close: close)
              else
                invalid(),
          ]
        else
          invalid(),
    ];
  }

  static List<Object?> daysToJson(List<List<OpenSpan>?> days) => [
        for (final day in days)
          day == null
              ? null
              : [
                  for (final s in day) [s.open, s.close]
                ],
      ];

  /// Keadaan pada masa ini. Semua kedai berada di Malaysia (UTC+8), jadi jam
  /// telefon di zon lain tidak mengubahnya.
  ShopHoursNow at(DateTime now) {
    final my = now.toUtc().add(const Duration(hours: 8));
    final today = my.weekday - 1, minute = my.hour * 60 + my.minute;
    // Masih buka dari malam semalam.
    for (final s in days[(today + 6) % 7] ?? const <OpenSpan>[]) {
      if (minute + dayMinutes < s.close) {
        return (state: ShopState.open, time: s.close - dayMinutes, day: today);
      }
    }
    final spans = days[today];
    if (spans == null) return (state: ShopState.unknown, time: null, day: null);
    for (final s in spans) {
      if (minute < s.open) {
        return (state: ShopState.closed, time: s.open, day: today);
      }
      if (minute < s.close) {
        return s.close - s.open == dayMinutes
            ? (state: ShopState.open, time: null, day: today)
            : (state: ShopState.open, time: s.close % dayMinutes, day: today);
      }
    }
    // Buka semula bila? Berhenti pada hari yang tidak diketahui.
    for (var i = 1; i < 7; i++) {
      final day = (today + i) % 7, next = days[day];
      if (next == null) break;
      if (next.isNotEmpty) {
        return (state: ShopState.closed, time: next.first.open, day: day);
      }
    }
    return (state: ShopState.closed, time: null, day: null);
  }
}

/// Daripada siapa: jawapan pengguna, laman rasmi kedai, atau disemak MakanMana.
enum HoursOrigin { community, website, openstreetmap, makanmana }

enum ShopState { open, closed, unknown }

/// Bila buka, [time] ialah masa tutup (null = 24 jam). Bila tutup, [time] dan
/// [day] ialah masa buka seterusnya, jika diketahui.
typedef ShopHoursNow = ({ShopState state, int? time, int? day});
