import 'dart:typed_data';

/// Jenis gambar mengikut kandungannya, atau null jika bukan gambar yang
/// diterima. Nama fail dan jawapan telefon tidak dipercayai.
String? photoType(Uint8List b) {
  if (b.length > 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff) {
    return 'image/jpeg';
  }
  if (b.length > 8 && b[0] == 0x89 && _ascii(b, 1, 4) == 'PNG') {
    return 'image/png';
  }
  if (b.length > 12 &&
      _ascii(b, 0, 4) == 'RIFF' &&
      _ascii(b, 8, 12) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

/// Gambar yang sama tanpa maklumat tersembunyi: lokasi GPS, masa, model
/// telefon, ulasan dan video pendek yang melekat di hujung fail. Gambar tidak
/// dimampat semula; hanya arah putarannya dikekalkan. Null jika bukan gambar
/// yang difahami, jadi gambar yang tidak dapat dibersihkan tidak dihantar.
Uint8List? cleanPhoto(Uint8List bytes) {
  try {
    return switch (photoType(bytes)) {
      'image/jpeg' => _jpeg(bytes),
      'image/png' => _png(bytes),
      'image/webp' => _webp(bytes),
      _ => null,
    };
  } on RangeError {
    return null; // Fail terputus.
  }
}

String _ascii(Uint8List b, int from, int to) =>
    String.fromCharCodes(b, from, to);

Uint8List? _jpeg(Uint8List b) {
  final out = BytesBuilder(copy: false)..add([0xff, 0xd8]);
  final parts = <Uint8List>[];
  int? turn;
  var at = 2;
  while (true) {
    if (b[at] != 0xff) return null;
    while (b[at + 1] == 0xff) {
      at++; // Bait pengisi.
    }
    final kind = b[at + 1];
    if (kind == 0xd9) break; // Apa-apa selepas ini bukan gambar.
    final end = at + 2 + (b[at + 2] << 8 | b[at + 3]);
    if (end > b.length) return null;
    final head = _ascii(b, at + 4, (at + 18).clamp(at + 4, end));
    if (kind == 0xe1 && head.startsWith('Exif\u0000\u0000')) {
      turn ??= _turn(Uint8List.sublistView(b, at + 10, end));
    }
    // Yang mengubah warna sahaja disimpan: JFIF, profil ICC dan Adobe.
    final keep = kind < 0xe0 ||
        kind == 0xe0 ||
        (kind == 0xe2 && head.startsWith('ICC_PROFILE')) ||
        kind == 0xee ||
        (kind > 0xef && kind != 0xfe);
    if (keep) parts.add(Uint8List.sublistView(b, at, end));
    at = end;
    if (kind != 0xda) continue;
    // Data gambar sehingga penanda sebenar yang seterusnya.
    final data = at;
    while (!(b[at] == 0xff &&
        b[at + 1] != 0 &&
        b[at + 1] != 0xff &&
        (b[at + 1] < 0xd0 || b[at + 1] > 0xd7))) {
      at++;
    }
    parts.add(Uint8List.sublistView(b, data, at));
  }
  if (turn != null && turn > 1 && turn < 9) {
    out.add([
      0xff, 0xe1, 0, 34, 0x45, 0x78, 0x69, 0x66, 0, 0, // Exif
      0x4d, 0x4d, 0, 42, 0, 0, 0, 8, 0, 1, //
      1, 0x12, 0, 3, 0, 0, 0, 1, 0, turn, 0, 0, 0, 0, 0, 0,
    ]);
  }
  parts.forEach(out.add);
  out.add([0xff, 0xd9]);
  return out.takeBytes();
}

/// Arah putaran (tag 0x0112) daripada blok TIFF.
int? _turn(Uint8List tiff) {
  if (tiff.length < 14) return null;
  final data = ByteData.sublistView(tiff);
  final order = tiff[0] == 0x49 ? Endian.little : Endian.big;
  final start = data.getUint32(4, order);
  if (start + 2 > tiff.length) return null;
  final entries = data.getUint16(start, order);
  for (var i = 0; i < entries; i++) {
    final entry = start + 2 + i * 12;
    if (entry + 12 > tiff.length) return null;
    if (data.getUint16(entry, order) == 0x0112) {
      return data.getUint16(entry + 8, order);
    }
  }
  return null;
}

Uint8List? _png(Uint8List b) {
  final out = BytesBuilder(copy: false)..add(Uint8List.sublistView(b, 0, 8));
  final data = ByteData.sublistView(b);
  for (var at = 8;;) {
    final end = at + 12 + data.getUint32(at);
    if (end > b.length) return null;
    final name = _ascii(b, at + 4, at + 8);
    if (!const {'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME'}.contains(name)) {
      out.add(Uint8List.sublistView(b, at, end));
    }
    if (name == 'IEND') return out.takeBytes();
    at = end;
  }
}

Uint8List? _webp(Uint8List b) {
  final data = ByteData.sublistView(b);
  final size = 8 + data.getUint32(4, Endian.little);
  if (size > b.length) return null;
  final parts = BytesBuilder(copy: false);
  for (var at = 12; at + 8 <= size;) {
    final length = data.getUint32(at + 4, Endian.little);
    final end = at + 8 + length + (length & 1);
    if (end > b.length) return null;
    final name = _ascii(b, at, at + 4);
    if (name == 'VP8X') {
      parts.add(Uint8List.fromList(b.sublist(at, end))..[8] &= ~0x0c);
    } else if (name != 'EXIF' && name != 'XMP ') {
      parts.add(Uint8List.sublistView(b, at, end));
    }
    at = end;
  }
  final body = parts.takeBytes();
  return (BytesBuilder(copy: false)
        ..add(Uint8List.sublistView(b, 0, 4))
        ..add(Uint8List(4)
          ..buffer.asByteData().setUint32(0, body.length + 4, Endian.little))
        ..add(Uint8List.sublistView(b, 8, 12))
        ..add(body))
      .takeBytes();
}
