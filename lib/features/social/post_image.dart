import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/constants/app_colors.dart';

/// Kod pendek pada mesej gagal, supaya satu tangkapan skrin sudah cukup untuk
/// membezakan talian, fail hilang (404) dan pelayan menolak (402/403).
String failureCode(Object error) {
  final code = error is FirebaseFunctionsException
      ? error.code
      : RegExp(r'statusCode: (\d{3})').firstMatch('$error')?[1];
  return code == null ? '' : ' ($code)';
}

/// Gambar siaran. Apabila gagal, ruangnya mengecil, menyatakan sebabnya dan
/// boleh dicuba lagi, bukan tinggal kosong.
class PostImage extends StatefulWidget {
  const PostImage(
    this.url, {
    super.key,
    this.height,
    this.loadingHeight,
    this.failedHeight,
    this.fit = BoxFit.cover,
    this.memWidth,
    this.compact = false,
    this.onDark = false,
  });

  final String url;
  final double? height;
  final double? loadingHeight;
  final double? failedHeight;
  final BoxFit fit;
  final int? memWidth;

  /// Petak kecil: ikon sahaja.
  final bool compact;

  /// Di atas latar hitam (pemapar skrin penuh).
  final bool onDark;

  @override
  State<PostImage> createState() => _PostImageState();
}

class _PostImageState extends State<PostImage> {
  int _attempt = 0;

  Future<void> _retry() async {
    await CachedNetworkImage.evictFromCache(widget.url);
    if (mounted) setState(() => _attempt++);
  }

  Color? get _surface => widget.onDark ? null : AppColors.threadsSurface;

  @override
  Widget build(BuildContext context) => CachedNetworkImage(
        key: ValueKey(_attempt),
        imageUrl: widget.url,
        width: double.infinity,
        height: widget.height,
        fit: widget.fit,
        memCacheWidth: widget.memWidth,
        placeholder: (_, __) => Container(
          height: widget.loadingHeight,
          color: _surface,
          child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        errorWidget: (context, _, error) =>
            _PostImageFailed(image: widget, error: error, onRetry: _retry),
      );
}

class _PostImageFailed extends StatelessWidget {
  const _PostImageFailed({
    required this.image,
    required this.error,
    required this.onRetry,
  });

  final PostImage image;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = image.onDark ? Colors.white70 : AppColors.threadsMuted;
    final text = '${l.t('mediaLoadError')}${failureCode(error)}';
    final icon = Icon(Icons.image_not_supported_outlined,
        size: image.onDark ? 40 : 22, color: muted);
    if (image.compact) {
      return Semantics(
        label: text,
        child: ColoredBox(
          color: AppColors.threadsSurface,
          child: Center(child: icon),
        ),
      );
    }
    return Container(
      constraints: BoxConstraints(minHeight: image.failedHeight ?? 0),
      color: image.onDark ? null : AppColors.threadsSurface,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(height: 6),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: muted, fontSize: 13, fontWeight: FontWeight.w600),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              minimumSize: const Size(88, 44),
              foregroundColor:
                  image.onDark ? Colors.white : AppColors.threadsLink,
            ),
            child: Text(l.t('retryAction')),
          ),
        ],
      ),
    );
  }
}
