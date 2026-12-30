import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../constants/app_colors.dart';
import 'food_avatar.dart';
import 'mm_icons.dart';

/// Widget keadaan boleh guna semula (Prompt 13): loading/empty/error/locked.
/// Elak skrin putih kosong / spinner tanpa konteks pada skrin async.

class AppLoadingState extends StatelessWidget {
  const AppLoadingState({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (message != null) ...[
            const SizedBox(height: 14),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.mm.onCardMuted, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

/// Watak yang menemani skrin kosong atau gagal, satu bagi setiap suasana.
class MoodFace {
  const MoodFace._();

  /// Belum ada apa-apa di sini.
  static const empty = FoodAvatarSpec(
      food: AvatarFood.aisKacang, mouth: AvatarMouth.senyum, backdrop: 7);

  /// Tiada mesej, siaran atau orang lagi.
  static const chat = FoodAvatarSpec(
      food: AvatarFood.tehTarik, mouth: AvatarMouth.senyum, backdrop: 0);

  /// Belum ada yang digemari atau disimpan.
  static const love = FoodAvatarSpec(
      food: AvatarFood.ondeOnde, eyes: AvatarEyes.cinta, backdrop: 2);

  /// Berkumpulan: grup dan bil bersama.
  static const party = FoodAvatarSpec(
      food: AvatarFood.nasiLemak,
      eyes: AvatarEyes.ceria,
      mouth: AvatarMouth.ketawa,
      backdrop: 5);

  /// Gagal dimuat, atau halaman yang sudah tiada.
  static const lost = FoodAvatarSpec(
      food: AvatarFood.rotiCanai,
      eyes: AvatarEyes.mengantuk,
      mouth: AvatarMouth.kagum);
}

/// Susun atur bersama untuk skrin kosong, gagal dan terkunci.
class _StateLayout extends StatelessWidget {
  const _StateLayout({
    required this.face,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
    this.padding,
  });

  final FoodAvatarSpec face;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    return Center(
      child: SingleChildScrollView(
        padding: padding ??
            EdgeInsets.symmetric(horizontal: 32, vertical: compact ? 16 : 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
                child: FoodAvatar(spec: face, radius: compact ? 34 : 46)),
            SizedBox(height: compact ? 12 : 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: compact ? 15 : 16,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: mm.onCard),
            ),
            if (message case final message?) ...[
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14, height: 1.45, color: mm.onCardMuted),
              ),
            ],
            if (action case final action?) ...[
              const SizedBox(height: 18),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    this.emoji = '',
    this.icon,
    this.face = MoodFace.empty,
    required this.title,
    this.message,
    this.ctaLabel,
    this.onCta,
    this.compact = false,
    this.padding,
  });

  /// Warisan lama — TIDAK lagi dipapar (spec Bright Mode: tiada emoji).
  final String emoji;

  /// Warisan lama — digantikan oleh [face].
  final MmIconType? icon;
  final FoodAvatarSpec face;
  final String title;
  final String? message;
  final String? ctaLabel;
  final VoidCallback? onCta;

  /// Di dalam senarai atau kad, bukan memenuhi skrin.
  final bool compact;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => _StateLayout(
        face: face,
        title: title,
        message: message,
        compact: compact,
        padding: padding,
        action: ctaLabel == null || onCta == null
            ? null
            : FilledButton(onPressed: onCta, child: Text(ctaLabel!)),
      );
}

class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    this.retryKey,
    this.compact = false,
    this.padding,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;
  final Key? retryKey;
  final bool compact;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => _StateLayout(
        face: MoodFace.lost,
        title: message,
        compact: compact,
        padding: padding,
        action: OutlinedButton.icon(
          key: retryKey,
          onPressed: onRetry,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(64, 46),
            padding: const EdgeInsets.symmetric(horizontal: 22),
            textStyle: const TextStyle(
                fontFamily: kFontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w700),
          ),
          icon: const Icon(Icons.refresh, size: 18),
          label: Text(retryLabel),
        ),
      );
}

/// Data LAMA masih dipapar, tetapi bacaan terbaharu GAGAL.
///
/// Berbeza daripada [AppErrorState]: di sana tiada apa-apa untuk ditunjuk,
/// jadi ralat mengambil seluruh ruang. Di sini pengguna MEMANG ada
/// kandungan (cache Firestore), dan menyembunyikannya adalah regresi -
/// tetapi membiarkannya tanpa penanda memberitahu pengguna senarai itu
/// terkini sedangkan ia tidak.
class StaleDataNotice extends StatelessWidget {
  const StaleDataNotice({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel,
  });

  final String message;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined,
              size: 16, color: context.mm.onCardMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.mm.onCardMuted),
            ),
          ),
          if (onRetry != null && retryLabel != null)
            TextButton(onPressed: onRetry, child: Text(retryLabel!)),
        ],
      ),
    );
  }
}

/// Keadaan preview terkunci (Free/Plus) dengan CTA Unlock Pro.
class AppLockedPreviewState extends StatelessWidget {
  const AppLockedPreviewState({
    super.key,
    required this.title,
    required this.message,
    required this.ctaLabel,
    required this.onUnlock,
    this.emoji = '',
  });

  final String title;
  final String message;
  final String ctaLabel;
  final VoidCallback onUnlock;
  final String emoji;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 56,
              width: 56,
              decoration: BoxDecoration(
                color: AppColors.warmYellow.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Center(
                  child: MmIcon(MmIconType.proSeal,
                      size: 28, color: AppColors.darkText)),
            ),
            const SizedBox(height: 14),
            Text(title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13, color: context.mm.onCardMuted, height: 1.4),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(onPressed: onUnlock, child: Text(ctaLabel)),
            ),
          ],
        ),
      ),
    );
  }
}
