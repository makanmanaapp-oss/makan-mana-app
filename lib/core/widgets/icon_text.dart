import 'package:flutter/material.dart';

/// Ikon di depan ayat, dalam warna ayat itu dan membalut bersamanya.
class IconText extends StatelessWidget {
  const IconText(
    this.icon,
    this.text, {
    super.key,
    required this.style,
    this.count = 1,
    this.iconColor,
    this.maxLines,
  });

  final IconData icon;
  final String text;
  final TextStyle style;

  /// Berapa kali ikon diulang: bintang rating.
  final int count;
  final Color? iconColor;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final size = (style.fontSize ?? 14) + 2;
    return Text.rich(
      TextSpan(children: [
        for (var i = 0; i < count; i++)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: i == count - 1 ? 4 : 0),
              child: Icon(
                icon,
                size: size,
                color: iconColor ?? style.color,
                semanticLabel: count > 1 && i == 0 ? '$count/5' : null,
              ),
            ),
          ),
        TextSpan(text: text),
      ]),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: style,
    );
  }
}
