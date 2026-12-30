import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../constants/app_colors.dart';

/// Tajuk kecil di atas satu kumpulan. Satu gaya untuk seluruh app.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.top = 0});

  final String text;

  /// Ruang tambahan di atas, apabila tajuk tidak didahului [MenuGroup].
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(4, top, 4, 8),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: context.mm.onCardMuted,
            ),
          ),
        ),
      );
}

/// Baris-baris dalam satu kad, dipisahkan garis halus.
class MenuGroup extends StatelessWidget {
  const MenuGroup({
    super.key,
    this.label,
    required this.children,
    this.dividerIndent = 64,
    this.bottom = 20,
  });

  final String? label;
  final List<Widget> children;

  /// Garis bermula di bawah teks, bukan di bawah ikon.
  final double dividerIndent;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final mm = context.mm;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label case final label?) SectionLabel(label),
          // Bingkai dilukis oleh Material di atas isinya, jadi ia tidak
          // terpotong di bucu dan percikan sentuhan kekal kelihatan.
          Material(
            color: mm.card,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MMRadius.card),
              side: BorderSide(color: mm.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 0.7,
                      indent: dividerIndent,
                      color: mm.border,
                    ),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu baris dalam [MenuGroup]: ikon, nama, dan nilai atau anak panah.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    this.icon,
    required this.label,
    this.subtitle,
    this.value,
    this.valueColor,
    this.trailing,
    this.onTap,
    this.enabled = true,
  });

  final IconData? icon;
  final String label;
  final String? subtitle;

  /// Pilihan semasa, di sebelah kanan.
  final String? value;
  final Color? valueColor;

  /// Menggantikan anak panah.
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  static int _share(String text) => text.length.clamp(8, 14);

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final tap = enabled ? onTap : null;
    return Semantics(
      button: tap != null,
      enabled: enabled,
      child: InkWell(
        onTap: tap,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                children: [
                  if (icon case final icon?) ...[
                    MenuIcon(icon),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    flex: _share(label),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            height: 1.3,
                            color: mm.onCard,
                          ),
                        ),
                        if (subtitle case final text? when text.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              text,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: mm.onCardMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (value case final value? when value.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    // Berkongsi lebar dengan nama mengikut panjang masing-
                    // masing, supaya perkataan tidak patah di tengah, dan
                    // berakhir di tepi kanan bersama baris lain.
                    Expanded(
                      flex: _share(value),
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: valueColor == null
                              ? FontWeight.w400
                              : FontWeight.w700,
                          color: valueColor ?? mm.onCardMuted,
                        ),
                      ),
                    ),
                  ],
                  if (trailing case final trailing?) ...[
                    const SizedBox(width: 10),
                    trailing,
                  ] else if (onTap != null) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right, size: 20, color: mm.iconMuted),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ikon merah dalam petak lembut di awal baris menu.
class MenuIcon extends StatelessWidget {
  const MenuIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        height: 34,
        width: 34,
        decoration: BoxDecoration(
          color: AppColors.primaryRed
              .withValues(alpha: context.isDarkMode ? 0.18 : 0.09),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 19, color: AppColors.primaryRed),
      );
}
