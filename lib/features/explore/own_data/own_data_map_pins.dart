import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../../../core/utils/shop_picture.dart';

/// Saiz pin dalam piksel logik; hujungnya menunjuk ke kedai.
const ownDataPinWidth = 46.0, ownDataPinHeight = 56.0;

/// Pin dengan gambar jenis makanan, dilukis sekali dan disimpan oleh peta.
/// Gelang merah untuk kedai yang disemak MakanMana, kelabu jika belum.
Future<Uint8List> drawOwnDataPin(
  ShopPicture picture, {
  required bool reviewed,
  required double ratio,
}) async {
  const centre = ui.Offset(ownDataPinWidth / 2, 22), radius = 19.0;
  final data = await rootBundle.load(picture.asset);
  final codec = await ui.instantiateImageCodec(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    targetHeight: (radius * 2 * ratio).ceil(),
  );
  final image = (await codec.getNextFrame()).image;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(ratio);
  final shape = ui.Path()
    ..addOval(ui.Rect.fromCircle(center: centre, radius: radius))
    ..moveTo(centre.dx - 8, centre.dy + radius - 3)
    ..lineTo(centre.dx, ownDataPinHeight - 5)
    ..lineTo(centre.dx + 8, centre.dy + radius - 3)
    ..close();
  canvas
    ..drawPath(
      shape.shift(const ui.Offset(0, 1.5)),
      ui.Paint()
        ..color = const ui.Color(0x59000000)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2),
    )
    ..drawPath(
      shape,
      ui.Paint()
        ..color =
            reviewed ? const ui.Color(0xFFDD1F22) : const ui.Color(0xFF6B7280),
    )
    ..drawCircle(
      centre,
      radius - 2,
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    )
    ..clipPath(
      ui.Path()
        ..addOval(ui.Rect.fromCircle(center: centre, radius: radius - 3)),
    );
  // Potong sama sisi di tengah gambar.
  final side = image.height.toDouble();
  canvas.drawImageRect(
    image,
    ui.Rect.fromLTWH((image.width - side) / 2, 0, side, side),
    ui.Rect.fromCircle(center: centre, radius: radius - 3),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final drawing = recorder.endRecording();
  final pin = await drawing.toImage(
    (ownDataPinWidth * ratio).round(),
    (ownDataPinHeight * ratio).round(),
  );
  final bytes = await pin.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  codec.dispose();
  drawing.dispose();
  pin.dispose();
  return bytes!.buffer.asUint8List();
}
