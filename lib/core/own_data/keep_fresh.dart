import 'dart:async';

import 'package:flutter/material.dart';

/// Tarik ke bawah untuk membaca semula; tanpa [onRefresh], [child] sahaja.
class PullToRefresh extends StatelessWidget {
  const PullToRefresh({super.key, required this.onRefresh, required this.child});

  final Future<void> Function()? onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) => switch (onRefresh) {
        final onRefresh? => RefreshIndicator(
            onRefresh: onRefresh,
            child: child,
          ),
        null => child,
      };
}

/// Membaca semula sesuatu setiap [every], hanya selagi skrin ini di hadapan dan
/// app sedang dibuka. Pelayan sendiri tiada sambungan hidup.
class KeepFresh extends StatefulWidget {
  const KeepFresh({
    super.key,
    required this.every,
    required this.onTick,
    required this.child,
  });

  final Duration every;

  /// Null: tiada apa-apa untuk dibaca semula.
  final VoidCallback? onTick;
  final Widget child;

  @override
  State<KeepFresh> createState() => _KeepFreshState();
}

class _KeepFreshState extends State<KeepFresh> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.onTick != null) {
      _timer = Timer.periodic(widget.every, (_) => _tick());
    }
  }

  void _tick() {
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) widget.onTick?.call();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
