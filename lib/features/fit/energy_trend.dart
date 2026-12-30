import 'dart:math' as math;

import 'fit_models.dart';
import 'workout_engine.dart' show daysBetween;

/// Tenaga dalam 1 kg perubahan berat badan. Anggaran biasa, bukan tepat.
const kKcalPerKg = 7700;

/// Syarat minimum sebelum app berani mencadangkan sasaran daripada rekod.
const kTrendDays = 28, kTrendFoodDays = 10, kTrendWeighIns = 4, kTrendSpan = 14;

/// Apa yang badan pengguna sebenarnya guna sehari, dianggar daripada makanan
/// yang direkod dan perubahan berat.
///
/// Kiraannya: tenaga diguna = purata makan − (perubahan berat sehari × 7,700).
/// Berat turun naik kerana air, jadi hasilnya DICAMPUR dengan formula: rekod
/// yang sedikit hanya mengubah sasaran sedikit, rekod yang banyak dan kemas
/// mengubahnya lebih.
class EnergyTrend {
  const EnergyTrend({
    required this.foodDays,
    required this.weighIns,
    required this.spanDays,
    this.averageIntake = 0,
    this.kgPerWeek = 0,
    this.formula = 0,
    this.estimate,
  });

  final int foodDays, weighIns, spanDays;
  final int averageIntake;

  /// Negatif = berat turun.
  final double kgPerWeek;

  /// Tenaga sehari ikut formula sahaja.
  final int formula;

  /// Tenaga sehari ikut badan pengguna; null = rekod belum cukup atau
  /// nombornya tidak masuk akal.
  final int? estimate;

  bool get enough =>
      foodDays >= kTrendFoodDays &&
      weighIns >= kTrendWeighIns &&
      spanDays >= kTrendSpan;

  /// Nisbah untuk disimpan dalam profil; kekal betul apabila berat berubah.
  double? get factor => estimate == null
      ? null
      : (estimate! / formula).clamp(kFactorMin, kFactorMax).toDouble();

  /// Cukup berbeza daripada yang dipakai sekarang untuk ditawarkan.
  bool worthChanging(double current) {
    final f = factor;
    return f != null && ((f - current) * formula).abs() >= 75;
  }
}

/// [days]: hari-hari sebelum hari ini. [weights]: berat yang ditimbang.
EnergyTrend readEnergyTrend({
  required FitnessProfile profile,
  required DateTime today,
  required List<(DateTime, DailyMetrics)> days,
  required List<(DateTime, double)> weights,
}) {
  final formula =
      NutritionTargets.fromProfile(profile.withEnergyFactor(1)).maintenance;
  final w = [
    for (final x in weights)
      if (daysBetween(x.$1, today) case final ago
          when ago >= 0 && ago <= kTrendDays && x.$2 > 0)
        (-ago.toDouble(), x.$2)
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final span = w.length < 2 ? 0 : (w.last.$1 - w.first.$1).round();

  // Hari yang hanya separuh direkod akan menjadikan sasaran terlalu rendah.
  final food = [
    for (final (day, m) in days)
      if (daysBetween(day, today) case final ago
          when ago > 0 && ago <= kTrendDays)
        if (m.mealCount >= 2 && m.caloriesIn >= math.max(800, formula * 0.5))
          m.caloriesIn
  ];
  final intake =
      food.isEmpty ? 0 : (food.reduce((a, b) => a + b) / food.length).round();
  final base = EnergyTrend(
    foodDays: food.length,
    weighIns: w.length,
    spanDays: span,
    averageIntake: intake,
    formula: formula,
  );
  if (!base.enough) return base;

  // Garis lurus terbaik melalui semua timbangan, bukan yang pertama lawan
  // yang terakhir.
  final n = w.length;
  final mx = w.fold(0.0, (s, p) => s + p.$1) / n;
  final my = w.fold(0.0, (s, p) => s + p.$2) / n;
  final sxx = w.fold(0.0, (s, p) => s + (p.$1 - mx) * (p.$1 - mx));
  final sxy = w.fold(0.0, (s, p) => s + (p.$1 - mx) * (p.$2 - my));
  final slope = sxy / sxx;
  final spread = math.sqrt(w.fold(
          0.0, (s, p) => s + math.pow(p.$2 - (my + slope * (p.$1 - mx)), 2)) /
      (n - 2));
  final measured = intake - slope * kKcalPerKg;

  // Sejauh mana timbangan boleh dipercayai, lawan ketepatan biasa formula.
  final doubt = math.max(spread, 0.5) * kKcalPerKg / math.sqrt(sxx);
  final prior = formula * 0.12;
  final trust = prior * prior / (prior * prior + doubt * doubt);
  final blended = formula + trust * (measured - formula);
  // Terlalu jauh daripada formula bermakna rekod tidak lengkap, bukan badan
  // yang luar biasa.
  final sensible = measured > formula * 0.6 && measured < formula * 1.5;

  return EnergyTrend(
    foodDays: base.foodDays,
    weighIns: base.weighIns,
    spanDays: base.spanDays,
    averageIntake: intake,
    kgPerWeek: slope * 7,
    formula: formula,
    estimate: sensible
        ? (blended.clamp(formula * kFactorMin, formula * kFactorMax) / 10)
                .round() *
            10
        : null,
  );
}
