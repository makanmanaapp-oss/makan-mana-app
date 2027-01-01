import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers.dart';
import '../social_providers.dart' show ownThreadsProvider;
import 'threads_text.dart';

/// Laluan carian dengan [query] sudah diisi.
String threadSearchRoute([String query = '']) => query.isEmpty
    ? '/social/search'
    : '/social/search?q=${Uri.encodeQueryComponent(query)}';

/// Cari uid bagi satu nama pengguna; null jika nama itu tiada.
final usernameLookupProvider = Provider<Future<String?> Function(String)>(
  (ref) => (name) async {
    if (!ref.read(firebaseReadyProvider)) throw StateError('unavailable');
    if (ref.read(ownThreadsProvider) case final own?) return own.named(name);
    final doc = await FirebaseFirestore.instance
        .collection('usernames')
        .doc(name.toLowerCase())
        .get()
        .timeout(const Duration(seconds: 10));
    return doc.data()?['uid'] as String?;
  },
);

/// Teks siaran atau komen: #tag, @nama dan pautan boleh diketik, dan teks
/// panjang dipendekkan sehingga diminta.
class PostText extends ConsumerStatefulWidget {
  const PostText(
    this.text, {
    super.key,
    required this.style,
    this.highlight = const [],
    this.collapseTo,
  });

  final String text;
  final TextStyle style;

  /// Perkataan carian untuk ditonjolkan (sudah melalui [foldText]).
  final List<String> highlight;

  /// Bilangan baris sebelum "Lihat lagi"; null memaparkan semuanya.
  final int? collapseTo;

  @override
  ConsumerState<PostText> createState() => _PostTextState();
}

class _PostTextState extends ConsumerState<PostText> {
  final _taps = <TapGestureRecognizer>[];
  late TextSpan _span;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _span = _build();
  }

  @override
  void didUpdateWidget(PostText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text ||
        old.style != widget.style ||
        old.highlight.join(' ') != widget.highlight.join(' ')) {
      _clear();
      _span = _build();
    }
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  void _clear() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  TextSpan _build() {
    final ranges = matchRanges(widget.text, widget.highlight);
    final children = <TextSpan>[];
    var at = 0;
    for (final part in postTextParts(widget.text)) {
      final end = at + part.text.length;
      TapGestureRecognizer? tap;
      TextStyle? style;
      if (part.kind != PostTextKind.plain) {
        tap = TapGestureRecognizer()..onTap = () => _tapped(part);
        _taps.add(tap);
        style = TextStyle(
            color: AppColors.threadsLink, fontWeight: FontWeight.w700);
      }
      // Bahagian ini dipecahkan lagi di sempadan perkataan yang ditonjolkan.
      final cuts = <int>{at, end};
      for (final r in ranges) {
        if (r.start > at && r.start < end) cuts.add(r.start);
        if (r.end > at && r.end < end) cuts.add(r.end);
      }
      final points = cuts.toList()..sort();
      for (var i = 0; i + 1 < points.length; i++) {
        final from = points[i], to = points[i + 1];
        final hit = ranges.any((r) => r.start <= from && r.end >= to);
        children.add(TextSpan(
          text: widget.text.substring(from, to),
          recognizer: tap,
          style: hit
              ? (style ?? const TextStyle()).copyWith(
                  backgroundColor: AppColors.warmYellow.withValues(alpha: .35),
                  fontWeight: FontWeight.w800,
                )
              : style,
        ));
      }
      at = end;
    }
    return children.length == 1 && children.single.recognizer == null
        ? TextSpan(text: widget.text, style: children.single.style)
        : TextSpan(children: children);
  }

  Future<void> _tapped(PostTextPart part) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    void say(String text) =>
        messenger?.showSnackBar(SnackBar(content: Text(text)));
    switch (part.kind) {
      case PostTextKind.tag:
        context.push(threadSearchRoute('#${part.value}'));
      case PostTextKind.mention:
        final router = GoRouter.of(context);
        try {
          final uid = await ref.read(usernameLookupProvider)(part.value);
          if (uid != null && uid.isNotEmpty) {
            router.push('/u/$uid');
          } else {
            say(l.t('threadsUserNotFound').replaceFirst('{name}', part.value));
          }
        } catch (_) {
          say(l.t('actionFailed'));
        }
      case PostTextKind.link:
        final uri = Uri.tryParse(part.value);
        var opened = false;
        try {
          opened = uri != null &&
              await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {}
        if (!opened) say(l.t('actionFailed'));
      case PostTextKind.plain:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final limit = widget.collapseTo;
    Widget text(int? lines) => Text.rich(
          _span,
          style: widget.style,
          maxLines: lines,
          overflow: lines == null ? null : TextOverflow.ellipsis,
        );
    if (limit == null) return text(null);
    final l = AppLocalizations.of(context);
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(
          style: DefaultTextStyle.of(context).style.merge(widget.style),
          children: [_span],
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: limit,
      )..layout(maxWidth: box.maxWidth);
      final long = painter.didExceedMaxLines;
      painter.dispose();
      if (!long) return text(null);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          text(_open ? null : limit),
          InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                l.t(_open ? 'threadsReadLess' : 'threadsReadMore'),
                style: widget.style.copyWith(
                    color: AppColors.threadsMuted, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      );
    });
  }
}
