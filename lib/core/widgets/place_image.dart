import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../app/localization/app_localizations.dart';
import '../utils/shop_picture.dart';

/// Gambar kedai: foto sebenar jika ada; jika tiada, gambar hiasan ikut jenis
/// kedai ([ShopPicture]) yang dilabel pada gambar besar. Monogram hanya untuk
/// yang bukan kedai ([shop] = false) dan jika gambar hiasan gagal dimuat.
class PlaceImage extends StatelessWidget {
  const PlaceImage({
    super.key,
    required this.name,
    this.photoUrl,
    this.width,
    this.height,
    this.borderRadius = 16,
    this.monogramFontSize,
    this.category,
    this.shop = true,
  });

  final String name;

  /// Jenis kedai seperti dalam data, contohnya "Mamak". Null: ikut nama.
  final String? category;

  /// False untuk gambar yang bukan kedai, contohnya resit.
  final bool shop;
  final String? photoUrl;
  final double? width;
  final double? height;
  final double borderRadius;
  final double? monogramFontSize;

  /// Palet gradient kurasi - warna korporat matang, dipilih stabil
  /// ikut hash nama supaya kedai sama sentiasa warna sama.
  static const List<List<Color>> _gradients = [
    [Color(0xFFB91C1C), Color(0xFFE7352C)], // sambal merah
    [Color(0xFF9A3412), Color(0xFFEA580C)], // oren rempah
    [Color(0xFF92400E), Color(0xFFD97706)], // kunyit
    [Color(0xFF166534), Color(0xFF16A34A)], // pandan
    [Color(0xFF155E75), Color(0xFF0891B2)], // teal
    [Color(0xFF3730A3), Color(0xFF6366F1)], // indigo
    [Color(0xFF701A75), Color(0xFFA21CAF)], // ungu manggis
    [Color(0xFF1F2937), Color(0xFF4B5563)], // arang
  ];

  String get _initials {
    final words = name
        .replaceAll(RegExp(r'[^\w\s]'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'M';
    if (words.length == 1) {
      return words.first.substring(0, 1).toUpperCase();
    }
    return (words[0].substring(0, 1) + words[1].substring(0, 1)).toUpperCase();
  }

  Widget _monogram(BoxConstraints constraints) {
    final colors = _gradients[name.hashCode.abs() % _gradients.length];
    final h = height ?? constraints.maxHeight;
    final fontSize =
        monogramFontSize ?? ((h.isFinite ? h : 96) * 0.32).clamp(14.0, 44.0);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          // Corak lengkung halus supaya tidak nampak kosong.
          Positioned(
            right: -20,
            bottom: -26,
            child: Container(
              height: 110,
              width: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            left: -30,
            top: -34,
            child: Container(
              height: 90,
              width: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Center(
            child: Text(
              _initials,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
                color: Colors.white.withValues(alpha: 0.95),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Tanpa foto sendiri: gambar hiasan ikut jenis kedai.
  Widget _fallback(BuildContext context, BoxConstraints constraints) {
    if (!shop) return _monogram(constraints);
    double side(double? asked, double most) =>
        asked != null && asked.isFinite ? asked : (most.isFinite ? most : 96);
    final w = side(width, constraints.maxWidth),
        h = side(height, constraints.maxHeight);
    // Gambar 4:3 yang menutup kotak: nyahkod sebesar yang dipaparkan sahaja.
    final wanted = (w > h * 4 / 3 ? w : h * 4 / 3) *
        MediaQuery.devicePixelRatioOf(context);
    final picture = Image(
      image: pictureOf(name, category, wanted),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, __, ___) => _monogram(constraints),
    );
    final label = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return SizedBox(
      width: w,
      height: h,
      child: Stack(fit: StackFit.expand, children: [
        // Dibalikkan bagi separuh kedai, supaya jiran sejenis tidak kembar.
        ColoredBox(
          color: const Color(0xFF3B2A20),
          child: Transform.flip(
            flipX: name.codeUnits.fold(0, (a, b) => a + b).isOdd,
            child: picture,
          ),
        ),
        if (label != null && w >= 100 && h >= 84)
          Positioned(
            left: 8,
            bottom: 8,
            right: 8,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Container(
                key: const Key('shop-picture-label'),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label.t('shopPictureLabel'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.3),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  /// Lebar fail gambar hiasan.
  static const assetWidth = 960;

  /// Gambar hiasan kedai itu, dinyahkod untuk kotak selebar [pixels]. Lebar
  /// dibundarkan ke atas kepada beberapa saiz sahaja: senarai, kad dan muat awal
  /// berkongsi gambar yang sama dalam ingatan.
  static ImageProvider pictureOf(String name, String? category, double pixels) {
    const step = assetWidth ~/ 6;
    final steps = pixels.isFinite ? (pixels / step).ceil().clamp(1, 6) : 6;
    return ResizeImage(
      AssetImage(ShopPicture.of(name, category).asset),
      width: steps * step,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: LayoutBuilder(
        builder: (layoutContext, constraints) {
          final url = photoUrl;
          if (url == null || url.isEmpty) {
            return _fallback(context, constraints);
          }
          return CachedNetworkImage(
            imageUrl: url,
            width: width,
            height: height,
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 200),
            placeholder: (c, u) => _monogram(constraints),
            errorWidget: (c, u, e) => _fallback(c, constraints),
          );
        },
      ),
    );
  }
}
