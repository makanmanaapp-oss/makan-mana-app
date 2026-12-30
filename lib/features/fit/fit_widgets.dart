import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/mm_icons.dart';
import '../coach/coach_text.dart';
import 'fit_providers.dart';

/// Kad seksyen putih standard Monitor.
class FitSectionCard extends StatelessWidget {
  const FitSectionCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.all(16),
  });

  final String? title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    // SP10.2: kad theme-aware — gelap dlm mod gelap, teks onCard.
    final mm = context.mm;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: padding,
      decoration: BoxDecoration(
        color: mm.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: mm.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    title!,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: mm.onCard,
                    ),
                  ),
                ),
                // Had lebar: label terjemahan panjang turun baris dan tidak
                // melimpah, manakala label pendek kekal sebaris.
                if (trailing != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 170),
                    child: trailing!,
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

/// Kad Fit Coach di Home - ringkasan hari ini + CTA buka coach.
class FitCoachCard extends ConsumerWidget {
  const FitCoachCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final access = ref.watch(fitAccessProvider);
    // Kad ringkasan (hiasan): bacaan gagal jatuh ke teks persediaan/teaser.
    final profile = ref.watch(fitProfileProvider).valueOrNull;
    final metrics = ref.watch(todayMetricsProvider).valueOrNull;
    final score = ref.watch(dailyFitScoreProvider);

    String subtitle;
    if (access != FitAccess.full) {
      subtitle = l.t('fitCoachTeaser');
    } else if (profile == null) {
      subtitle = l.t('fitSetupPrompt');
    } else {
      final steps = metrics?.steps ?? 0;
      final workout = metrics?.workoutCompleted == true
          ? l.t('fitWorkoutDone')
          : l.t('fitWorkoutPending');
      subtitle =
          '${_fmt(steps)} ${l.t('fitStepsUnit')} · $workout · Fit Score ${score ?? '-'}';
    }

    return GestureDetector(
      onTap: () {
        if (access != FitAccess.full) {
          context.push('/fit/monitor'); // pratonton berkunci
        } else if (profile == null) {
          context.push('/fit/onboarding');
        } else {
          context.push('/fit/today');
        }
      },
      // BRIGHT MODE spec: Fit Coach dalam identiti MakanMana — permukaan
      // putih/tema, aksen merah halus, badge PRO kuning kompak. TIADA
      // identiti hijau berasingan.
      // Refinement: kad Fit Coach lebih bersih & premium — ikon lebih besar,
      // permukaan tanpa sempadan tebal (bayang lembut Bright / sempadan halus
      // Dark), badge "EXCLUSIVE" oren. Callback & plan-gating TIDAK berubah.
      child: Builder(builder: (builderContext) {
        final mm = builderContext.mm;
        final dark = builderContext.isDarkMode;
        const exclusive = Color(0xFFF59E14); // oren jenama
        return Container(
          decoration: BoxDecoration(
            color: mm.card,
            borderRadius: BorderRadius.circular(22),
            border: dark ? Border.all(color: mm.border) : null,
            boxShadow: dark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                child: Row(
                  children: [
                    // Ikon lebih besar & lebih menonjol.
                    Container(
                      height: 58,
                      width: 58,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppColors.primaryRed.withValues(alpha: 0.16),
                            AppColors.primaryRed.withValues(alpha: 0.06),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Center(
                        child: MmIcon(MmIconType.fitCoach,
                            size: 32, color: AppColors.primaryRed),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.t('fitCoachTitle'),
                            style: TextStyle(
                              color: mm.onCard,
                              fontWeight: FontWeight.w800,
                              fontSize: 16.5,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: mm.onCardMuted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right, color: mm.iconMuted),
                  ],
                ),
              ),
              // Badge EXCLUSIVE — jelas tetapi tidak terlalu besar.
              Positioned(
                top: 10,
                right: 12,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: exclusive.withValues(alpha: dark ? 0.22 : 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: exclusive.withValues(alpha: 0.65), width: 1),
                  ),
                  child: Text(
                    l.t('fitExclusive'),
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                      color: exclusive,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  static String _fmt(int n) => n
      .toString()
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
}

/// Kad metrik kecil (grid Monitor).
class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.color = AppColors.primaryRed,
    this.target,
    this.onTap,
  });

  /// Sasaran hari ini, dipapar sebagai jalur dan "daripada ...".
  final ({int done, int goal})? target;
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final t = target;
    final of = t == null
        ? null
        : CoachText('enOfTarget', {'n': coachNumber(t.goal)})
            .of(AppLocalizations.of(context));
    return Semantics(
      button: onTap != null,
      label: [label, value, if (of != null) of].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: mm.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: mm.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const Spacer(),
                if (onTap != null)
                  Icon(Icons.add_circle_outline,
                      size: 17, color: mm.iconMuted),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: mm.onCard,
                ),
              ),
            ),
            Text(
              label,
              style: TextStyle(
                  fontSize: 12,
                  color: mm.onCardMuted,
                  fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
            if (t != null) ...[
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: t.goal <= 0 ? 1 : (t.done / t.goal).clamp(0, 1),
                  minHeight: 6,
                  backgroundColor: mm.border.withValues(alpha: 0.6),
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
              const SizedBox(height: 4),
              Text(of!,
                  style: TextStyle(fontSize: 12, color: mm.onCardMuted)),
            ],
          ],
        ),
          ),
        ),
      ),
    );
  }
}

/// Nasihat jurulatih, dengan satu butang untuk terus membuatnya.
class CoachInsightCard extends StatelessWidget {
  const CoachInsightCard({
    super.key,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    // Permukaan ikut mod; aksen hijau kekal terkawal dalam mod gelap.
    final dark = context.isDarkMode;
    final ink = dark ? context.mm.onCard : const Color(0xFF14532D);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: dark ? context.mm.card : const Color(0xFFEFFAF3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark
              ? AppColors.healthyGreen.withValues(alpha: 0.35)
              : const Color(0xFFB8E6CB),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 10),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF15803D),
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(actionLabel!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w800)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pratonton berkunci untuk Free/Plus - tunjuk nilai dahulu, blur detail.
class LockedProOverlay extends StatelessWidget {
  const LockedProOverlay({
    super.key,
    required this.child,
    required this.locked,
    this.paywallArgs,
  });

  final Widget child;
  final bool locked;

  /// Prompt 12: bawa PaywallArgs (requiredPlan Pro) ke skrin paywall.
  final Object? paywallArgs;

  @override
  Widget build(BuildContext context) {
    if (!locked) return child;
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    // SP10.5: bila child lebih pendek daripada kandungan overlay
    // (cth. satu kad kecil), Stack ikut saiz child dan overlay
    // melimpah (overflow 129px di Meal Wallet). minHeight menjamin
    // ruang cukup untuk kad kunci penuh.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 310),
      child: Stack(
      children: [
        // Kandungan sampel kekal nampak samar - "show value first".
        Opacity(opacity: 0.35, child: IgnorePointer(child: child)),
        Positioned.fill(
          child: Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: mm.elevatedCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: mm.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 52,
                    width: 52,
                    decoration: BoxDecoration(
                      color: AppColors.warmYellow.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.workspace_premium,
                        color: Color(0xFFB45309), size: 28),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l.t('fitLockedTitle'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: mm.onCard),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l.t('fitLockedBody'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12.5,
                        color: mm.onCardMuted,
                        height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () =>
                        context.push('/paywall', extra: paywallArgs),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryRed,
                      minimumSize: const Size(200, 44),
                    ),
                    child: Text(l.t('fitUpgradeCta'),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      ),
    );
  }
}
