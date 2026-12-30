import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Watak makanan. Dilukis dalam app: tiada fail gambar, tiada jenama, dan tajam
/// pada sebarang saiz.
enum AvatarFood {
  nasiLemak,
  tehTarik,
  rotiCanai,
  durian,
  burger,
  mi,
  karipap,
  aisKacang,
  kopiIkat,
  cili,
  kuihLapis,
  telur,
  ondeOnde,
  ketupat,
  satay,
}

enum AvatarEyes { bulat, ceria, kenyit, bersinar, mengantuk, cinta }

enum AvatarMouth { senyum, ketawa, jelir, kucing, kagum }

enum AvatarHat {
  tiada,
  chef,
  songkok,
  bunga,
  cermin,
  fonKepala,
  topi,
  reben,
  daun,
}

/// Satu avatar: watak, muka, hiasan dan warna latar.
@immutable
class FoodAvatarSpec {
  const FoodAvatarSpec({
    required this.food,
    this.eyes = AvatarEyes.bulat,
    this.mouth = AvatarMouth.senyum,
    this.hat = AvatarHat.tiada,
    this.backdrop = 0,
  });

  /// Avatar rawak untuk dipilih pengguna.
  factory FoodAvatarSpec.random(math.Random random) => FoodAvatarSpec(
        food: AvatarFood.values[random.nextInt(AvatarFood.values.length)],
        eyes: AvatarEyes.values[random.nextInt(AvatarEyes.values.length)],
        mouth: AvatarMouth.values[random.nextInt(AvatarMouth.values.length)],
        hat: AvatarHat.values[random.nextInt(AvatarHat.values.length)],
        backdrop: random.nextInt(backdrops.length),
      );

  /// Avatar bagi orang yang belum memilih gambar. Nama yang sama sentiasa
  /// memberi avatar yang sama, pada setiap telefon.
  factory FoodAvatarSpec.of(String name) {
    // Darab 32-bit dalam dua bahagian: hasilnya sama pada telefon dan pada web,
    // yang nombornya tepat hingga 53 bit sahaja.
    int times(int a, int b) =>
        ((a & 0xffff) * b + ((((a >> 16) & 0xffff) * b) & 0xffff) * 0x10000) &
        0xffffffff;
    var hash = 0x811c9dc5;
    for (final unit in name.trim().toLowerCase().codeUnits) {
      hash = times(hash ^ unit, 0x01000193);
    }
    int take(int count) {
      hash = (times(hash, 1103515245) + 12345) & 0x7fffffff;
      return (hash >> 8) % count;
    }

    return FoodAvatarSpec(
      food: AvatarFood.values[take(AvatarFood.values.length)],
      eyes: AvatarEyes.values[take(AvatarEyes.values.length)],
      mouth: AvatarMouth.values[take(AvatarMouth.values.length)],
      hat: AvatarHat.values[take(AvatarHat.values.length)],
      backdrop: take(backdrops.length),
    );
  }

  final AvatarFood food;
  final AvatarEyes eyes;
  final AvatarMouth mouth;
  final AvatarHat hat;
  final int backdrop;

  static const backdrops = <Color>[
    Color(0xFFFFDCA8),
    Color(0xFFFFCAC7),
    Color(0xFFCBEDD2),
    Color(0xFFC9E0FF),
    Color(0xFFE4D3FF),
    Color(0xFFFFEE9E),
    Color(0xFFBDEBE8),
    Color(0xFFFFD3E6),
    Color(0xFFE3DCCF),
    Color(0xFFFFC08E),
  ];

  Color get color => backdrops[backdrop % backdrops.length];

  FoodAvatarSpec copyWith({
    AvatarFood? food,
    AvatarEyes? eyes,
    AvatarMouth? mouth,
    AvatarHat? hat,
    int? backdrop,
  }) =>
      FoodAvatarSpec(
        food: food ?? this.food,
        eyes: eyes ?? this.eyes,
        mouth: mouth ?? this.mouth,
        hat: hat ?? this.hat,
        backdrop: backdrop ?? this.backdrop,
      );

  @override
  bool operator ==(Object other) =>
      other is FoodAvatarSpec &&
      other.food == food &&
      other.eyes == eyes &&
      other.mouth == mouth &&
      other.hat == hat &&
      other.backdrop == backdrop;

  @override
  int get hashCode => Object.hash(food, eyes, mouth, hat, backdrop);

  /// Gambar PNG segi empat sama untuk dimuat naik sebagai foto profil, supaya
  /// avatar ini kelihatan pada semua orang dan pada versi app yang lama.
  Future<Uint8List> toPng({int size = 512}) async {
    final recorder = ui.PictureRecorder();
    FoodAvatarPainter(this)
        .paint(Canvas(recorder), Size.square(size.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    picture.dispose();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('avatar tidak dapat dilukis');
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}

/// Avatar bulat.
class FoodAvatar extends StatelessWidget {
  const FoodAvatar({super.key, required this.spec, this.radius = 19});

  final FoodAvatarSpec spec;
  final double radius;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ClipOval(
          child: CustomPaint(
            size: Size.square(radius * 2),
            painter: FoodAvatarPainter(spec),
          ),
        ),
      );
}

/// Di mana muka dan topi terletak pada setiap watak, dalam kanvas 100 x 100.
typedef _Anchor = ({Offset face, double scale, Offset top, double wide});

class FoodAvatarPainter extends CustomPainter {
  const FoodAvatarPainter(this.spec, {this.backdrop = true});

  final FoodAvatarSpec spec;

  /// Tanpa latar, watak ini boleh diletakkan dalam lukisan lain.
  final bool backdrop;

  static const _ink = Color(0xFF3A2216);
  static const _white = Color(0xFFFFFFFF);
  static const _cream = Color(0xFFFFF6E3);

  @override
  bool shouldRepaint(FoodAvatarPainter old) =>
      old.spec != spec || old.backdrop != backdrop;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    if (backdrop) {
      canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), _fill(spec.color));
      // Cahaya lembut di belakang watak.
      canvas.drawCircle(
          const Offset(50, 52), 43, _fill(_white.withValues(alpha: 0.28)));
      canvas.drawOval(
          Rect.fromCenter(center: const Offset(50, 90), width: 52, height: 8),
          _fill(_ink.withValues(alpha: 0.12)));
    }
    final at = switch (spec.food) {
      AvatarFood.nasiLemak => _nasiLemak(canvas),
      AvatarFood.tehTarik => _tehTarik(canvas),
      AvatarFood.rotiCanai => _rotiCanai(canvas),
      AvatarFood.durian => _durian(canvas),
      AvatarFood.burger => _burger(canvas),
      AvatarFood.mi => _mi(canvas),
      AvatarFood.karipap => _karipap(canvas),
      AvatarFood.aisKacang => _aisKacang(canvas),
      AvatarFood.kopiIkat => _kopiIkat(canvas),
      AvatarFood.cili => _cili(canvas),
      AvatarFood.kuihLapis => _kuihLapis(canvas),
      AvatarFood.telur => _telur(canvas),
      AvatarFood.ondeOnde => _ondeOnde(canvas),
      AvatarFood.ketupat => _ketupat(canvas),
      AvatarFood.satay => _satay(canvas),
    };
    _face(canvas, at);
    _hat(canvas, at);
    canvas.restore();
  }

  static Paint _fill(Color color) => Paint()..color = color;

  static Paint _line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width;

  static RRect _box(double l, double t, double r, double b, double radius) =>
      RRect.fromLTRBR(l, t, r, b, Radius.circular(radius));

  static void _shine(Canvas c, double x, double y, [double w = 14]) {
    c.save();
    c.translate(x, y);
    c.rotate(-0.6);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.42),
        _fill(_white.withValues(alpha: 0.45)));
    c.restore();
  }

  // ---------------- Watak ----------------

  static _Anchor _nasiLemak(Canvas c) {
    c.drawOval(
        Rect.fromCenter(center: const Offset(50, 52), width: 62, height: 58),
        _fill(_white));
    c.drawOval(
        Rect.fromCenter(center: const Offset(50, 71), width: 60, height: 14),
        _fill(const Color(0xFFE9E2D3)));
    // Sambal, telur dan timun di tepi daun.
    c.drawOval(
        Rect.fromCenter(center: const Offset(27, 67), width: 19, height: 15),
        _fill(const Color(0xFFC92F1E)));
    c.drawOval(
        Rect.fromCenter(center: const Offset(74, 66), width: 19, height: 17),
        _fill(_cream));
    c.drawCircle(const Offset(74, 66), 5, _fill(const Color(0xFFFFB627)));
    final leaf = Path()
      ..moveTo(13, 68)
      ..quadraticBezierTo(50, 82, 87, 68)
      ..quadraticBezierTo(82, 91, 50, 91)
      ..quadraticBezierTo(18, 91, 13, 68)
      ..close();
    c.drawPath(leaf, _fill(const Color(0xFF3E8E41)));
    for (final x in const [28.0, 40.0, 60.0, 72.0]) {
      c.drawLine(Offset(x, 76), Offset(x + (x < 50 ? 4 : -4), 87),
          _line(const Color(0xFF2F7434), 1.4));
    }
    _shine(c, 32, 36);
    return (
      face: const Offset(50, 51),
      scale: 1,
      top: const Offset(50, 25),
      wide: 36
    );
  }

  static _Anchor _tehTarik(Canvas c) {
    c.drawArc(const Rect.fromLTWH(62, 46, 27, 28), -math.pi / 2, math.pi, false,
        _line(const Color(0xFFF4F8FA), 6));
    c.drawRRect(_box(26, 32, 74, 89, 9), _fill(const Color(0xFFF4F8FA)));
    c.drawRRect(_box(30, 40, 70, 85, 6), _fill(const Color(0xFFDF8A45)));
    for (final (x, r) in const [
      (33.0, 7.5),
      (43.0, 9.0),
      (54.0, 9.5),
      (65.0, 8.0),
    ]) {
      c.drawCircle(Offset(x, 36), r, _fill(_cream));
    }
    c.drawRect(
        const Rect.fromLTRB(29, 36, 71, 44), _fill(const Color(0xFFFFF6E3)));
    _shine(c, 34, 54, 9);
    return (
      face: const Offset(50, 63),
      scale: 1,
      top: const Offset(50, 29),
      wide: 36
    );
  }

  static _Anchor _rotiCanai(Canvas c) {
    c.drawCircle(const Offset(50, 56), 33, _fill(const Color(0xFFD79A44)));
    c.drawCircle(const Offset(50, 55), 31, _fill(const Color(0xFFF0C274)));
    final swirl = _line(const Color(0xFFD9A04E), 2.4);
    c.drawArc(const Rect.fromLTWH(24, 29, 52, 52), 2.5, 2.2, false, swirl);
    c.drawArc(const Rect.fromLTWH(24, 29, 52, 52), 5.6, 2.3, false, swirl);
    c.drawArc(const Rect.fromLTWH(31, 36, 38, 38), 0.6, 1.8, false, swirl);
    for (final o in const [
      Offset(31, 41),
      Offset(68, 38),
      Offset(72, 66),
      Offset(29, 70),
      Offset(56, 80),
    ]) {
      c.drawOval(Rect.fromCenter(center: o, width: 7, height: 4.6),
          _fill(const Color(0xFFBE7E2C).withValues(alpha: 0.7)));
    }
    _shine(c, 36, 34, 11);
    return (
      face: const Offset(50, 55),
      scale: 1.05,
      top: const Offset(50, 25),
      wide: 36
    );
  }

  static _Anchor _durian(Canvas c) {
    c.drawRRect(_box(46, 13, 54, 28, 3), _fill(const Color(0xFF7A5A34)));
    final shell = Path();
    const spikes = 20;
    for (var i = 0; i < spikes * 2; i++) {
      final r = i.isEven ? 37.0 : 29.5, a = math.pi * i / spikes;
      final o = Offset(50 + r * math.sin(a), 56 - r * 0.96 * math.cos(a));
      i == 0 ? shell.moveTo(o.dx, o.dy) : shell.lineTo(o.dx, o.dy);
    }
    shell.close();
    c.drawPath(shell, _fill(const Color(0xFF8FA93B)));
    c.drawPath(shell, _line(const Color(0xFF758C2B), 1.6));
    for (final o in const [
      Offset(34, 40),
      Offset(50, 35),
      Offset(66, 40),
      Offset(28, 56),
      Offset(72, 56),
      Offset(36, 75),
      Offset(50, 79),
      Offset(64, 75),
    ]) {
      final thorn = Path()
        ..moveTo(o.dx - 3.6, o.dy + 3)
        ..lineTo(o.dx, o.dy - 4)
        ..lineTo(o.dx + 3.6, o.dy + 3);
      c.drawPath(thorn, _line(const Color(0xFF6E8526), 1.7));
    }
    return (
      face: const Offset(50, 57),
      scale: 1,
      top: const Offset(50, 25),
      wide: 34
    );
  }

  static _Anchor _burger(Canvas c) {
    c.drawRRect(_box(21, 75, 79, 90, 7), _fill(const Color(0xFFDB9743)));
    c.drawRRect(_box(18, 66, 82, 78, 6), _fill(const Color(0xFF6B3A1E)));
    final cheese = Path()
      ..moveTo(24, 65)
      ..lineTo(76, 65)
      ..lineTo(66, 73)
      ..lineTo(56, 67)
      ..lineTo(42, 75)
      ..close();
    c.drawPath(cheese, _fill(const Color(0xFFFFC533)));
    for (var x = 20.0; x <= 80; x += 10) {
      c.drawCircle(Offset(x, 63.5), 5.4, _fill(const Color(0xFF6BB544)));
    }
    final bun = Path()
      ..moveTo(18, 62)
      ..cubicTo(18, 34, 32, 25, 50, 25)
      ..cubicTo(68, 25, 82, 34, 82, 62)
      ..close();
    c.drawPath(bun, _fill(const Color(0xFFE9AB57)));
    for (final o in const [
      Offset(33, 37),
      Offset(43, 31),
      Offset(58, 31),
      Offset(68, 38),
    ]) {
      c.drawOval(
          Rect.fromCenter(center: o, width: 4.4, height: 2.8), _fill(_cream));
    }
    return (
      face: const Offset(50, 48),
      scale: 0.95,
      top: const Offset(50, 27),
      wide: 36
    );
  }

  static _Anchor _mi(Canvas c) {
    c.drawLine(const Offset(62, 48), const Offset(83, 17),
        _line(const Color(0xFF8A5A33), 3));
    c.drawLine(const Offset(68, 49), const Offset(91, 22),
        _line(const Color(0xFF8A5A33), 3));
    c.drawOval(
        Rect.fromCenter(center: const Offset(50, 49), width: 64, height: 24),
        _fill(const Color(0xFFF6CF63)));
    final strand = _line(const Color(0xFFD9A936), 2);
    for (final x in const [26.0, 38.0, 50.0, 62.0]) {
      c.drawArc(
          Rect.fromCenter(center: Offset(x + 3, 47), width: 14, height: 13),
          math.pi,
          math.pi,
          false,
          strand);
    }
    c.drawCircle(const Offset(32, 45), 7, _fill(_cream));
    c.drawCircle(const Offset(32, 45), 3.6, _fill(const Color(0xFFFFB02E)));
    for (final o in const [Offset(48, 41), Offset(56, 45), Offset(65, 43)]) {
      c.drawCircle(o, 1.9, _fill(const Color(0xFF4FA04C)));
    }
    final bowl = Path()
      ..moveTo(15, 53)
      ..lineTo(85, 53)
      ..cubicTo(84, 77, 70, 90, 50, 90)
      ..cubicTo(30, 90, 16, 77, 15, 53)
      ..close();
    c.drawPath(bowl, _fill(const Color(0xFFE5483B)));
    c.drawRRect(_box(13, 50, 87, 57, 3.5), _fill(const Color(0xFFF7F1E6)));
    return (
      face: const Offset(50, 70),
      scale: 0.95,
      top: const Offset(48, 38),
      wide: 32
    );
  }

  static _Anchor _karipap(Canvas c) {
    final edge = _fill(const Color(0xFFCB8630));
    for (var i = 0; i <= 14; i++) {
      final a = math.pi * i / 14;
      c.drawCircle(
          Offset(50 - 35 * math.cos(a), 78 - 47 * math.sin(a)), 5.2, edge);
    }
    final half = Path()
      ..moveTo(15, 80)
      ..cubicTo(15, 48, 31, 31, 50, 31)
      ..cubicTo(69, 31, 85, 48, 85, 80)
      ..quadraticBezierTo(50, 90, 15, 80)
      ..close();
    c.drawPath(half, _fill(const Color(0xFFEFB55B)));
    for (final o in const [Offset(30, 74), Offset(70, 73), Offset(58, 80)]) {
      c.drawCircle(
          o, 2.3, _fill(const Color(0xFFCB8630).withValues(alpha: 0.7)));
    }
    _shine(c, 35, 46);
    return (
      face: const Offset(50, 60),
      scale: 1.05,
      top: const Offset(50, 29),
      wide: 34
    );
  }

  static _Anchor _aisKacang(Canvas c) {
    c.drawCircle(const Offset(50, 51), 28, _fill(const Color(0xFFFBFDFF)));
    c.save();
    c.clipPath(Path()
      ..addOval(Rect.fromCircle(center: const Offset(50, 51), radius: 28)));
    final pink = Path()
      ..moveTo(20, 20)
      ..lineTo(48, 20)
      ..cubicTo(48, 38, 41, 36, 38, 40)
      ..cubicTo(35, 45, 31, 38, 28, 45)
      ..cubicTo(26, 50, 22, 44, 20, 50)
      ..close();
    c.drawPath(pink, _fill(const Color(0xFFF26D9B)));
    final green = Path()
      ..moveTo(80, 20)
      ..lineTo(50, 20)
      ..cubicTo(50, 37, 58, 35, 62, 40)
      ..cubicTo(65, 45, 69, 38, 72, 45)
      ..cubicTo(75, 50, 78, 44, 80, 50)
      ..close();
    c.drawPath(green, _fill(const Color(0xFF7CC576)));
    c.restore();
    final bowl = Path()
      ..moveTo(16, 68)
      ..lineTo(84, 68)
      ..quadraticBezierTo(78, 90, 50, 90)
      ..quadraticBezierTo(22, 90, 16, 68)
      ..close();
    c.drawPath(bowl, _fill(const Color(0xFF8FC7EA)));
    c.drawRRect(_box(14, 65, 86, 71, 3), _fill(const Color(0xFFDDF0FB)));
    for (final (o, color) in const [
      (Offset(29, 63), Color(0xFF7B2B2B)),
      (Offset(37, 66), Color(0xFFFFC533)),
      (Offset(64, 66), Color(0xFF7B2B2B)),
      (Offset(72, 63), Color(0xFFFFC533)),
    ]) {
      c.drawCircle(o, 3, _fill(color));
    }
    return (
      face: const Offset(50, 53),
      scale: 0.95,
      top: const Offset(50, 25),
      wide: 34
    );
  }

  static _Anchor _kopiIkat(Canvas c) {
    c.drawLine(const Offset(57, 38), const Offset(66, 10),
        _line(const Color(0xFFE5483B), 4.6));
    c.drawLine(
        const Offset(60.5, 27), const Offset(62, 22.5), _line(_cream, 4.6));
    final neck = Path()
      ..moveTo(34, 20)
      ..quadraticBezierTo(50, 27, 62, 20)
      ..lineTo(57, 34)
      ..lineTo(43, 34)
      ..close();
    c.drawPath(neck, _fill(_white.withValues(alpha: 0.85)));
    final bag = Path()
      ..moveTo(43, 34)
      ..lineTo(57, 34)
      ..cubicTo(80, 46, 82, 70, 76, 86)
      ..quadraticBezierTo(50, 94, 24, 86)
      ..cubicTo(18, 70, 20, 46, 43, 34)
      ..close();
    c.drawPath(bag, _fill(const Color(0xFFF2F6F7)));
    c.save();
    c.clipPath(bag);
    c.drawRect(
        const Rect.fromLTRB(0, 48, 100, 100), _fill(const Color(0xFFB9783F)));
    c.drawOval(
        const Rect.fromLTRB(16, 44, 84, 53), _fill(const Color(0xFFD29A63)));
    c.restore();
    c.drawPath(bag, _line(_white.withValues(alpha: 0.9), 2.4));
    c.drawLine(const Offset(41, 34), const Offset(59, 34),
        _line(const Color(0xFFEC5F98), 4));
    _shine(c, 30, 60, 10);
    return (
      face: const Offset(50, 67),
      scale: 1.02,
      top: const Offset(48, 33),
      wide: 26
    );
  }

  static _Anchor _cili(Canvas c) {
    final body = Path()
      ..moveTo(28, 38)
      ..cubicTo(28, 27, 72, 27, 72, 38)
      ..cubicTo(75, 62, 70, 74, 62, 82)
      ..cubicTo(54, 91, 40, 96, 26, 93)
      ..cubicTo(37, 88, 28, 66, 28, 38)
      ..close();
    c.drawPath(body, _fill(const Color(0xFFE63B2E)));
    final cap = Path()
      ..moveTo(24, 37)
      ..quadraticBezierTo(32, 24, 50, 24)
      ..quadraticBezierTo(68, 24, 76, 37)
      ..quadraticBezierTo(68, 34, 62, 40)
      ..quadraticBezierTo(56, 34, 50, 40)
      ..quadraticBezierTo(44, 34, 38, 40)
      ..quadraticBezierTo(32, 34, 24, 37)
      ..close();
    c.drawPath(cap, _fill(const Color(0xFF4C9A46)));
    c.drawPath(
        Path()
          ..moveTo(50, 26)
          ..quadraticBezierTo(50, 15, 60, 11),
        _line(const Color(0xFF4C9A46), 5));
    _shine(c, 35, 50, 11);
    return (
      face: const Offset(50, 55),
      scale: 0.95,
      top: const Offset(50, 27),
      wide: 32
    );
  }

  static _Anchor _kuihLapis(Canvas c) {
    final cake = _box(23, 28, 77, 89, 9);
    c.save();
    c.clipRRect(cake);
    const layers = [
      Color(0xFFF27BA2),
      Color(0xFFFFF4EA),
      Color(0xFFF7A8C1),
      Color(0xFFFFF4EA),
      Color(0xFF8ED08B),
      Color(0xFFFFF4EA),
      Color(0xFF5DB569),
    ];
    for (var i = 0; i < layers.length; i++) {
      c.drawRect(Rect.fromLTWH(20, 28 + i * 8.8, 60, 9.2), _fill(layers[i]));
    }
    c.restore();
    _shine(c, 32, 36, 10);
    return (
      face: const Offset(50, 59),
      scale: 1.05,
      top: const Offset(50, 29),
      wide: 38
    );
  }

  static _Anchor _telur(Canvas c) {
    final white = Path()
      ..moveTo(50, 20)
      ..cubicTo(68, 17, 72, 30, 80, 40)
      ..cubicTo(91, 54, 84, 70, 74, 78)
      ..cubicTo(64, 90, 52, 84, 44, 89)
      ..cubicTo(29, 93, 22, 80, 17, 68)
      ..cubicTo(10, 53, 18, 44, 26, 35)
      ..cubicTo(33, 25, 38, 21, 50, 20)
      ..close();
    c.drawPath(white.shift(const Offset(0, 2)), _fill(const Color(0xFFE6DCC8)));
    c.drawPath(white, _fill(_white));
    c.drawCircle(const Offset(50, 56), 23, _fill(const Color(0xFFFFA91F)));
    c.drawCircle(const Offset(50, 55), 22, _fill(const Color(0xFFFFC43A)));
    _shine(c, 39, 42, 9);
    return (
      face: const Offset(50, 56),
      scale: 0.9,
      top: const Offset(50, 32),
      wide: 30
    );
  }

  static _Anchor _ondeOnde(Canvas c) {
    c.drawOval(
        Rect.fromCenter(center: const Offset(50, 85), width: 72, height: 14),
        _fill(const Color(0xFF3E8E41)));
    c.drawCircle(const Offset(50, 56), 31, _fill(const Color(0xFF7DBB45)));
    final fleck = _line(_white.withValues(alpha: 0.95), 2);
    for (var i = 0; i < 26; i++) {
      final a = i * 2.39996, r = 21.5 + (i % 3) * 3.4;
      final o = Offset(50 + r * math.cos(a), 56 + r * math.sin(a));
      final d = Offset(math.cos(a * 3), math.sin(a * 3)) * 2;
      c.drawLine(o - d, o + d, fleck);
    }
    return (
      face: const Offset(50, 57),
      scale: 0.98,
      top: const Offset(50, 27),
      wide: 36
    );
  }

  static _Anchor _ketupat(Canvas c) {
    for (final x in const [-10.0, 0.0, 10.0]) {
      c.drawLine(const Offset(50, 86), Offset(50 + x, 97),
          _line(const Color(0xFF6FA83C), 3));
    }
    final path = Path()
      ..moveTo(50, 18)
      ..lineTo(88, 55)
      ..lineTo(50, 91)
      ..lineTo(12, 55)
      ..close();
    c.drawPath(path, _line(const Color(0xFFA9CF5C), 6));
    c.drawPath(path, _fill(const Color(0xFFA9CF5C)));
    c.save();
    c.clipPath(path);
    c.translate(50, 55);
    c.rotate(math.pi / 4);
    for (var i = -3; i < 3; i++) {
      for (var j = -3; j < 3; j++) {
        if ((i + j).isEven) continue;
        c.drawRect(Rect.fromLTWH(i * 9.6, j * 9.6, 9.6, 9.6),
            _fill(const Color(0xFFC2DF7E)));
      }
    }
    c.restore();
    return (
      face: const Offset(50, 56),
      scale: 1.02,
      top: const Offset(50, 24),
      wide: 28
    );
  }

  static _Anchor _satay(Canvas c) {
    c.drawLine(const Offset(50, 6), const Offset(50, 97),
        _line(const Color(0xFFD9B070), 4));
    c.drawRRect(_box(31, 17, 69, 36, 9), _fill(const Color(0xFFB8692B)));
    c.drawRRect(_box(29, 73, 71, 90, 8), _fill(const Color(0xFFB8692B)));
    c.drawRRect(_box(22, 33, 78, 77, 15), _fill(const Color(0xFFD58A43)));
    final char = _line(const Color(0xFF8D4A1B), 2.6);
    c.drawLine(const Offset(38, 22), const Offset(44, 31), char);
    c.drawLine(const Offset(56, 22), const Offset(62, 31), char);
    c.drawLine(const Offset(38, 79), const Offset(43, 86), char);
    c.drawLine(const Offset(57, 79), const Offset(62, 86), char);
    c.drawLine(const Offset(27, 44), const Offset(31, 38), char);
    c.drawLine(const Offset(69, 72), const Offset(73, 66), char);
    _shine(c, 34, 42, 10);
    return (
      face: const Offset(50, 55),
      scale: 1.05,
      top: const Offset(50, 20),
      wide: 32
    );
  }

  // ---------------- Muka ----------------

  void _face(Canvas c, _Anchor at) {
    c.save();
    c.translate(at.face.dx, at.face.dy);
    c.scale(at.scale);
    final blush = _fill(const Color(0xFFFF7B7B).withValues(alpha: 0.42));
    for (final x in const [-16.5, 16.5]) {
      c.drawOval(Rect.fromCenter(center: Offset(x, 5), width: 8.5, height: 5.4),
          blush);
    }
    final ink = _line(_ink, 2.6), solid = _fill(_ink);
    void arc(double x, {required bool up}) => c.drawArc(
        Rect.fromCenter(
            center: Offset(x, up ? 0.8 : -2.4), width: 9, height: 8),
        up ? math.pi : 0,
        math.pi,
        false,
        ink);
    void dot(double x) {
      c.drawOval(
          Rect.fromCenter(center: Offset(x, -1.5), width: 6.6, height: 8.2),
          solid);
      c.drawCircle(Offset(x + 1.2, -3.4), 1.5, _fill(_white));
    }

    switch (spec.eyes) {
      case AvatarEyes.bulat:
        dot(-10);
        dot(10);
      case AvatarEyes.ceria:
        arc(-10, up: true);
        arc(10, up: true);
      case AvatarEyes.kenyit:
        dot(-10);
        arc(10, up: true);
      case AvatarEyes.bersinar:
        for (final x in const [-10.0, 10.0]) {
          c.drawCircle(Offset(x, -1.5), 5.6, solid);
          c.drawCircle(Offset(x + 1.7, -3.6), 2.2, _fill(_white));
          c.drawCircle(Offset(x - 1.9, 0.6), 1.2, _fill(_white));
        }
      case AvatarEyes.mengantuk:
        arc(-10, up: false);
        arc(10, up: false);
      case AvatarEyes.cinta:
        for (final x in const [-10.0, 10.0]) {
          final heart = Path()
            ..moveTo(x, 3.4)
            ..cubicTo(x - 9.5, -2.8, x - 4.6, -9.2, x, -4.2)
            ..cubicTo(x + 4.6, -9.2, x + 9.5, -2.8, x, 3.4)
            ..close();
          c.drawPath(heart, _fill(const Color(0xFFD9203A)));
        }
    }
    switch (spec.mouth) {
      case AvatarMouth.senyum:
        c.drawArc(
            Rect.fromCenter(center: const Offset(0, 4.4), width: 10, height: 8),
            0.25,
            math.pi - 0.5,
            false,
            ink);
      case AvatarMouth.ketawa:
      case AvatarMouth.jelir:
        final open = Path()
          ..moveTo(-6.4, 5)
          ..lineTo(6.4, 5)
          ..quadraticBezierTo(6, 13.4, 0, 13.4)
          ..quadraticBezierTo(-6, 13.4, -6.4, 5)
          ..close();
        c.drawPath(open, _fill(const Color(0xFF6E1F1B)));
        c.save();
        if (spec.mouth == AvatarMouth.ketawa) c.clipPath(open);
        c.drawOval(
            spec.mouth == AvatarMouth.ketawa
                ? const Rect.fromLTWH(-4, 9.4, 8, 7)
                : const Rect.fromLTWH(-3.6, 8.6, 7.6, 9),
            _fill(const Color(0xFFFF7F86)));
        c.restore();
        c.drawPath(open, _line(_ink, 1.6));
      case AvatarMouth.kucing:
        for (final x in const [-3.1, 3.1]) {
          c.drawArc(
              Rect.fromCenter(center: Offset(x, 5), width: 6.2, height: 6),
              0,
              math.pi,
              false,
              ink);
        }
      case AvatarMouth.kagum:
        c.drawOval(
            Rect.fromCenter(
                center: const Offset(0, 8.4), width: 6.4, height: 7.6),
            _fill(const Color(0xFF6E1F1B)));
    }
    if (spec.hat == AvatarHat.cermin) {
      final frame = _line(const Color(0xFF22252B), 2.4);
      for (final x in const [-10.0, 10.0]) {
        c.drawCircle(Offset(x, -1.5), 8, _fill(_white.withValues(alpha: 0.22)));
        c.drawCircle(Offset(x, -1.5), 8, frame);
      }
      c.drawArc(
          Rect.fromCenter(center: const Offset(0, -1), width: 5, height: 5),
          math.pi,
          math.pi,
          false,
          frame);
    }
    if (spec.hat == AvatarHat.fonKepala) {
      final half = 26 / at.scale;
      final top = (at.top.dy - at.face.dy) / at.scale - 1;
      c.drawArc(Rect.fromLTRB(-half, top, half, -top * 0.9), math.pi, math.pi,
          false, _line(const Color(0xFF3D4250), 4.4));
      for (final x in [-half, half]) {
        c.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset(x, 0), width: 9, height: 16),
                const Radius.circular(4.5)),
            _fill(const Color(0xFFE5483B)));
      }
    }
    c.restore();
  }

  // ---------------- Hiasan ----------------

  void _hat(Canvas c, _Anchor at) {
    final x = at.top.dx, y = at.top.dy, w = at.wide;
    switch (spec.hat) {
      case AvatarHat.tiada:
      case AvatarHat.cermin:
      case AvatarHat.fonKepala:
        return;
      case AvatarHat.chef:
        final soft = _fill(const Color(0xFFE6E8EC)), white = _fill(_white);
        c.drawCircle(Offset(x - w * 0.27, y - 9), w * 0.24, white);
        c.drawCircle(Offset(x + w * 0.27, y - 9), w * 0.24, white);
        c.drawCircle(Offset(x, y - 12), w * 0.3, white);
        c.drawRRect(_box(x - w * 0.36, y - 8, x + w * 0.36, y + 5, 3), white);
        c.drawRRect(_box(x - w * 0.36, y, x + w * 0.36, y + 5, 2.4), soft);
      case AvatarHat.songkok:
        final cap = Path()
          ..moveTo(x - w * 0.46, y + 5)
          ..lineTo(x - w * 0.4, y - 10)
          ..quadraticBezierTo(x, y - 15, x + w * 0.4, y - 10)
          ..lineTo(x + w * 0.46, y + 5)
          ..quadraticBezierTo(x, y + 9, x - w * 0.46, y + 5)
          ..close();
        c.drawPath(cap, _fill(const Color(0xFF20242E)));
        c.drawPath(
            Path()
              ..moveTo(x - w * 0.4, y - 9)
              ..quadraticBezierTo(x, y - 5, x + w * 0.4, y - 9),
            _line(const Color(0xFF454C5C), 1.6));
      case AvatarHat.bunga:
        c.save();
        c.translate(x + w * 0.42, y + 4);
        for (var i = 0; i < 5; i++) {
          c.drawOval(const Rect.fromLTWH(-4.4, -12, 8.8, 11.5),
              _fill(const Color(0xFFE8304A)));
          c.rotate(math.pi * 2 / 5);
        }
        c.drawCircle(Offset.zero, 2.8, _fill(const Color(0xFF9C1430)));
        c.drawLine(Offset.zero, const Offset(5, -7),
            _line(const Color(0xFFFFD15C), 2));
        c.drawCircle(
            const Offset(5.4, -7.6), 1.8, _fill(const Color(0xFFFFB627)));
        c.restore();
      case AvatarHat.topi:
        final dome = Path()
          ..moveTo(x - w * 0.42, y + 5)
          ..cubicTo(
              x - w * 0.42, y - 15, x + w * 0.42, y - 15, x + w * 0.42, y + 5)
          ..close();
        c.drawPath(dome, _fill(const Color(0xFF2F6FD0)));
        c.drawRRect(_box(x - w * 0.1, y + 1.5, x + w * 0.78, y + 7, 2.8),
            _fill(const Color(0xFF2358AC)));
        c.drawCircle(Offset(x, y - 10), 2, _fill(const Color(0xFF2358AC)));
      case AvatarHat.reben:
        c.save();
        c.translate(x - w * 0.3, y + 3);
        c.rotate(-0.3);
        for (final side in const [-1.0, 1.0]) {
          final loop = Path()
            ..moveTo(0, 0)
            ..cubicTo(side * 5, -9, side * 15, -9, side * 13, 0)
            ..cubicTo(side * 15, 9, side * 5, 9, 0, 0)
            ..close();
          c.drawPath(loop, _fill(const Color(0xFFF0609A)));
        }
        c.drawCircle(Offset.zero, 3.6, _fill(const Color(0xFFC93B77)));
        c.restore();
      case AvatarHat.daun:
        c.drawPath(
            Path()
              ..moveTo(x, y + 4)
              ..quadraticBezierTo(x + 1, y - 4, x, y - 9),
            _line(const Color(0xFF3F8C3C), 2.8));
        for (final side in const [-1.0, 1.0]) {
          final leaf = Path()
            ..moveTo(x, y - 8)
            ..quadraticBezierTo(x + side * 4, y - 18, x + side * 14, y - 15)
            ..quadraticBezierTo(x + side * 11, y - 5, x, y - 8)
            ..close();
          c.drawPath(leaf, _fill(const Color(0xFF66B14C)));
        }
    }
  }
}
