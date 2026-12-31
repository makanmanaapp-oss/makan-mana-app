import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Gambar di tengah badge. Dilukis dalam app: tiada fail gambar dan tajam pada
/// sebarang saiz, sama seperti avatar makanan.
enum BadgeArt {
  kakiMakan(Color(0xFFFFD9A0)),
  kelawarMakan(Color(0xFF3B3A78)),
  ayamBerkokok(Color(0xFFFFE27A)),
  tunaiJanji(Color(0xFFCBEDD2)),
  penjejakGerai(Color(0xFFC9E6FF)),
  lidahJujur(Color(0xFFFFCAC7)),
  kameraDulu(Color(0xFFBDEBE8)),
  kataOrangSedap(Color(0xFFFFD3E6)),
  rajinSembang(Color(0xFFE4D3FF)),
  adilTongTong(Color(0xFFFFE0C2)),
  ikutTakdir(Color(0xFFD5E8C4)),
  jimatBijak(Color(0xFFCFE3FF)),

  /// Badge khas: satu KPI sahaja, 1,000 ulasan.
  sifuSeribu(Color(0xFF55309A));

  const BadgeArt(this.backdrop);
  final Color backdrop;
}

/// Tahap badge: gangsa, perak, dan emas bermahkota. [locked] belum diperoleh,
/// dan [khas] untuk badge khas: permata biru, daun emas dan "1000".
enum BadgeTier {
  locked([Color(0xFFE3E3E3), Color(0xFFC6C6C8), Color(0xFFABABAF)]),
  pemula([Color(0xFFF3C29A), Color(0xFFCF8A55), Color(0xFF9A5B2F)]),
  pertengahan([Color(0xFFF7FAFC), Color(0xFFBCC7D1), Color(0xFF7E8C99)]),
  legend([Color(0xFFFFEFA6), Color(0xFFF4C033), Color(0xFFBD8512)]),
  khas([Color(0xFFE2FBFF), Color(0xFF6CCBEB), Color(0xFF20649B)]);

  const BadgeTier(this.metal);
  final List<Color> metal;
}

class FoodBadge extends StatelessWidget {
  const FoodBadge({
    super.key,
    required this.art,
    required this.tier,
    this.size = 96,
    this.semanticLabel,
  });

  final BadgeArt art;
  final BadgeTier tier;
  final double size;
  final String? semanticLabel;

  /// Kelabu penuh, untuk badge yang belum diperoleh.
  static const _grey = ColorFilter.matrix(<double>[
    .2126, .7152, .0722, 0, 8, //
    .2126, .7152, .0722, 0, 8,
    .2126, .7152, .0722, 0, 8,
    0, 0, 0, .72, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(
      size: Size.square(size),
      painter: _BadgePainter(art, tier),
    );
    return Semantics(
      image: true,
      label: semanticLabel,
      child: SizedBox.square(
        dimension: size,
        child: tier == BadgeTier.locked
            ? ColorFiltered(colorFilter: _grey, child: paint)
            : paint,
      ),
    );
  }
}

const _ink = Color(0xFF3A2A22);
const _white = Color(0xFFFFFFFF);
const _red = Color(0xFFE83A32);
const _blush = Color(0x66FF6F6F);

class _BadgePainter extends CustomPainter {
  const _BadgePainter(this.art, this.tier);
  final BadgeArt art;
  final BadgeTier tier;

  Paint _f(Color c) => Paint()
    ..color = c
    ..isAntiAlias = true;
  Paint _s(Color c, double w) => _f(c)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Tepi beralun seperti kuih.
  Path _scallop(Offset c, double r, double wave, int n) {
    final p = Path();
    const steps = 240;
    for (var i = 0; i <= steps; i++) {
      final a = i / steps * math.pi * 2;
      final d = r + wave * math.cos(a * n);
      final o = c + Offset(math.cos(a), math.sin(a)) * d;
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  Path _star(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final o = c + Offset(math.cos(a), math.sin(a)) * (i.isEven ? r : r * .46);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  Path _heart(Offset c, double r) => Path()
    ..moveTo(c.dx, c.dy + r * .95)
    ..cubicTo(c.dx - r * 1.6, c.dy - r * .1, c.dx - r * .85, c.dy - r * 1.25,
        c.dx, c.dy - r * .4)
    ..cubicTo(c.dx + r * .85, c.dy - r * 1.25, c.dx + r * 1.6, c.dy - r * .1,
        c.dx, c.dy + r * .95)
    ..close();

  void _face(Canvas canvas, Offset c,
      {double gap = 7,
      double eye = 1.9,
      Color color = _ink,
      double mouth = 3}) {
    for (final side in [-1, 1]) {
      final e = c.translate(gap * side, 0);
      canvas
        ..drawCircle(e, eye, _f(color))
        ..drawCircle(e.translate(-.6, -.7), eye * .35, _f(_white))
        ..drawOval(
            Rect.fromCenter(
                center: e.translate(2.6 * side, 4.4), width: 5, height: 2.8),
            _f(_blush));
    }
    canvas.drawArc(
        Rect.fromCenter(
            center: c.translate(0, 2.4), width: mouth * 2, height: mouth * 1.8),
        .15,
        math.pi - .3,
        false,
        _s(color, 1.4));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 100);
    // Legend dikecilkan sedikit supaya mahkota muat di atasnya.
    final crowned = tier == BadgeTier.legend || tier == BadgeTier.khas;
    if (crowned) {
      canvas
        ..translate(5.5, 10.4)
        ..scale(.89);
    }
    const c = Offset(50, 46);
    final [light, mid, dark] = tier.metal;

    if (tier == BadgeTier.khas) _laurel(canvas);
    // Bayang lembut di bawah pingat.
    canvas.drawPath(
        _scallop(c.translate(0, 3), 41, 1.7, 16),
        _f(const Color(0x33000000))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4));
    canvas.drawPath(_scallop(c, 41, 1.7, 16), _f(dark));
    canvas.drawPath(
        _scallop(c.translate(0, -1), 40, 1.7, 16),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, mid, light, mid],
            stops: const [0, .42, .6, 1],
          ).createShader(Rect.fromCircle(center: c, radius: 42)));
    canvas
      ..drawCircle(c, 34.6, _f(dark.withValues(alpha: .55)))
      ..drawCircle(c.translate(0, .8), 33.4, _f(art.backdrop));

    canvas
      ..save()
      ..clipPath(Path()
        ..addOval(Rect.fromCircle(center: c.translate(0, .8), radius: 33.4)));
    // Kilauan di latar.
    canvas.drawCircle(
        const Offset(36, 26), 30, _f(_white.withValues(alpha: .18)));
    _art(canvas);
    canvas.restore();

    _ribbon(canvas, light, mid, dark);
    if (crowned) {
      final [light, mid, dark] = BadgeTier.legend.metal;
      _crown(canvas, light, mid, dark);
    }
    canvas.restore();
  }

  /// Daun emas di kiri dan kanan badge khas.
  void _laurel(Canvas canvas) {
    const gold = Color(0xFFF4C033), edge = Color(0xFFBD8512);
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < 7; i++) {
        final a = math.pi / 2 - side * (.62 + i * .3);
        canvas
          ..save()
          ..translate(50 + math.cos(a) * 43.5, 46 + math.sin(a) * 43.5)
          ..rotate(a - side * (math.pi / 2 - .55));
        final leaf = Path()
          ..moveTo(-3, 0)
          ..quadraticBezierTo(3.5, -5.4, 11, 0)
          ..quadraticBezierTo(3.5, 5.4, -3, 0)
          ..close();
        canvas
          ..drawPath(leaf, _f(gold))
          ..drawPath(leaf, _s(edge, 1))
          ..restore();
      }
    }
  }

  void _crown(Canvas canvas, Color light, Color mid, Color dark) {
    Path shape(double grow) => Path()
      ..moveTo(33 - grow, 9 + grow)
      ..lineTo(29.5 - grow, -7 - grow)
      ..lineTo(41, -.5 - grow)
      ..lineTo(50, -10.4 - grow * 1.4)
      ..lineTo(59, -.5 - grow)
      ..lineTo(70.5 + grow, -7 - grow)
      ..lineTo(67 + grow, 9 + grow)
      ..quadraticBezierTo(50, 5 + grow, 33 - grow, 9 + grow)
      ..close();
    canvas
      ..drawPath(shape(1.3), _f(dark))
      ..drawPath(
          shape(0),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [light, mid],
            ).createShader(const Rect.fromLTRB(29, -10, 71, 9)));
    for (final (o, r, color) in const [
      (Offset(50, 1.6), 2.7, _red),
      (Offset(38.6, 3.4), 1.9, Color(0xFF2F8FD8)),
      (Offset(61.4, 3.4), 1.9, Color(0xFF2F8FD8)),
    ]) {
      canvas
        ..drawCircle(o, r, _f(color))
        ..drawCircle(o.translate(-r * .3, -r * .35), r * .32, _f(_white));
    }
  }

  /// Reben dengan satu hingga tiga bintang: tahap boleh dibaca tanpa warna.
  void _ribbon(Canvas canvas, Color light, Color mid, Color dark) {
    final stars = tier.index;
    final (cloth, fold) = switch (tier) {
      BadgeTier.locked => (mid, dark),
      BadgeTier.legend || BadgeTier.khas => (
          const Color(0xFF4B2A7B),
          const Color(0xFF2F1752)
        ),
      _ => (_red, const Color(0xFFB4211B)),
    };
    for (final side in [-1.0, 1.0]) {
      double x(double v) => 50 + v * side;
      canvas.drawPath(
          Path()
            ..moveTo(x(20), 80)
            ..lineTo(x(35), 80)
            ..lineTo(x(30.5), 86.5)
            ..lineTo(x(35), 93)
            ..lineTo(x(20), 93)
            ..close(),
          _f(fold));
    }
    final band = RRect.fromRectAndRadius(
        const Rect.fromLTRB(24, 76.5, 76, 90.5), const Radius.circular(4));
    canvas
      ..drawRRect(band, _f(cloth))
      ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(26, 77.6, 74, 79.4),
              const Radius.circular(1)),
          _f(_white.withValues(alpha: .28)));
    if (stars == 0) {
      // Mangga kecil.
      canvas
        ..drawArc(const Rect.fromLTRB(46.6, 78.2, 53.4, 86), math.pi, math.pi,
            false, _s(_white, 1.7))
        ..drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTRB(44.8, 82, 55.2, 88.6),
                const Radius.circular(1.6)),
            _f(_white));
      return;
    }
    if (tier == BadgeTier.khas) {
      final gold = _s(const Color(0xFFFFE27A), 2.1);
      canvas
        ..drawLine(const Offset(36.4, 81.4), const Offset(38.6, 80.4), gold)
        ..drawLine(const Offset(38.6, 80.4), const Offset(38.6, 87.6), gold);
      for (final x in [46.4, 55.0, 63.6]) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset(x, 84), width: 4.8, height: 7.2),
                const Radius.circular(2.4)),
            gold);
      }
      return;
    }
    for (var i = 0; i < 3; i++) {
      canvas.drawPath(
          _star(Offset(50 + (i - 1) * 12, 83.9), 4.5),
          _f(i < stars
              ? const Color(0xFFFFE27A)
              : _white.withValues(alpha: .26)));
    }
  }

  void _art(Canvas canvas) {
    switch (art) {
      case BadgeArt.kakiMakan:
        _plateWalker(canvas);
      case BadgeArt.kelawarMakan:
        _bat(canvas);
      case BadgeArt.ayamBerkokok:
        _rooster(canvas);
      case BadgeArt.tunaiJanji:
        _bookmark(canvas);
      case BadgeArt.penjejakGerai:
        _stall(canvas);
      case BadgeArt.lidahJujur:
        _tongue(canvas);
      case BadgeArt.kameraDulu:
        _camera(canvas);
      case BadgeArt.kataOrangSedap:
        _love(canvas);
      case BadgeArt.rajinSembang:
        _chat(canvas);
      case BadgeArt.adilTongTong:
        _share(canvas);
      case BadgeArt.ikutTakdir:
        _wheel(canvas);
      case BadgeArt.jimatBijak:
        _coinJar(canvas);
      case BadgeArt.sifuSeribu:
        _reviewMaster(canvas);
    }
  }

  /// Bintang ulasan yang memegang pensel, dengan sinar di belakangnya.
  void _reviewMaster(Canvas canvas) {
    const c = Offset(50, 46);
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy)
            ..lineTo(c.dx + math.cos(a) * 40, c.dy + math.sin(a) * 40)
            ..lineTo(
                c.dx + math.cos(a + .26) * 40, c.dy + math.sin(a + .26) * 40)
            ..close(),
          _f(const Color(0xFF7A52C7)));
    }
    for (final (o, r) in const [
      (Offset(26, 32), 2.6),
      (Offset(75, 28), 3.0),
      (Offset(24, 58), 2.0),
    ]) {
      canvas.drawPath(_star(o, r), _f(const Color(0xFFFFE9A8)));
    }
    // Bintang gemuk: garisan luar yang tebal membulatkan bucunya.
    final star = _star(const Offset(48, 45), 21);
    canvas
      ..drawPath(star, _s(const Color(0xFFBD8512), 9.5))
      ..drawPath(star, _s(const Color(0xFFFFC93C), 7))
      ..drawPath(star, _f(const Color(0xFFFFC93C)))
      ..drawPath(_star(const Offset(47, 43), 11),
          _f(const Color(0xFFFFE27A).withValues(alpha: .55)));
    _face(canvas, const Offset(48, 44), gap: 6.4, eye: 2.2, mouth: 3.6);
    // Pensel.
    canvas
      ..save()
      ..translate(68, 55)
      ..rotate(.5);
    const body = Rect.fromLTRB(-3.6, -17, 3.6, 7);
    canvas
      ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(-3.6, -21.5, 3.6, -15),
              const Radius.circular(2.4)),
          _f(const Color(0xFFFF9CB0)))
      ..drawRect(body, _f(_red))
      ..drawRect(const Rect.fromLTRB(-3.6, -17, -1.2, 7),
          _f(_white.withValues(alpha: .3)))
      ..drawRect(const Rect.fromLTRB(-3.6, -17.4, 3.6, -15),
          _f(const Color(0xFFD5DCE3)))
      ..drawPath(
          Path()
            ..moveTo(-3.6, 7)
            ..lineTo(3.6, 7)
            ..lineTo(0, 15)
            ..close(),
          _f(const Color(0xFFFFE3BF)))
      ..drawPath(
          Path()
            ..moveTo(-1.5, 11.6)
            ..lineTo(1.5, 11.6)
            ..lineTo(0, 15)
            ..close(),
          _f(_ink))
      ..restore()
      ..drawCircle(const Offset(64.5, 53.5), 3.8, _f(const Color(0xFFFFC93C)))
      ..drawCircle(
          const Offset(64.5, 53.5), 3.8, _s(const Color(0xFFBD8512), 1.1));
  }

  /// Mangkuk nasi yang berjalan.
  void _plateWalker(Canvas canvas) {
    for (final (x, foot) in [(42.0, 38.5), (58.0, 61.0)]) {
      canvas
        ..drawLine(Offset(x, 60), Offset(x, 69), _s(_ink, 2.2))
        ..drawOval(
            Rect.fromCenter(center: Offset(foot + 1, 70), width: 11, height: 5),
            _f(_red));
    }
    canvas
      ..drawOval(const Rect.fromLTRB(31, 23, 69, 55), _f(_white))
      ..drawCircle(const Offset(60, 31), 6.5, _f(_white))
      ..drawCircle(const Offset(61, 31), 3.4, _f(const Color(0xFFFFB52E)))
      ..drawOval(
          const Rect.fromLTRB(37, 25, 47, 31), _f(const Color(0xFFC8371F)))
      ..drawOval(
          const Rect.fromLTRB(46, 21.5, 55, 28), _f(const Color(0xFF6BBF59)));
    canvas
      ..drawPath(
          Path()
            ..moveTo(26, 41)
            ..lineTo(74, 41)
            ..quadraticBezierTo(72, 63, 50, 63)
            ..quadraticBezierTo(28, 63, 26, 41)
            ..close(),
          _f(const Color(0xFF2F8FD8)))
      ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(24.5, 38.6, 75.5, 43.4),
              const Radius.circular(2.4)),
          _f(const Color(0xFF66B6F0)));
    _face(canvas, const Offset(50, 50), color: _white);
  }

  /// Kelawar di bawah bulan sabit.
  void _bat(Canvas canvas) {
    canvas
      ..drawCircle(const Offset(50, 44), 25, _f(const Color(0xFFFFE9A8)))
      ..drawCircle(const Offset(40, 34), 3.6, _f(const Color(0xFFF3D27C)))
      ..drawCircle(const Offset(63, 55), 2.6, _f(const Color(0xFFF3D27C)));
    for (final o in const [Offset(23, 30), Offset(78, 34), Offset(76, 62)]) {
      canvas.drawPath(_star(o, 2.6), _f(const Color(0xFFFFE9A8)));
    }
    const body = Color(0xFF5C4B9B), wing = Color(0xFF7B69BD);
    for (final s in [-1.0, 1.0]) {
      double x(double v) => 50 + v * s;
      canvas
        ..drawPath(
            Path()
              ..moveTo(x(8), 44)
              ..quadraticBezierTo(x(18), 30, x(33), 37)
              ..quadraticBezierTo(x(29), 43, x(31), 51)
              ..quadraticBezierTo(x(25), 47, x(21), 54)
              ..quadraticBezierTo(x(16), 49, x(9), 56)
              ..close(),
            _f(wing))
        ..drawPath(
            Path()
              ..moveTo(x(3), 37)
              ..lineTo(x(10.5), 26)
              ..lineTo(x(12.5), 41)
              ..close(),
            _f(body))
        ..drawOval(
            Rect.fromCenter(center: Offset(x(4.6), 65), width: 6, height: 4),
            _f(const Color(0xFFFFB52E)));
    }
    canvas
      ..drawOval(const Rect.fromLTRB(36, 33, 64, 66), _f(body))
      ..drawOval(const Rect.fromLTRB(41.5, 50, 58.5, 65), _f(wing));
    for (final s in [-1.0, 1.0]) {
      canvas
        ..drawCircle(Offset(50 + 5.6 * s, 44), 4.4, _f(_white))
        ..drawCircle(Offset(50 + 5 * s, 44.4), 2.2, _f(_ink))
        ..drawPath(
            Path()
              ..moveTo(50 + 1.4 * s, 52.2)
              ..lineTo(50 + 4 * s, 51.4)
              ..lineTo(50 + 2.8 * s, 55)
              ..close(),
            _f(_white));
    }
    canvas.drawArc(const Rect.fromLTRB(44.6, 46.6, 55.4, 52.4), .1,
        math.pi - .2, false, _s(_ink, 1.3));
  }

  void _rooster(Canvas canvas) {
    // Matahari terbit.
    const sun = Offset(50, 66);
    for (var i = 0; i <= 8; i++) {
      final a = math.pi + i * math.pi / 8;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
          sun + d * 33, sun + d * 40, _s(const Color(0xFFF59A23), 2.6));
    }
    canvas.drawCircle(sun, 29, _f(const Color(0xFFFFB84D)));
    canvas
      ..drawCircle(const Offset(43, 27), 5, _f(_red))
      ..drawCircle(const Offset(50, 24), 6, _f(_red))
      ..drawCircle(const Offset(57, 27), 5, _f(_red))
      ..drawPath(
          Path()
            ..moveTo(34, 80)
            ..quadraticBezierTo(31, 28, 50, 28)
            ..quadraticBezierTo(69, 28, 66, 80)
            ..close(),
          _f(_white))
      ..drawPath(
          Path()
            ..moveTo(33.6, 66)
            ..lineTo(39, 60)
            ..lineTo(44.6, 66)
            ..lineTo(50, 60)
            ..lineTo(55.4, 66)
            ..lineTo(61, 60)
            ..lineTo(66.4, 66)
            ..lineTo(66, 82)
            ..lineTo(34, 82)
            ..close(),
          _f(const Color(0xFFD9803A)))
      ..drawOval(const Rect.fromLTRB(46.4, 50, 53.6, 61), _f(_red))
      ..drawPath(
          Path()
            ..moveTo(43, 45.5)
            ..quadraticBezierTo(50, 40, 57, 45.5)
            ..lineTo(50, 48)
            ..close(),
          _f(const Color(0xFFF59A23)))
      ..drawPath(
          Path()
            ..moveTo(44.6, 48.6)
            ..lineTo(50, 48)
            ..lineTo(55.4, 48.6)
            ..quadraticBezierTo(50, 56, 44.6, 48.6)
            ..close(),
          _f(const Color(0xFFD97706)));
    for (final s in [-1.0, 1.0]) {
      canvas
        ..drawCircle(Offset(50 + 7.4 * s, 38.6), 2.2, _f(_ink))
        ..drawCircle(Offset(50 + 7.4 * s - .7, 37.8), .8, _f(_white))
        ..drawOval(
            Rect.fromCenter(
                center: Offset(50 + 11 * s, 44), width: 5, height: 3),
            _f(_blush));
    }
  }

  void _bookmark(Canvas canvas) {
    canvas
      ..drawPath(
          Path()
            ..moveTo(34, 21)
            ..lineTo(66, 21)
            ..lineTo(66, 69)
            ..lineTo(50, 58)
            ..lineTo(34, 69)
            ..close(),
          _s(const Color(0xFF1E8E52), 5))
      ..drawPath(
          Path()
            ..moveTo(34, 21)
            ..lineTo(66, 21)
            ..lineTo(66, 69)
            ..lineTo(50, 58)
            ..lineTo(34, 69)
            ..close(),
          _f(const Color(0xFF33B871)));
    _face(canvas, const Offset(50, 32), color: _white, gap: 6.4);
    canvas
      ..drawCircle(const Offset(63, 52), 11.6, _f(_white))
      ..drawCircle(const Offset(63, 52), 9.6, _f(const Color(0xFFFFB52E)))
      ..drawPath(
          Path()
            ..moveTo(58, 52.2)
            ..lineTo(61.8, 56)
            ..lineTo(68.4, 48.4),
          _s(_white, 3));
  }

  void _stall(Canvas canvas) {
    canvas
      ..drawRect(
          const Rect.fromLTRB(20, 66, 80, 82), _f(const Color(0xFF9CCB7A)))
      ..drawRect(
          const Rect.fromLTRB(31, 38, 34, 68), _f(const Color(0xFF9A6A3F)))
      ..drawRect(
          const Rect.fromLTRB(66, 38, 69, 68), _f(const Color(0xFF9A6A3F)))
      ..drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(28, 53, 72, 69), const Radius.circular(3)),
          _f(const Color(0xFFD79A5B)))
      ..drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(26, 51, 74, 55.6), const Radius.circular(2)),
          _f(const Color(0xFFF1BE82)));
    _face(canvas, const Offset(50, 60.5), gap: 6, eye: 1.7);
    // Periuk dan wap.
    canvas
      ..drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(43, 44, 57, 52), const Radius.circular(2.6)),
          _f(const Color(0xFF6D7680)))
      ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(41, 42.6, 59, 45.4),
              const Radius.circular(1.4)),
          _f(const Color(0xFF98A3AD)));
    // Payung berjalur.
    const w = 56 / 7;
    for (var i = 0; i < 7; i++) {
      final x = 22 + i * w;
      final color = i.isEven ? _red : _white;
      canvas.drawPath(
          Path()
            ..moveTo(28 + i * 44 / 7, 23)
            ..lineTo(28 + (i + 1) * 44 / 7, 23)
            ..lineTo(x + w, 37)
            ..arcToPoint(Offset(x, 37), radius: const Radius.circular(w / 2))
            ..close(),
          _f(color));
    }
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTRB(27, 20.6, 73, 24), const Radius.circular(1.7)),
        _f(const Color(0xFFB4211B)));
  }

  void _tongue(Canvas canvas) {
    canvas
      ..drawCircle(const Offset(50, 45), 23.5, _f(const Color(0xFFF2A93B)))
      ..drawCircle(const Offset(50, 44), 22.5, _f(const Color(0xFFFFC95C)));
    for (final s in [-1.0, 1.0]) {
      canvas
        ..drawCircle(Offset(50 + 8.6 * s, 38), 3, _f(_ink))
        ..drawCircle(Offset(50 + 8.6 * s - 1, 36.9), 1.1, _f(_white))
        ..drawOval(
            Rect.fromCenter(
                center: Offset(50 + 15.4 * s, 45), width: 7, height: 4),
            _f(_blush));
    }
    canvas
      ..drawPath(
          Path()
            ..moveTo(37.5, 47)
            ..quadraticBezierTo(50, 51, 62.5, 47)
            ..quadraticBezierTo(60, 61, 50, 61)
            ..quadraticBezierTo(40, 61, 37.5, 47)
            ..close(),
          _f(const Color(0xFF8E2A1F)))
      ..drawRRect(
          RRect.fromRectAndCorners(const Rect.fromLTRB(43, 53, 57, 72),
              bottomLeft: const Radius.circular(7),
              bottomRight: const Radius.circular(7),
              topLeft: const Radius.circular(5),
              topRight: const Radius.circular(5)),
          _f(const Color(0xFFFF7B86)))
      ..drawLine(const Offset(50, 56), const Offset(50, 64),
          _s(const Color(0xFFE25563), 1.5))
      ..drawPath(_star(const Offset(70, 27), 6.6), _f(_white))
      ..drawPath(_star(const Offset(70, 27), 5), _f(_red));
  }

  /// Kamera dengan telur mata sebagai kanta.
  void _camera(Canvas canvas) {
    canvas
      ..drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(41, 25, 59, 36), const Radius.circular(3.4)),
          _f(const Color(0xFF2B6E73)))
      ..drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(29, 26.6, 37, 33), const Radius.circular(2)),
          _f(_red))
      ..drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(24, 31, 76, 66), const Radius.circular(7.4)),
          _f(const Color(0xFF3A9199)))
      ..drawRect(
          const Rect.fromLTRB(24, 38, 76, 43), _f(const Color(0xFF2F7D84)))
      ..drawCircle(const Offset(69, 36), 2.2, _f(const Color(0xFFFFE27A)))
      ..drawCircle(const Offset(50, 49), 15.4, _f(const Color(0xFF235A5F)))
      ..drawPath(_scallop(const Offset(50, 49), 12, 1.1, 5), _f(_white))
      ..drawCircle(const Offset(50, 49.4), 6.8, _f(const Color(0xFFFFB52E)))
      ..drawCircle(const Offset(47.6, 46.8), 1.9, _f(const Color(0xFFFFE3A3)));
    canvas
      ..drawCircle(const Offset(48, 50), .9, _f(_ink))
      ..drawCircle(const Offset(52.4, 50), .9, _f(_ink))
      ..drawArc(const Rect.fromLTRB(48.4, 50, 52, 53), .2, math.pi - .4, false,
          _s(_ink, .9));
  }

  void _love(Canvas canvas) {
    canvas
      ..drawPath(_heart(const Offset(50, 47), 23), _f(const Color(0xFFC2233C)))
      ..drawPath(
          _heart(const Offset(50, 45.6), 22), _f(const Color(0xFFF0475E)))
      ..drawOval(
          const Rect.fromLTRB(34, 30, 43, 36), _f(const Color(0x66FFFFFF)));
    _face(canvas, const Offset(50, 45), color: _white, mouth: 4.4, eye: 2.2);
    for (final (o, r) in const [
      (Offset(28, 26), 4.4),
      (Offset(74, 27), 3.4),
      (Offset(75, 62), 4.2),
    ]) {
      canvas.drawPath(_heart(o, r), _f(const Color(0xFFFF8FA3)));
    }
  }

  void _chat(Canvas canvas) {
    void bubble(Rect r, Offset tail, Color color) => canvas
      ..drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(9)), _f(color))
      ..drawPath(
          Path()
            ..moveTo(tail.dx - 5, r.bottom - 3)
            ..lineTo(tail.dx + 5, r.bottom - 3)
            ..lineTo(tail.dx, tail.dy)
            ..close(),
          _f(color));
    bubble(const Rect.fromLTRB(41, 22, 78, 46), const Offset(69, 53),
        const Color(0xFFA88BE8));
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(Offset(53 + i * 7, 33), 2, _f(_white));
    }
    bubble(const Rect.fromLTRB(22, 37, 62, 64), const Offset(33, 72),
        const Color(0xFF6A47C4));
    _face(canvas, const Offset(42, 48), color: _white, mouth: 4, eye: 2.2);
  }

  /// Roti canai dibahagi empat, sama besar.
  void _share(Canvas canvas) {
    const colors = [
      Color(0xFFE9A94A),
      Color(0xFFF1BB62),
      Color(0xFFE9A94A),
      Color(0xFFF1BB62),
    ];
    canvas.drawOval(
        const Rect.fromLTRB(21, 24, 79, 74), _f(const Color(0xFFF7F9FB)));
    canvas.drawOval(
        const Rect.fromLTRB(21, 24, 79, 74), _s(const Color(0xFFC9D4DE), 1.6));
    for (var i = 0; i < 4; i++) {
      final a = -math.pi / 2 + i * math.pi / 2;
      final mid = a + math.pi / 4;
      final o =
          const Offset(50, 48) + Offset(math.cos(mid), math.sin(mid)) * 2.6;
      final r = Rect.fromCenter(center: o, width: 42, height: 38);
      canvas
        ..drawPath(
            Path()
              ..moveTo(o.dx, o.dy)
              ..arcTo(r, a, math.pi / 2, false)
              ..close(),
            _f(colors[i]))
        ..drawArc(r.deflate(1.4), a + .12, math.pi / 2 - .24, false,
            _s(const Color(0xFFB9741F), 2));
      final spot = o + Offset(math.cos(mid) * 11, math.sin(mid) * 10);
      canvas
        ..drawCircle(spot.translate(-2.4, -.8), 1.2, _f(_ink))
        ..drawCircle(spot.translate(2.4, -.8), 1.2, _f(_ink))
        ..drawArc(
            Rect.fromCenter(
                center: spot.translate(0, .8), width: 3.6, height: 3),
            .2,
            math.pi - .4,
            false,
            _s(_ink, 1));
    }
  }

  void _wheel(Canvas canvas) {
    const o = Offset(50, 47);
    const colors = [
      _red,
      Color(0xFFFFC94D),
      Color(0xFF33B871),
      Color(0xFF3E9BE0),
    ];
    canvas
      ..drawPath(
          Path()
            ..moveTo(42, 64)
            ..lineTo(58, 64)
            ..lineTo(64, 80)
            ..lineTo(36, 80)
            ..close(),
          _f(const Color(0xFF9A6A3F)))
      ..drawCircle(o, 25, _f(_ink))
      ..drawCircle(o, 23, _f(_white));
    for (var i = 0; i < 8; i++) {
      canvas.drawPath(
          Path()
            ..moveTo(o.dx, o.dy)
            ..arcTo(
                Rect.fromCircle(center: o, radius: 21.6),
                -math.pi / 2 - math.pi / 8 + i * math.pi / 4,
                math.pi / 4,
                false)
            ..close(),
          _f(colors[i % 4]));
    }
    canvas
      ..drawCircle(o, 10.6, _f(_ink))
      ..drawCircle(o, 9.2, _f(_white));
    _face(canvas, o.translate(0, -1.4), gap: 3.6, eye: 1.4, mouth: 2.2);
    canvas.drawPath(
        Path()
          ..moveTo(43.4, 17)
          ..lineTo(56.6, 17)
          ..lineTo(50, 29)
          ..close(),
        _f(_ink));
    canvas.drawPath(
        Path()
          ..moveTo(45.6, 18.2)
          ..lineTo(54.4, 18.2)
          ..lineTo(50, 26.4)
          ..close(),
        _f(const Color(0xFFFFC94D)));
  }

  /// Balang kaca berisi syiling.
  void _coinJar(Canvas canvas) {
    const gold = Color(0xFFFFC94D), edge = Color(0xFFBD8512);
    canvas
      ..drawCircle(const Offset(50, 21.4), 6.4, _f(edge))
      ..drawCircle(const Offset(50, 20.8), 5.8, _f(gold))
      ..drawPath(_star(const Offset(50, 20.8), 3.1), _f(edge));
    final glass = RRect.fromRectAndRadius(
        const Rect.fromLTRB(29, 34, 71, 71), const Radius.circular(10));
    canvas
      ..drawRRect(glass, _f(const Color(0xFFEAF6FF)))
      ..save()
      ..clipRRect(glass);
    for (final (x, y) in const [
      (33.0, 69.0), (43.0, 70.0), (54.0, 70.0), (65.0, 69.0), //
      (37.0, 62.5), (48.0, 63.5), (59.5, 62.5), (69.0, 61.5),
      (31.0, 60.5),
    ]) {
      canvas
        ..drawOval(
            Rect.fromCenter(center: Offset(x, y), width: 13, height: 9.4),
            _f(edge))
        ..drawOval(
            Rect.fromCenter(center: Offset(x, y - .9), width: 12, height: 8),
            _f(gold));
    }
    canvas
      ..restore()
      ..drawRRect(glass, _s(const Color(0xFF6BA6D6), 1.8))
      ..drawLine(
          const Offset(34.4, 41), const Offset(34.4, 52), _s(_white, 2.4))
      ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(27.5, 28.6, 72.5, 36),
              const Radius.circular(3)),
          _f(_red))
      ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(42, 30, 58, 32.4),
              const Radius.circular(1.2)),
          _f(const Color(0xFF7F1712)));
    _face(canvas, const Offset(50, 45.6));
  }

  @override
  bool shouldRepaint(_BadgePainter old) => old.art != art || old.tier != tier;
}
