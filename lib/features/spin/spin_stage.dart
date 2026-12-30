import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/providers.dart';
import 'spin_motion.dart';
import 'spin_painters.dart';
import 'spin_shape.dart';

/// Pentas spin. [shops] menjadi senarai kedai (yang terpilih dahulu), atau null
/// jika tiada kedai untuk ditunjukkan: pentas ditutup tanpa mendarat.
///
/// Memulangkan laluannya supaya halaman kad boleh dibuka di atasnya dahulu,
/// dan [SpinStage.done]: true apabila mendarat, false jika pengguna keluar.
({Route<void> route, Future<bool> done}) openSpinStage(
  BuildContext context, {
  required SpinShape shape,
  required Future<List<SpinShop>?> shops,
}) {
  final done = Completer<bool>();
  // Didengar serta-merta: ralat yang tiba sebelum bingkai pertama pun ditangani.
  final ready = shops.then<List<SpinShop>?>((s) => s, onError: (Object e) {
    debugPrint('MakanMana: kedai untuk spin: $e');
    return null;
  });
  void finish(bool landed) {
    if (!done.isCompleted) done.complete(landed);
  }

  final route = PageRouteBuilder<void>(
    // Legap: skrin di belakang berhenti dilukis sebaik sahaja pentas terbuka,
    // jadi setiap bingkai putaran melukis pentas sahaja.
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, __, ___) =>
        SpinStage(shape: shape, shops: ready, onDone: finish),
    transitionsBuilder: (_, animation, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );
  Navigator.of(context, rootNavigator: true)
      .push(route)
      .then((_) => finish(false));
  return (route: route, done: done.future);
}

class SpinStage extends ConsumerStatefulWidget {
  const SpinStage({
    super.key,
    required this.shape,
    required this.shops,
    required this.onDone,
  });

  final SpinShape shape;
  final Future<List<SpinShop>?> shops;
  final ValueChanged<bool> onDone;

  /// Paling singkat berputar sebelum mendarat, dan masa untuk melihat hasilnya.
  static const shortest = 0.75, admire = 0.7;

  @override
  ConsumerState<SpinStage> createState() => _SpinStageState();
}

class _SpinStageState extends ConsumerState<SpinStage>
    with SingleTickerProviderStateMixin {
  late SpinShape _shape = widget.shape;
  late final SpinColors _colors = spinColorsOf(ref.read(spinThemeProvider));
  late SpinScene _scene = SpinScene(colors: _colors);
  final _clock = SpinClock();
  late final Ticker _ticker = createTicker(_tick);

  List<SpinShop>? _shops;
  bool _skip = false, _landed = false, _over = false;
  double _stoppedAt = 0, _lastTick = 0;
  int? _notch;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _ticker.start();
    widget.shops.then((shops) {
      if (!mounted) return;
      if (shops == null || shops.isEmpty) return _finish();
      final old = _scene;
      setState(() {
        _shops = shops;
        _scene = SpinScene(colors: _colors, shops: shops);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _finish() {
    if (_over) return;
    _over = true;
    _ticker.stop();
    widget.onDone(true);
  }

  void _tick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1e6;
    _clock.now = now;
    if (_landed) {
      if (now - _stoppedAt >= (_skip ? 0.35 : SpinStage.admire)) _finish();
      return;
    }
    if (_shops == null) return;
    if (!_clock.landing && (_skip || now >= SpinStage.shortest)) {
      _clock.startLanding();
    }
    if (_clock.landing && (_skip || _still) && _clock.land < 1) {
      _clock.finish();
    }
    _feel(now);
    if (_clock.land >= 1) {
      HapticFeedback.mediumImpact();
      setState(() {
        _landed = true;
        _stoppedAt = now;
      });
    }
  }

  /// Getaran ringan pada setiap kepingan roda atau baris menu semasa perlahan.
  void _feel(double now) {
    final notch = spinNotch(_shape, _clock);
    if (notch == _notch) return;
    final first = _notch == null;
    _notch = notch;
    if (first || !_clock.landing || now - _lastTick < 0.05) return;
    _lastTick = now;
    HapticFeedback.selectionClick();
  }

  void _use(SpinShape shape) {
    HapticFeedback.selectionClick();
    ref.read(spinShapeProvider.notifier).choose(shape);
    setState(() {
      _shape = shape;
      _notch = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final pick = _landed ? _shops?.first.name : null;
    final dark = Color.lerp(_colors.deep, const Color(0xFF000000), 0.72)!;
    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _skip = true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.25),
              radius: 1.1,
              colors: [
                Color.lerp(_colors.deep, const Color(0xFF000000), 0.42)!,
                dark,
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 20, 28, 8),
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxWidth: 380, maxHeight: 380),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 260),
                            child: RepaintBoundary(
                              key: ValueKey(_shape),
                              child: CustomPaint(
                                size: Size.infinite,
                                isComplex: true,
                                willChange: true,
                                painter: spinPainter(
                                    _shape,
                                    _still && !_landed ? _paused : _clock,
                                    _scene),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 96),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Center(
                      heightFactor: 1,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale:
                                Tween(begin: 0.92, end: 1.0).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Column(
                          key: ValueKey(pick != null),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                pick ?? l.t('spinning'),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: pick == null ? 17 : 23,
                                  height: 1.2,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (pick == null) ...[
                              const SizedBox(height: 6),
                              Text(
                                l.t('spinSkip'),
                                style: const TextStyle(
                                    color: Color(0xCCFFFFFF), fontSize: 13),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _landed ? 0 : 1,
                  child: IgnorePointer(
                    ignoring: _landed,
                    child:
                        _Shapes(shape: _shape, colors: _colors, onChoose: _use),
                  ),
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Gambar pegun untuk telefon yang mematikan animasi.
  static final _paused = SpinClock();
}

class _Shapes extends StatelessWidget {
  const _Shapes(
      {required this.shape, required this.colors, required this.onChoose});

  final SpinShape shape;
  final SpinColors colors;
  final ValueChanged<SpinShape> onChoose;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SizedBox(
      height: 62,
      child: Center(
        child: ListView.separated(
          shrinkWrap: true,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: SpinShape.values.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, i) {
            final each = SpinShape.values[i], on = each == shape;
            return Semantics(
              button: true,
              selected: on,
              label: l.t(each.labelKey),
              child: GestureDetector(
                onTap: () => onChoose(each),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 56,
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: on ? 0.26 : 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: on ? colors.ring : Colors.transparent, width: 2),
                  ),
                  child: SpinPreview(shape: each, colors: colors),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Gambar kecil sesuatu bentuk, tidak bergerak.
class SpinPreview extends StatefulWidget {
  const SpinPreview({super.key, required this.shape, required this.colors});

  final SpinShape shape;
  final SpinColors colors;

  @override
  State<SpinPreview> createState() => _SpinPreviewState();
}

class _SpinPreviewState extends State<SpinPreview> {
  static final _clock = SpinClock();
  late SpinScene _scene = SpinScene(colors: widget.colors);

  @override
  void didUpdateWidget(SpinPreview old) {
    super.didUpdateWidget(old);
    if (old.colors != widget.colors) {
      _scene = SpinScene(colors: widget.colors);
    }
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AspectRatio(
          aspectRatio: 1,
          child:
              CustomPaint(painter: spinPainter(widget.shape, _clock, _scene)),
        ),
      );
}

/// Lapan pilihan: kejutan, dan tujuh bentuk.
class SpinShapeGrid extends ConsumerWidget {
  const SpinShapeGrid({super.key, this.onChosen});

  final VoidCallback? onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final chosen = ref.watch(spinShapeProvider);
    final colors = spinColorsOf(ref.watch(spinThemeProvider));
    Widget tile(SpinShape? shape) {
      final on = chosen == shape;
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          key: Key('bentuk-${shape?.name ?? 'kejutan'}'),
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            HapticFeedback.selectionClick();
            ref.read(spinShapeProvider.notifier).choose(shape);
            onChosen?.call();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            decoration: BoxDecoration(
              color: on ? colors.main.withValues(alpha: 0.12) : null,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: on ? colors.main : scheme.outlineVariant,
                width: on ? 2 : 1,
              ),
            ),
            child: Column(
              children: [
                Expanded(
                  child: shape == null
                      ? FittedBox(
                          child: Container(
                            width: 60,
                            height: 60,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                  colors: [colors.main, colors.deep]),
                            ),
                            child: const Icon(Icons.shuffle,
                                color: Colors.white, size: 30),
                          ),
                        )
                      : SpinPreview(shape: shape, colors: colors),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 28,
                  child: Center(
                    child: Text(
                      l.t(shape?.labelKey ?? 'spinSurprise'),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.15,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.76,
      children: [
        tile(null),
        for (final shape in SpinShape.values) tile(shape),
      ],
    );
  }
}

/// Pilih bentuk spin (tekan lama pada butang Spin).
Future<void> showSpinShapeSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final l = AppLocalizations.of(context);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.t('spinShapeTitle'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(l.t('spinShapeNote'), style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 14),
              SpinShapeGrid(onChosen: () => Navigator.pop(context)),
            ],
          ),
        );
      },
    );
