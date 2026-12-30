import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Masa bagi satu spin: berputar bebas sementara menunggu kedai, kemudian
/// perlahan dan mendarat tepat pada kedai yang dipilih.
class SpinClock extends ChangeNotifier {
  SpinClock({this.landFor = 1.35});

  /// Tempoh mendarat, dalam saat.
  final double landFor;

  double _now = 0;
  double get now => _now;

  double? _landFrom;
  double? get landFrom => _landFrom;
  bool get landing => _landFrom != null;

  /// 0 semasa berputar bebas, 1 apabila sudah berhenti.
  double get land =>
      _landFrom == null ? 0 : ((_now - _landFrom!) / landFor).clamp(0.0, 1.0);

  set now(double seconds) {
    if (seconds == _now) return;
    _now = seconds;
    notifyListeners();
  }

  void startLanding() {
    if (landing) return;
    _landFrom = _now;
    notifyListeners();
  }

  /// Terus ke keadaan berhenti.
  void finish() {
    _landFrom = (_landFrom ?? _now) - landFor;
    notifyListeners();
  }
}

/// Kedudukan sesuatu yang berpusing: bermula perlahan, laju tetap, kemudian
/// berhenti tepat pada [target] (modulo [period]) tanpa tersentak.
double spinPosition(
  SpinClock clock, {
  required double speed,
  required double period,
  double target = 0,
}) {
  const ramp = 0.22;
  double at(double t) => speed * (t - ramp * (1 - math.exp(-t / ramp)));
  final from = clock.landFrom;
  if (from == null) return at(clock.now);
  final start = at(math.max(0, from));
  final velocity = speed * (1 - math.exp(-math.max(0, from) / ramp));
  // Jarak paling pendek yang boleh dilalui sambil perlahan dengan lancar.
  final least = velocity * clock.landFor / 3;
  final rest = (target - start - least) % period;
  final distance = least + rest;
  if (distance < 1e-9) return start;
  // Lengkung kubik: kelajuan awal sama dengan kelajuan putaran, akhirnya sifar.
  final x = clock.land, m = velocity * clock.landFor / distance;
  final eased = m * x * (1 - x) * (1 - x) + x * x * (3 - 2 * x);
  return start + distance * eased;
}

/// Bahagian [x] yang jatuh antara [a] dan [b], 0 hingga 1.
double spinPart(double x, double a, double b) =>
    ((x - a) / (b - a)).clamp(0.0, 1.0);
