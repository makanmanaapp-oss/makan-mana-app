/// Jumlah satu gerakan ("4 x 12 setiap kaki", "20-30 min", "4 set").
///
/// Teks jumlah sudah diterjemah dengan nombor yang sama dalam empat bahasa.
/// Kelas ini membaca nombor itu supaya jumlah boleh dilaraskan tanpa teks
/// baharu: [apply] menukar nombornya sahaja.
class WorkoutDose {
  const WorkoutDose._({
    required this.sets,
    required this.amount,
    required this.unit,
    required this.perSide,
    this.amountMax,
  });

  /// 0 = tiada set (satu tempoh berterusan).
  final int sets;
  final int amount;
  final int? amountMax;

  /// reps | sec | min | metre | km | sets | none
  final String unit;
  final bool perSide;

  static final _pair = RegExp(r'(\d+)([^\dx×]*[x×]\D*)(\d+)(?:-(\d+))?');
  static final _span = RegExp(r'(\d+)(?:-(\d+))?');

  /// Baca teks kanonik (Bahasa Melayu).
  factory WorkoutDose.parse(String detail) {
    final side = RegExp('setiap (sisi|kaki|lutut)').hasMatch(detail);
    final p = _pair.firstMatch(detail);
    if (p != null) {
      final after = detail.substring(p.end).trimLeft();
      return WorkoutDose._(
        sets: int.parse(p.group(1)!),
        amount: int.parse(p.group(3)!),
        amountMax: int.tryParse(p.group(4) ?? ''),
        unit: after.startsWith('saat')
            ? 'sec'
            : after.startsWith('min')
                ? 'min'
                : after.startsWith('km')
                    ? 'km'
                    : RegExp(r'^m(eter)?\b').hasMatch(after)
                        ? 'metre'
                        : 'reps',
        perSide: side,
      );
    }
    final s = _span.firstMatch(detail);
    if (s != null) {
      final before = detail.substring(0, s.start).trim();
      final after = detail.substring(s.end).trimLeft();
      final starts = before.isEmpty || before.endsWith('-');
      if (starts && after.startsWith('min')) {
        return WorkoutDose._(
          sets: 0,
          amount: int.parse(s.group(1)!),
          amountMax: int.tryParse(s.group(2) ?? ''),
          unit: 'min',
          perSide: false,
        );
      }
      if (starts && after.startsWith('set')) {
        return WorkoutDose._(
            sets: int.parse(s.group(1)!), amount: 0, unit: 'sets', perSide: false);
      }
    }
    return const WorkoutDose._(sets: 0, amount: 0, unit: 'none', perSide: false);
  }

  bool get isContinuous => sets == 0 && unit == 'min';
  bool get adjustable => unit != 'none';

  WorkoutDose copyWith({int? sets, int? amount}) => WorkoutDose._(
        sets: sets ?? this.sets,
        amount: amount ?? this.amount,
        amountMax: amount == null ? amountMax : null,
        unit: unit,
        perSide: perSide,
      );

  /// Anggaran minit termasuk rehat antara set.
  double get minutes {
    final mid = amountMax == null ? amount : (amount + amountMax!) / 2;
    final sides = perSide ? 2 : 1;
    return switch (unit) {
      'reps' => sets * (mid * sides * 3 + 50) / 60,
      'sec' => sets * (mid * sides + 30) / 60,
      'min' => sets == 0 ? mid.toDouble() : sets * (mid + 1),
      // Lari dan renang sehingga 100 m, kemudian 400 m.
      'metre' => sets * (mid <= 45 ? 75 : mid * 0.42 + 70) / 60,
      'km' => sets * (mid * 6 + 2),
      'sets' => sets * 1.75,
      _ => 0,
    };
  }

  /// Letak nombor ini ke dalam teks yang sudah diterjemah.
  String apply(String text) {
    if (unit == 'none') return text;
    if (sets > 0 && unit != 'sets') {
      final m = _pair.firstMatch(text);
      if (m == null) return text;
      final top = amountMax == null ? '' : '-$amountMax';
      return text.replaceRange(
          m.start, m.end, '$sets${m.group(2)}$amount$top');
    }
    final m = _span.firstMatch(text);
    if (m == null) return text;
    final value = unit == 'sets'
        ? '$sets'
        : '$amount${amountMax == null ? '' : '-$amountMax'}';
    return text.replaceRange(m.start, m.end, value);
  }
}
