import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Kad yang boleh dileret: kiri untuk menolak, kanan untuk memilih. Seretan
/// menegak dibiarkan untuk menatal isi kad.
class SwipeCard extends StatefulWidget {
  const SwipeCard({
    super.key,
    required this.cardId,
    required this.front,
    this.back,
    required this.leftLabel,
    required this.rightLabel,
    required this.leftColor,
    required this.rightColor,
    required this.onLeft,
    required this.onRight,
    this.enabled = true,
    this.haptics = true,
  });

  /// Apabila ini berubah, kad baru bermula di tengah.
  final String cardId;
  final Widget front;

  /// Kad seterusnya, kelihatan di belakang ketika kad depan ditarik.
  final Widget? back;
  final String leftLabel, rightLabel;
  final Color leftColor, rightColor;
  final FutureOr<void> Function() onLeft;

  /// Selesai apabila skrin yang dibuka sudah ditutup semula.
  final FutureOr<void> Function() onRight;
  final bool enabled, haptics;

  @override
  State<SwipeCard> createState() => SwipeCardState();
}

class SwipeCardState extends State<SwipeCard>
    with SingleTickerProviderStateMixin {
  static const _threshold = 0.28, _fling = 700.0;
  late final _move = AnimationController.unbounded(vsync: this);
  double _width = 400;
  bool _leaving = false, _past = false;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(SwipeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cardId != widget.cardId) {
      _move
        ..stop()
        ..value = 0;
      _leaving = _past = false;
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  Future<void> swipeLeft() => _leave(-1);
  Future<void> swipeRight() => _leave(1);

  Future<void> _leave(int side) async {
    if (_leaving || !widget.enabled) return;
    _leaving = true;
    final id = widget.cardId;
    if (widget.haptics) unawaited(HapticFeedback.lightImpact());
    if (!_still) {
      await _move.animateTo(side * _width * 1.3,
          duration: const Duration(milliseconds: 220), curve: Curves.easeIn);
    }
    if (!mounted) return;
    await (side < 0 ? widget.onLeft() : widget.onRight());
    if (!mounted || widget.cardId != id) return;
    // Kad yang sama masih di sini: kembali dari profil kedai, atau tidak
    // berjaya ditolak.
    _leaving = _past = false;
    await _return();
  }

  Future<void> _return() async {
    if (_still) {
      _move.value = 0;
      return;
    }
    await _move.animateTo(0,
        duration: const Duration(milliseconds: 260), curve: Curves.easeOutBack);
  }

  void _drag(DragUpdateDetails d) {
    if (_leaving || !widget.enabled) return;
    _move.value += d.primaryDelta ?? 0;
    final past = _move.value.abs() > _width * _threshold;
    if (past && !_past && widget.haptics) {
      unawaited(HapticFeedback.selectionClick());
    }
    _past = past;
  }

  void _release(DragEndDetails d) {
    if (_leaving || !widget.enabled) return;
    final v = d.primaryVelocity ?? 0, x = _move.value;
    final flung = v.abs() > _fling && x.abs() > 24 && v.sign == x.sign;
    if (flung || x.abs() > _width * _threshold) {
      unawaited(_leave(x < 0 ? -1 : 1));
    } else {
      _past = false;
      unawaited(_return());
    }
  }

  Widget _stamp(String text, Color color, double show, bool left) => Positioned(
        top: 26,
        left: left ? 18 : null,
        right: left ? null : 18,
        child: IgnorePointer(
          child: Opacity(
            opacity: show.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: left ? -0.18 : 0.18,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color, width: 3),
                ),
                child: Text(
                  text,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                      color: color, fontSize: 24, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _width = box.maxWidth;
        return GestureDetector(
          onHorizontalDragUpdate: _drag,
          onHorizontalDragEnd: _release,
          onHorizontalDragCancel: () {
            if (!_leaving) unawaited(_return());
          },
          child: AnimatedBuilder(
            animation: _move,
            builder: (context, _) {
              final x = _move.value;
              final pull = (x.abs() / (_width * _threshold)).clamp(0.0, 1.0);
              return Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  if (widget.back != null)
                    ExcludeSemantics(
                      child: IgnorePointer(
                        child: Transform.translate(
                          offset: Offset(0, 12 * (1 - pull)),
                          child: Transform.scale(
                              scale: 0.95 + 0.05 * pull, child: widget.back),
                        ),
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(x, x.abs() * 0.04),
                    child: Transform.rotate(
                      angle: _still ? 0 : x / _width * 0.16,
                      child: Stack(fit: StackFit.expand, children: [
                        KeyedSubtree(
                            key: ValueKey(widget.cardId), child: widget.front),
                        if (x > 0)
                          _stamp(
                              widget.rightLabel, widget.rightColor, pull, true),
                        if (x < 0)
                          _stamp(
                              widget.leftLabel, widget.leftColor, pull, false),
                      ]),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      });
}
