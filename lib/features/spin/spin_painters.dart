import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/theme.dart' show kFontFamily, kFontFamilyFallback;
import '../../core/widgets/food_avatar.dart';
import 'spin_motion.dart';
import 'spin_shape.dart';

/// Satu kedai yang boleh terpilih.
typedef SpinShop = ({String name, AvatarFood food});

/// Semua yang dilukis oleh satu spin. [shops] pertama ialah kedai terpilih;
/// senarai ini kosong sementara pelayan belum menjawab.
class SpinScene {
  SpinScene({required this.colors, this.shops = const []});

  final SpinColors colors;
  final List<SpinShop> shops;

  static const _filler = [
    AvatarFood.nasiLemak,
    AvatarFood.mi,
    AvatarFood.burger,
    AvatarFood.satay,
    AvatarFood.tehTarik,
    AvatarFood.rotiCanai,
    AvatarFood.aisKacang,
    AvatarFood.karipap,
  ];

  AvatarFood food(int i) =>
      i < shops.length ? shops[i].food : _filler[i % _filler.length];

  String name(int i) => i < shops.length ? shops[i].name : '';

  final _texts = <(String, double, double, Color), TextPainter>{};

  /// Teks yang sudah disusun disimpan: menyusunnya semula pada setiap bingkai
  /// akan menyebabkan putaran tersekat.
  TextPainter text(String value, double size, double width,
          {required Color color,
          int lines = 1,
          TextAlign align = TextAlign.center}) =>
      _texts.putIfAbsent(
          (value, size, width, color),
          () => TextPainter(
                text: TextSpan(
                  text: value,
                  style: TextStyle(
                    fontFamily: kFontFamily,
                    fontFamilyFallback: kFontFamilyFallback,
                    fontSize: size,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                textAlign: align,
                textDirection: TextDirection.ltr,
                maxLines: lines,
                ellipsis: '…',
              )..layout(maxWidth: width));

  void dispose() {
    for (final t in _texts.values) {
      t.dispose();
    }
    _texts.clear();
  }

  static final _foods = <AvatarFood, ui.Picture>{};

  /// Watak tanpa latar, dilukis sekali dan dipakai semula.
  static void drawFood(Canvas canvas, AvatarFood food, Offset at, double size) {
    final picture = _foods.putIfAbsent(food, () {
      final recorder = ui.PictureRecorder();
      FoodAvatarPainter(
        FoodAvatarSpec(
            food: food, eyes: AvatarEyes.ceria, mouth: AvatarMouth.ketawa),
        backdrop: false,
      ).paint(Canvas(recorder), const Size.square(100));
      return recorder.endRecording();
    });
    canvas
      ..save()
      ..translate(at.dx - size / 2, at.dy - size / 2)
      ..scale(size / 100)
      ..drawPicture(picture)
      ..restore();
  }
}

CustomPainter spinPainter(SpinShape shape, SpinClock clock, SpinScene scene) =>
    switch (shape) {
      SpinShape.saji => _SajiPainter(clock, scene),
      SpinShape.roda => _RodaPainter(clock, scene),
      SpinShape.menu => _MenuPainter(clock, scene),
      SpinShape.kad => _KadPainter(clock, scene),
      SpinShape.radar => _RadarPainter(clock, scene),
      SpinShape.kotak => _KotakPainter(clock, scene),
      SpinShape.tehTarik => _TehTarikPainter(clock, scene),
    };

const _ink = Color(0xFF3A2216);
const _white = Color(0xFFFFFFFF);
const _cream = Color(0xFFFFF6E3);

/// Kepingan roda atau baris menu yang sedang berada di penunjuk; null bagi
/// bentuk yang tiada takuk.
int? spinNotch(SpinShape shape, SpinClock clock) => switch (shape) {
      SpinShape.roda =>
        (_RodaPainter.turnAt(clock) / _RodaPainter._arc + 0.5).floor(),
      SpinShape.menu =>
        (_MenuPainter.rollAt(clock) / _MenuPainter._row + 0.5).floor(),
      _ => null,
    };

/// Kanvas 300 x 300 untuk semua bentuk.
abstract class _SpinPainter extends CustomPainter {
  _SpinPainter(this.clock, this.scene) : super(repaint: clock);

  final SpinClock clock;
  final SpinScene scene;

  SpinColors get colors => scene.colors;
  double get t => clock.now;
  double get land => clock.land;

  void draw(Canvas c);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 300, size.height / 300);
    draw(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SpinPainter old) =>
      old.scene != scene || old.clock != clock;

  Paint fill(Color color) => Paint()..color = color;

  Paint line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width;

  Paint shade(Rect box, List<Color> tones) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: tones,
    ).createShader(box);

  void centered(Canvas c, TextPainter text, Offset at) =>
      text.paint(c, at - Offset(text.width / 2, text.height / 2));

  /// Watak terpilih melompat keluar pada [x] (0 hingga 1).
  void hero(Canvas c, Offset at, double size, double x) {
    if (x <= 0) return;
    final s = size * Curves.easeOutBack.transform(x);
    SpinScene.drawFood(c, scene.food(0), at, s);
  }

  /// Percikan apabila kedai ditemui.
  void sparks(Canvas c, Offset at, double x, {double reach = 130}) {
    if (x <= 0 || x >= 1) return;
    final tones = [
      colors.ring,
      colors.main,
      colors.deep,
      const Color(0xFFFFFFFF),
      const Color(0xFFFFC533),
    ];
    final out = Curves.easeOutCubic.transform(x);
    for (var i = 0; i < 22; i++) {
      final a = i * 2.39996, far = reach * (0.55 + (i % 5) * 0.11) * out;
      final o = at + Offset(math.cos(a) * far, math.sin(a) * far + 46 * x * x);
      final paint = fill(tones[i % tones.length].withValues(alpha: 1 - x * x));
      if (i.isEven) {
        c.drawCircle(o, 4.2 * (1 - x * 0.5), paint);
      } else {
        c
          ..save()
          ..translate(o.dx, o.dy)
          ..rotate(a + x * 6)
          ..drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromCenter(center: Offset.zero, width: 10, height: 5),
                  const Radius.circular(1.5)),
              paint)
          ..restore();
      }
    }
  }

  void shadow(Canvas c, Offset at, double width, [double strength = 0.22]) =>
      c.drawOval(
          Rect.fromCenter(center: at, width: width, height: width * 0.13),
          Paint()
            ..color = const Color(0xFF000000).withValues(alpha: strength)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
}

/// Tudung saji berputar, kemudian diangkat.
class _SajiPainter extends _SpinPainter {
  _SajiPainter(super.clock, super.scene);

  @override
  void draw(Canvas c) {
    final lift = Curves.easeInOutCubic.transform(spinPart(land, 0.3, 0.8));
    shadow(c, const Offset(150, 262), 236);
    c.drawOval(const Rect.fromLTRB(28, 214, 272, 266), fill(_white));
    c.drawOval(
        const Rect.fromLTRB(28, 212, 272, 260), fill(const Color(0xFFF1EDE4)));
    c.drawOval(const Rect.fromLTRB(56, 217, 244, 252), fill(_white));
    c.drawOval(const Rect.fromLTRB(56, 217, 244, 252),
        line(colors.main.withValues(alpha: 0.55), 3));
    hero(c, const Offset(150, 178), 150, spinPart(land, 0.45, 0.85));
    _steam(c, spinPart(land, 0.6, 1));
    // Tudung: goyang semasa berputar, naik dan hilang apabila mendarat.
    final wobble = math.sin(t * 9) * 0.035 * (1 - lift);
    c
      ..save()
      ..translate(150, 236 - lift * 190)
      ..rotate(wobble + lift * 0.5)
      ..scale(1 - lift * 0.25);
    final fade = 1 - spinPart(land, 0.62, 0.85);
    if (fade > 0) _cover(c, fade);
    c.restore();
    sparks(c, const Offset(150, 170), spinPart(land, 0.5, 1));
  }

  void _cover(Canvas c, double alpha) {
    const box = Rect.fromLTRB(-112, -166, 112, 14);
    final shell = Path()
      ..moveTo(-108, 0)
      ..cubicTo(-98, -78, -46, -134, 0, -146)
      ..cubicTo(46, -134, 98, -78, 108, 0)
      ..quadraticBezierTo(0, 26, -108, 0)
      ..close();
    if (alpha < 1) {
      c.saveLayer(box, Paint()..color = _white.withValues(alpha: alpha));
    } else {
      c.save();
    }
    c.drawPath(shell, shade(box, [colors.main, colors.deep]));
    c.save();
    c.clipPath(shell);
    // Anyaman bergerak mendatar: tudung kelihatan berpusing.
    final turn = spinPosition(clock, speed: 7.2, period: math.pi * 2);
    const ribs = 16;
    for (var i = 0; i < ribs; i++) {
      final a = turn + math.pi * 2 * i / ribs, depth = math.cos(a);
      if (depth <= 0) continue;
      final x = math.sin(a);
      final rib = Path()
        ..moveTo(0, -150)
        ..quadraticBezierTo(x * 96, -92, x * 116, 22);
      c.drawPath(
          rib,
          line(
              (i.isEven ? colors.ring : _cream)
                  .withValues(alpha: 0.35 + 0.5 * depth),
              i.isEven ? 8 : 3));
    }
    for (final (y, w) in const [
      (-96.0, 74.0),
      (-54.0, 108.0),
      (-14.0, 124.0)
    ]) {
      c.drawArc(
          Rect.fromCenter(center: Offset(0, y - 14), width: w * 2, height: 36),
          0,
          math.pi,
          false,
          line(_ink.withValues(alpha: 0.18), 4));
    }
    c.restore();
    c.drawPath(
        Path()
          ..moveTo(-108, 0)
          ..quadraticBezierTo(0, 26, 108, 0),
        line(colors.ring, 7));
    c.drawCircle(const Offset(0, -151), 11, fill(colors.ring));
    c.drawCircle(const Offset(-3, -154), 3.4, fill(_white));
    c.restore();
  }

  void _steam(Canvas c, double x) {
    if (x <= 0) return;
    for (final (dx, delay) in const [(-34.0, 0.0), (0.0, 0.8), (34.0, 1.7)]) {
      final sway = math.sin(t * 3 + delay) * 7;
      c.drawPath(
          Path()
            ..moveTo(150 + dx, 102)
            ..cubicTo(150 + dx + sway + 8, 88, 150 + dx - sway - 8, 76,
                150 + dx + sway, 58),
          line(_white.withValues(alpha: 0.55 * x), 6));
    }
  }
}

/// Roda bernama kedai sebenar; penunjuk berhenti pada kedai terpilih.
class _RodaPainter extends _SpinPainter {
  _RodaPainter(super.clock, super.scene);

  static const slices = 8, _arc = math.pi * 2 / slices;

  /// Sudut roda: kepingan pertama berada di bawah penunjuk apabila berhenti.
  static double turnAt(SpinClock clock) => spinPosition(clock,
      speed: 10.5, period: math.pi * 2, target: _arc * 0.17);

  @override
  void draw(Canvas c) {
    const center = Offset(150, 154);
    const r = 128.0;
    shadow(c, const Offset(150, 286), 200);
    c.drawCircle(center, r + 12, fill(colors.deep));
    c.drawCircle(center, r + 12, line(colors.ring, 3));
    final turn = turnAt(clock);
    final glow = spinPart(land, 0.94, 1);
    c
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(turn);
    final box = Rect.fromCircle(center: Offset.zero, radius: r);
    for (var i = 0; i < slices; i++) {
      final mid = -math.pi / 2 - i * _arc;
      final tone = switch (i % 4) {
        0 => colors.main,
        1 => _cream,
        2 => colors.ring,
        _ => _white,
      };
      c.drawArc(box, mid - _arc / 2, _arc, true, fill(tone));
      if (i != 0 && glow > 0) {
        c.drawArc(box, mid - _arc / 2, _arc, true,
            fill(const Color(0xFF000000).withValues(alpha: 0.42 * glow)));
      }
    }
    for (var i = 0; i < slices; i++) {
      c
        ..save()
        ..rotate(-i * _arc);
      SpinScene.drawFood(c, scene.food(i), const Offset(0, -102), 44);
      final name = scene.name(i);
      if (name.isNotEmpty) {
        c
          ..save()
          ..translate(0, -51)
          ..rotate(-math.pi / 2);
        centered(
            c,
            scene.text(name, 9.6, 62,
                color: i % 4 == 0 ? _white : _ink, lines: 2),
            Offset.zero);
        c.restore();
      }
      c.restore();
    }
    for (var i = 0; i < slices; i++) {
      final a = -math.pi / 2 - (i + 0.5) * _arc;
      c.drawLine(Offset.zero, Offset(math.cos(a), math.sin(a)) * r,
          line(colors.deep.withValues(alpha: 0.35), 1.6));
    }
    c.restore();
    // Lampu keliling berkelip.
    for (var i = 0; i < 24; i++) {
      final a = math.pi * 2 * i / 24;
      final on = land >= 1 ? true : (i + (t * 9).floor()) % 3 == 0;
      c.drawCircle(center + Offset(math.cos(a), math.sin(a)) * (r + 6.4), 2.9,
          fill(on ? _white : colors.ring.withValues(alpha: 0.55)));
    }
    c.drawCircle(center, 21, fill(_white));
    c.drawCircle(center, 21, line(colors.deep, 5));
    c.drawCircle(center, 6, fill(colors.main));
    // Penunjuk tersentuh oleh setiap sempadan kepingan.
    final edge = ((turn / _arc) + 0.5) % 1;
    final tick = land >= 1 ? 0.0 : math.max(0.0, 1 - edge * 3.4) * -0.34;
    c
      ..save()
      ..translate(150, 10)
      ..rotate(tick);
    final pin = Path()
      ..moveTo(-15, -4)
      ..quadraticBezierTo(0, -12, 15, -4)
      ..lineTo(0, 38)
      ..close();
    c.drawPath(pin.shift(const Offset(0, 3)),
        fill(const Color(0xFF000000).withValues(alpha: 0.25)));
    c.drawPath(pin, fill(_white));
    c.drawPath(pin, line(colors.deep, 3));
    c.restore();
    sparks(c, const Offset(150, 60), glow, reach: 110);
  }
}

/// Papan menu yang bergulung.
class _MenuPainter extends _SpinPainter {
  _MenuPainter(super.clock, super.scene);

  static const _row = 62.0, _rows = 8;

  static double rollAt(SpinClock clock) =>
      spinPosition(clock, speed: 640, period: _row * _rows);

  @override
  void draw(Canvas c) {
    const board = Rect.fromLTRB(18, 34, 282, 270);
    final round = RRect.fromRectAndRadius(board, const Radius.circular(26));
    shadow(c, const Offset(150, 282), 230);
    c.drawRRect(round.inflate(8), shade(board, [colors.main, colors.deep]));
    c.drawRRect(round.inflate(8), line(colors.ring, 3));
    c.drawRRect(round, fill(_cream));
    final at = rollAt(clock);
    final still = spinPart(land, 0.9, 1);
    c
      ..save()
      ..clipRRect(round);
    final first = (at / _row).floor();
    for (var k = -3; k <= 3; k++) {
      final row = first + k;
      final y = 152 + (at - row * _row);
      final away = ((y - 152) / 118).clamp(-1.0, 1.0);
      final i = row % _rows;
      final chosen = i == 0 && land > 0.9 && away.abs() < 0.2;
      final alpha = (1 - away.abs() * 0.75) * (chosen ? 1 : 1 - still * 0.55);
      // Mampat di tepi: papan kelihatan seperti gelendong.
      final squash = math.cos(away * 1.05);
      c
        ..save()
        ..translate(150, y)
        ..scale(1 - away.abs() * 0.08, squash);
      SpinScene.drawFood(c, scene.food(i), const Offset(-96, 0), 50);
      final name = scene.name(i);
      if (name.isEmpty) {
        c.drawRRect(
            RRect.fromLTRBR(
                -62, -7, 60 - (i % 3) * 24, 7, const Radius.circular(7)),
            fill(_ink.withValues(alpha: 0.16 * alpha)));
      } else {
        final label = scene.text(name, 17, 172,
            color: _ink, lines: 2, align: TextAlign.left);
        label.paint(c, Offset(-62, -label.height / 2));
      }
      if (alpha < 1) {
        c.drawRect(const Rect.fromLTRB(-140, -30, 140, 30),
            fill(_cream.withValues(alpha: (1 - alpha) * 0.85)));
      }
      c.restore();
    }
    c.drawRect(
        board,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xCCFFF6E3),
              Color(0x00FFF6E3),
              Color(0x00FFF6E3),
              Color(0xCCFFF6E3),
            ],
            stops: [0, 0.3, 0.7, 1],
          ).createShader(board));
    c.restore();
    final band = RRect.fromLTRBR(26, 118, 274, 186, const Radius.circular(18));
    c.drawRRect(band, line(colors.main, 3.5 + still * 1.5));
    for (final (x, side) in const [(16.0, 1.0), (284.0, -1.0)]) {
      c.drawPath(
          Path()
            ..moveTo(x - 5 * side, 140)
            ..lineTo(x + 13 * side, 152)
            ..lineTo(x - 5 * side, 164)
            ..close(),
          fill(_white));
    }
    sparks(c, const Offset(150, 152), still, reach: 150);
  }
}

/// Kad dikocok, kemudian satu dibuka.
class _KadPainter extends _SpinPainter {
  _KadPainter(super.clock, super.scene);

  static const _cards = 6;

  @override
  void draw(Canvas c) {
    shadow(c, const Offset(150, 280), 190);
    final gather = Curves.easeInOut.transform(spinPart(land, 0, 0.35));
    final order = List.generate(_cards, (i) => i)
      ..sort((a, b) => _depth(a).compareTo(_depth(b)));
    for (final i in order) {
      if (i == 0 && land > 0.35) continue;
      final a = t * 7 + i * math.pi * 2 / _cards, open = 1 - gather;
      _card(
        c,
        Offset(150 + math.sin(a) * 74 * open,
            154 + math.cos(a * 0.5) * 9 * open + (_cards - i) * 1.6 * gather),
        math.sin(a) * 0.2 * open + (i - 2.5) * 0.035 * gather,
        0.74 + 0.05 * math.cos(a) * open,
        face: false,
      );
    }
    if (land <= 0.35) return;
    final flip = Curves.easeInOut.transform(spinPart(land, 0.4, 0.85));
    final across = math.cos(flip * math.pi);
    _card(
      c,
      Offset(150, 154 - math.sin(flip * math.pi) * 16),
      math.sin(flip * math.pi) * 0.06,
      0.76 + flip * 0.2,
      face: across < 0,
      across: math.max(0.02, across.abs()),
    );
    sparks(c, const Offset(150, 150), spinPart(land, 0.75, 1));
  }

  double _depth(int i) => math.cos(t * 7 + i * math.pi * 2 / _cards);

  void _card(Canvas c, Offset at, double angle, double size,
      {required bool face, double across = 1}) {
    final card = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 176, height: 250),
        const Radius.circular(20));
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle)
      ..scale(size * across, size);
    c.drawRRect(card.shift(const Offset(0, 4)),
        fill(const Color(0xFF000000).withValues(alpha: 0.18)));
    c.drawRRect(card, fill(_white));
    if (!face) {
      final inner = card.deflate(9);
      c.drawRRect(inner, shade(inner.outerRect, [colors.main, colors.deep]));
      c
        ..save()
        ..clipRRect(inner);
      for (var y = -5; y <= 5; y++) {
        for (var x = -4; x <= 4; x++) {
          c.drawCircle(Offset(x * 26.0 + (y.isOdd ? 13 : 0), y * 24.0), 4,
              fill(colors.ring.withValues(alpha: 0.35)));
        }
      }
      c.restore();
      c.drawCircle(Offset.zero, 40, fill(_white));
      SpinScene.drawFood(c, AvatarFood.nasiLemak, Offset.zero, 62);
    } else {
      c.drawRRect(card.deflate(9), fill(_cream));
      c.drawRRect(card.deflate(9), line(colors.main, 3));
      SpinScene.drawFood(c, scene.food(0), const Offset(0, -34), 128);
      centered(c, scene.text(scene.name(0), 18, 140, color: _ink, lines: 3),
          const Offset(0, 74));
    }
    c.restore();
  }
}

/// Radar mencari kedai di sekeliling pengguna.
class _RadarPainter extends _SpinPainter {
  _RadarPainter(super.clock, super.scene);

  static const _places = <(double, double)>[
    (0.72, 78),
    (1.62, 104),
    (2.35, 62),
    (3.1, 98),
    (3.95, 74),
    (4.7, 108),
    (5.5, 66),
  ];

  @override
  void draw(Canvas c) {
    const center = Offset(150, 150);
    const r = 134.0;
    final box = Rect.fromCircle(center: center, radius: r);
    c.drawCircle(center, r + 8, fill(colors.ring));
    c.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(colors: [
            Color.lerp(colors.main, _white, 0.12)!,
            Color.lerp(colors.deep, const Color(0xFF000000), 0.35)!,
          ]).createShader(box));
    for (final ring in const [0.33, 0.66, 1.0]) {
      c.drawCircle(center, r * ring, line(_white.withValues(alpha: 0.28), 1.6));
    }
    c.drawLine(center - const Offset(r, 0), center + const Offset(r, 0),
        line(_white.withValues(alpha: 0.18), 1.4));
    c.drawLine(center - const Offset(0, r), center + const Offset(0, r),
        line(_white.withValues(alpha: 0.18), 1.4));
    final sweep = spinPosition(clock,
        speed: 6.4, period: math.pi * 2, target: _places[0].$1);
    final found = spinPart(land, 0.8, 1);
    c
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(sweep);
    c.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r),
        -1.15,
        1.15,
        true,
        Paint()
          ..shader = SweepGradient(
            startAngle: 0,
            endAngle: 1.15,
            transform: const GradientRotation(-1.15),
            colors: [
              _white.withValues(alpha: 0),
              _white.withValues(alpha: 0.5 * (1 - found)),
            ],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)));
    c.drawLine(Offset.zero, const Offset(r, 0),
        line(_white.withValues(alpha: 0.9 * (1 - found)), 3));
    c.restore();
    for (var i = _places.length - 1; i >= 0; i--) {
      final (a, far) = _places[i];
      final since = (sweep - a) % (math.pi * 2);
      final ping = math.exp(-since * 1.1);
      final o = center + Offset(math.cos(a), math.sin(a)) * far;
      if (i == 0 && found > 0) {
        final to = Offset.lerp(o, center, Curves.easeOut.transform(found))!;
        for (final d in const [0.0, 0.5]) {
          final wave = ((t * 0.9) + d) % 1;
          c.drawCircle(to, 40 + wave * 60,
              line(_white.withValues(alpha: 0.5 * (1 - wave) * found), 3));
        }
        c.drawCircle(to, 26 + 36 * found, fill(_white));
        SpinScene.drawFood(c, scene.food(0), to, 40 + 66 * found);
        continue;
      }
      final alpha = i == 0 ? 1.0 : 1 - found * 0.8;
      c.drawCircle(o, 17 + ping * 7,
          fill(_white.withValues(alpha: (0.45 + 0.55 * ping) * alpha)));
      if (alpha > 0.5) {
        SpinScene.drawFood(c, scene.food(i), o, 28 + ping * 9);
      }
    }
    if (found < 1) {
      c.drawCircle(center, 9 * (1 - found), fill(const Color(0xFF2F80FF)));
      c.drawCircle(center, 9 * (1 - found), line(_white, 3));
    }
    sparks(c, center, spinPart(land, 0.86, 1), reach: 120);
  }
}

/// Kotak kejutan yang bergegar dan terbuka.
class _KotakPainter extends _SpinPainter {
  _KotakPainter(super.clock, super.scene);

  @override
  void draw(Canvas c) {
    final open = Curves.easeOutCubic.transform(spinPart(land, 0.42, 0.85));
    final build = math.min(1.0, t / 0.8) + spinPart(land, 0, 0.42) * 1.2;
    final calm = land > 0.42 ? 0.0 : 1.0;
    final hop = (math.sin(t * 9).abs()) * 14 * calm * math.min(1, build);
    final tilt = math.sin(t * 31) * 0.045 * calm * build;
    shadow(c, const Offset(150, 272), 190 - hop * 2, 0.24 - hop * 0.005);
    c
      ..save()
      ..translate(150, 266 - hop)
      ..rotate(tilt);
    const base = Rect.fromLTRB(-78, -118, 78, 0);
    // Dalam kotak, kelihatan apabila penutup diangkat.
    if (open > 0) {
      c.drawOval(const Rect.fromLTRB(-78, -132, 78, -104),
          fill(Color.lerp(colors.deep, const Color(0xFF000000), 0.45)!));
      hero(c, Offset(0, -122 - open * 62), 148, open);
    }
    c.drawRRect(
        RRect.fromRectAndCorners(base,
            bottomLeft: const Radius.circular(14),
            bottomRight: const Radius.circular(14)),
        shade(base, [colors.main, colors.deep]));
    c.drawRect(const Rect.fromLTRB(-15, -118, 15, 0), fill(colors.ring));
    for (final (x, y) in const [
      (-46.0, -78.0),
      (46.0, -78.0),
      (-46.0, -34.0),
      (46.0, -34.0)
    ]) {
      c.drawCircle(Offset(x, y), 7, fill(_white.withValues(alpha: 0.28)));
    }
    final gone = spinPart(land, 0.6, 0.95);
    if (gone < 1) {
      c
        ..save()
        ..translate(open * 128, -118 - open * 120)
        ..rotate(open * 1.5);
      if (gone > 0) {
        c.saveLayer(null, Paint()..color = _white.withValues(alpha: 1 - gone));
      } else {
        c.save();
      }
      const lid = Rect.fromLTRB(-90, -30, 90, 4);
      for (final side in const [-1.0, 1.0]) {
        c.drawPath(
            Path()
              ..moveTo(0, -30)
              ..cubicTo(side * 14, -72, side * 60, -70, side * 46, -40)
              ..quadraticBezierTo(side * 34, -28, 0, -30)
              ..close(),
            fill(colors.ring));
        c.drawPath(
            Path()
              ..moveTo(side * 8, -34)
              ..quadraticBezierTo(side * 26, -54, side * 38, -46),
            line(colors.main.withValues(alpha: 0.4), 3));
      }
      c.drawRRect(RRect.fromRectAndRadius(lid, const Radius.circular(10)),
          shade(lid, [Color.lerp(colors.main, _white, 0.18)!, colors.main]));
      c.drawRect(const Rect.fromLTRB(-15, -30, 15, 4), fill(colors.ring));
      c.drawCircle(const Offset(0, -32), 11, fill(colors.ring));
      c.restore();
      c.restore();
    }
    c.restore();
    sparks(c, const Offset(150, 130), spinPart(land, 0.44, 1), reach: 160);
  }
}

/// Teh ditarik antara dua gelas; gelas kedua menghidangkan kedai.
class _TehTarikPainter extends _SpinPainter {
  _TehTarikPainter(super.clock, super.scene);

  static const _tea = Color(0xFFDF8A45);

  @override
  void draw(Canvas c) {
    final done = Curves.easeInOutCubic.transform(spinPart(land, 0.3, 0.75));
    final pull = (1 - math.cos(t * 5.4)) / 2 * (1 - done);
    final high = Offset(196, 100 - pull * 62);
    final low = Offset(108 + done * 42, 214 - done * 14);
    shadow(c, Offset(low.dx, 276), 130);
    if (done < 0.6) {
      // Aliran teh: nipis apabila ditarik tinggi.
      final from = high + const Offset(-37, 4), to = low + const Offset(0, -26);
      final stream = Path()
        ..moveTo(from.dx, from.dy)
        ..cubicTo(
            from.dx - 34, from.dy + 6, to.dx + 4, from.dy + 18, to.dx, to.dy);
      final flow = 1 - done / 0.6;
      c.drawPath(stream, line(_tea, (13 - pull * 5) * flow));
      c.drawPath(stream,
          line(_cream.withValues(alpha: 0.55), (4 - pull * 1.5) * flow));
      for (var i = 0; i < 6; i++) {
        final a = t * 8 + i * 1.7, p = (t * 1.8 + i / 6) % 1;
        c.drawCircle(to + Offset(math.sin(a) * 26 * p, -20 * p),
            3.4 * (1 - p) * flow, fill(_cream));
      }
    }
    if (done < 0.55) {
      _mug(c, high, 0.82 * (1 - spinPart(done, 0, 0.55)), -1.0 + pull * 0.15,
          fillTo: 0.55);
    }
    final fresh = spinPart(land, 0.62, 0.95);
    if (fresh < 1) {
      _mug(c, low, 1 + done * 0.35, math.sin(t * 5.4) * 0.05 * (1 - done),
          fillTo: 0.35 + 0.5 * math.max(pull, done));
    }
    if (fresh > 0) {
      c.drawCircle(const Offset(150, 164), 96 * Curves.easeOut.transform(fresh),
          fill(_cream));
      c.drawCircle(const Offset(150, 164), 96 * Curves.easeOut.transform(fresh),
          line(colors.main, 5));
      hero(c, const Offset(150, 160), 150, fresh);
    }
    sparks(c, const Offset(150, 160), spinPart(land, 0.66, 1), reach: 140);
  }

  void _mug(Canvas c, Offset at, double size, double angle,
      {required double fillTo}) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle)
      ..scale(size);
    c.drawArc(const Rect.fromLTWH(24, -24, 46, 48), -math.pi / 2, math.pi,
        false, line(const Color(0xFFE9F1F4), 10));
    final glass = RRect.fromLTRBR(-40, -46, 40, 50, const Radius.circular(14));
    c.drawRRect(glass, fill(const Color(0xFFF4F8FA)));
    final inner = glass.deflate(6);
    c
      ..save()
      ..clipRRect(inner);
    final top = 44 - 84 * fillTo;
    c.drawRect(Rect.fromLTRB(-40, top, 40, 50), fill(_tea));
    c.drawRect(Rect.fromLTRB(-40, top - 9, 40, top + 4), fill(_cream));
    c.restore();
    c.drawLine(const Offset(-27, -30), const Offset(-27, 22),
        line(_white.withValues(alpha: 0.6), 5));
    c.restore();
  }
}
