import '../../app/localization/app_localizations.dart';

/// Ayat jurulatih yang belum diterjemah: kunci dan nilainya sahaja, supaya
/// logik boleh diuji dan bahasa boleh ditukar pada bila-bila masa.
class CoachText {
  const CoachText(this.key, [this.args = const {}]);

  final String key;
  final Map<String, Object> args;

  /// Nilai yang juga [CoachText] diterjemah dahulu.
  String of(AppLocalizations l) {
    var out = l.t(key);
    args.forEach((name, value) {
      out = out.replaceAll(
          '{$name}', value is CoachText ? value.of(l) : '$value');
    });
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is CoachText && '$other' == toString();

  @override
  int get hashCode => toString().hashCode;

  @override
  String toString() => args.isEmpty ? key : '$key$args';
}

/// Ayat laporan: [CoachText], atau teks biasa. Kosong menjadi null.
String? coachLine(AppLocalizations l, Object? value) => switch (value) {
      final CoachText t => t.of(l),
      final String s when s.isNotEmpty => s,
      _ => null,
    };

/// 12500 -> 12,500.
String coachNumber(num n) => n
    .round()
    .toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
