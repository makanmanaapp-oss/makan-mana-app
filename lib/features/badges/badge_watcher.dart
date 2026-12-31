import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../saved_places/saved_places_providers.dart';
import 'badge_board.dart';
import 'badge_nudges.dart';
import 'badge_widgets.dart';

/// Dalam rangka utama app: mengira badge di latar belakang dan meraikan yang
/// baharu, tetapi hanya apabila tab utama di hadapan. Orang yang sedang menulis
/// atau memilih kedai tidak diganggu.
class BadgeWatcher extends ConsumerStatefulWidget {
  const BadgeWatcher({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<BadgeWatcher> createState() => _BadgeWatcherState();
}

class _BadgeWatcherState extends ConsumerState<BadgeWatcher> {
  /// Home dimuat dahulu; badge boleh menunggu.
  static const _settle = Duration(seconds: 5), _gather = Duration(seconds: 3);

  final _waiting = <BadgeSource>{};
  StreamSubscription<Set<BadgeSource>>? _nudges;
  Timer? _start, _soon, _again;
  bool _ready = false, _showing = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(ownMyShopsProvider) == null) return;
    _start = Timer(_settle, () {
      if (mounted) setState(() => _ready = true);
    });
    _nudges = ref.read(badgeNudgesProvider).stream.listen((sources) {
      _waiting.addAll(sources);
      _soon?.cancel();
      _soon = Timer(_gather, () {
        if (!mounted) return;
        final due = {..._waiting};
        _waiting.clear();
        unawaited(ref.read(badgeBoardProvider.notifier).recount(due));
      });
    });
  }

  @override
  void dispose() {
    _start?.cancel();
    _soon?.cancel();
    _again?.cancel();
    _nudges?.cancel();
    super.dispose();
  }

  /// Helaian menulis dibuka di dalam tab, jadi laluan utama masih di hadapan.
  static bool get _typing =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  Future<void> _celebrate() async {
    final fresh = ref.read(badgeBoardProvider).valueOrNull?.fresh ?? const [];
    if (!mounted || _showing || fresh.isEmpty) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (_typing) {
      _again?.cancel();
      _again = Timer(_gather, () {
        if (mounted) setState(() {});
      });
      return;
    }
    _showing = true;
    unawaited(ref.read(badgeBoardProvider.notifier).celebrated());
    await showNewBadges(context, fresh);
    _showing = false;
  }

  @override
  Widget build(BuildContext context) {
    // Dibina semula apabila skrin lain dibuka atau ditutup di atas tab utama.
    final front = ModalRoute.isCurrentOf(context) ?? true;
    if (_ready &&
        front &&
        (ref.watch(badgeBoardProvider).valueOrNull?.fresh.isNotEmpty ??
            false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate());
    }
    return widget.child;
  }
}
