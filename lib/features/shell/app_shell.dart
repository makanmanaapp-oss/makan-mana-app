import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/mm_icons.dart';
import '../../core/widgets/place_image.dart';
import '../../core/constants/app_constants.dart';
import '../../core/entitlement/entitlement.dart';
import '../../core/entitlement/plan_tier.dart';
import '../../core/events/event_types.dart';
import '../../core/providers.dart';
import '../account/account_status_guard.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../badges/badge_watcher.dart';
import '../saved_places/share_intake.dart';
import '../spin/spin_painters.dart' show SpinShop;
import '../spin/spin_shape.dart';
import '../spin/spin_stage.dart';
import '../suggestions/spin_controller.dart';

/// Rangka utama app: 4 tab + butang Spin tengah (aksi utama MakanMana).
///
/// Branch shell dikekalkan oleh [MainNavigationPager]. Ia menggunakan PageView
/// supaya swipe adalah tambahan kepada tap, sambil setiap branch Navigator
/// terus hidup seperti StatefulShellRoute asal.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  /// Sedang menyemak had tanpa pentas yang menutup butang: abaikan ketikan lagi.
  static bool _asking = false;

  Future<void> _startSpin(BuildContext context, WidgetRef ref) async {
    if (_asking) return;
    final l = AppLocalizations.of(context);
    final controller = ref.read(spinControllerProvider);

    // Pentas spin berputar serentak dengan logik spin (semak had harian, rekod
    // sesi + suggestion, log events) dan mendarat apabila kedai sudah dipilih.
    final navigator = Navigator.of(context, rootNavigator: true);
    final spin = controller.spin(mood: ref.read(selectedMoodProvider));
    // Had hari ini nampaknya sudah habis: tanya dahulu, jangan putar sia-sia.
    // Jika tekaan itu lapuk (hari sudah bertukar), pentas dibuka seperti biasa.
    if (ref.read(dailyUsageProvider).valueOrNull?.canSpin == false) {
      _asking = true;
      final known = await spin.then<SpinOutcome?>((o) => o,
          onError: (Object _) => null);
      _asking = false;
      if (!context.mounted) return;
      if (known?.blocked ?? false) return _showSpinLimit(context, ref);
    }
    final stage = openSpinStage(
      context,
      shape: ref.read(spinShapeProvider.notifier).next(math.Random()),
      shops: spin.then((outcome) {
        // Gambar kad dimuat semasa berputar, supaya kad muncul lengkap.
        if (outcome.place case final place? when context.mounted) {
          final screen = MediaQuery.of(context);
          precacheImage(
            PlaceImage.pictureOf(place.name, place.cuisine,
                screen.size.width * screen.devicePixelRatio),
            context,
            onError: (_, __) {},
          );
        }
        return _shopsOf(outcome, controller);
      }),
    );
    final finished = await stage.done;
    var outcome = const SpinOutcome.unavailable();
    try {
      outcome = await spin;
    } catch (e) {
      debugPrint('MakanMana: spin gagal: $e');
    }

    // Segarkan penunjuk "spin hari ni" di Home.
    ref.invalidate(dailyUsageProvider);

    // Pengguna keluar semasa berputar: jangan buka apa-apa kemudian.
    if (!finished || !context.mounted) return;
    final opensCard = !outcome.hasNoSuggestion && !outcome.blocked;
    if (!opensCard && stage.route.isActive) navigator.removeRoute(stage.route);

    // WAVE 4A — pelayan tidak menghasilkan cadangan. Dahulu spin memutar
    // restoran REKAAN dan merekodkannya sebagai cadangan sebenar; kini
    // pengguna diberitahu apa yang benar-benar berlaku.
    if (outcome.hasNoSuggestion) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.t(outcome.problem?.textKey ??
              (outcome.emptyArea
                  ? 'placesEmptyAreaTitle'
                  : 'placesUnavailableTitle'))),
          action: SnackBarAction(
            label: l.t('retryAction'),
            onPressed: () => _startSpin(context, ref),
          ),
        ),
      );
      return;
    }

    if (outcome.blocked) {
      _showSpinLimit(context, ref);
    } else {
      // Prompt 7: serah sesi spin (sessionId/suggestionId + calon) kepada
      // gelung tindakan supaya Accept/Reject di skrin cadangan kekal betul.
      final place = outcome.place ?? ref.read(currentSuggestionProvider);
      if (place != null) {
        ref.read(suggestionActionControllerProvider.notifier).beginFromSpin(
              place,
              suggestionId: controller.currentSuggestionId,
              sessionId: controller.sessionId,
              source: place.source,
              alternatives: controller.remoteCandidates,
              mood: ref.read(selectedMoodProvider),
              radiusMeters:
                  ref.read(makanManaUserContextProvider).effectiveRadiusMeters,
              contextHash: controller.contextHash,
              deck: controller.deck,
            );
      }
      context.push(RoutePaths.suggestion);
      // Kad dibuka di atas pentas, kemudian pentas dibuang di belakangnya:
      // Home tidak sempat berkelip di antara keduanya.
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (stage.route.isActive) navigator.removeRoute(stage.route);
    }
  }

  void _showSpinLimit(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    // Prompt 10: had spin Free dicapai -> event + paywall Plus (unlimited).
    final ent = ref.read(entitlementProvider);
    ref.read(eventLoggerProvider).logEvent(
      EventType.quotaLimitReached,
      sourceScreen: SourceScreen.spinButton,
      metadata: {
        'limitType': 'daily_spin',
        'userPlan': ent.plan.id,
      },
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l.t('spinLimitReached'))),
    );
    context.push(
      RoutePaths.paywall,
      extra: PaywallArgs(
        featureId: FeatureId.unlimitedSpin,
        requiredPlan: PlanTier.plus,
        userPlan: ent.plan,
        sourceScreen: SourceScreen.spinButton,
        trigger: 'spin_limit',
      ),
    );
  }

  /// Kedai yang ditunjukkan pada pentas: yang terpilih dahulu, kemudian yang
  /// lain dalam susunan yang sama.
  static List<SpinShop>? _shopsOf(
      SpinOutcome outcome, SpinController controller) {
    final place = outcome.place;
    if (outcome.blocked || outcome.hasNoSuggestion || place == null) {
      return null;
    }
    final others = controller.deck?.others(place.placeId, 7) ??
        [
          for (final p in controller.remoteCandidates)
            if (p.placeId != place.placeId) (name: p.name, kind: p.cuisine),
        ].take(7);
    return [
      (name: place.name, food: spinFoodOf(place.name, place.cuisine)),
      for (final o in others)
        (name: o.name, food: spinFoodOf(o.name, o.kind)),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;

    // PHASE 1C-A1 — single authoritative account-status guard. A server-suspended
    // account (accountStatus=='suspended', server-only field) is blocked from the
    // ENTIRE authenticated shell (nav included). Fail-open while loading.
    if (ref.watch(accountSuspendedProvider)) {
      return const SuspendedAccountScreen();
    }

    // BRIGHT MODE spec: navigasi TETAP lebar penuh melekat pada tepi bawah
    // (bukan pil terapung), permukaan putih/tema, pembahagi atas halus,
    // aktif merah / tidak aktif kelabu, Spin bersepadu naik 10px sahaja.
    return Scaffold(
      body: ShareIntakeListener(
        onShared: (text) => context.push(RoutePaths.savedPlaces, extra: text),
        child: BadgeWatcher(child: navigationShell),
      ),
      bottomNavigationBar: Container(
        // Front Page Redesign 1A — bekas warm-white bersudut-atas bulat +
        // bayang lembut ke atas (arah imej rujukan). Destinasi/callback kekal.
        decoration: BoxDecoration(
          color: mm.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: Border(top: BorderSide(color: mm.border)),
          boxShadow: context.isDarkMode
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                _navItem(context, 0, MmIconType.home, l.t('navHome')),
                _navItem(context, 1, MmIconType.explore, l.t('navExplore')),
                // Aksi Spin signature - bersepadu, matang, tanpa glow.
                Expanded(
                  child: Semantics(
                    button: true,
                    label: l.t('spinShort'),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _startSpin(context, ref),
                      onLongPress: () => showSpinShapeSheet(context),
                      child: Transform.translate(
                        offset: const Offset(0, -10),
                        child: Builder(builder: (builderContext) {
                          final theme = ref.watch(spinThemeProvider);
                          final colors = _themeGradient(theme);
                          return Container(
                            height: 56,
                            width: 56,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: colors,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.18),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: MmIcon(
                                MmIconType.spin,
                                size: 30,
                                color: Colors.white,
                                accent: Colors.white70,
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
                _navItem(context, 2, MmIconType.history, l.t('navHistory')),
                _navItem(context, 3, MmIconType.profile, l.t('navProfile')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Gradient butang tengah per tema - bagi setiap tema identiti sendiri.
  List<Color> _themeGradient(String theme) {
    switch (theme) {
      case 'rodaMisteri':
        return const [Color(0xFF7C3AED), Color(0xFFDB2777)]; // ungu-magenta
      case 'shuffleCard':
        return const [Color(0xFF0F172A), Color(0xFF475569)]; // gelap premium
      case 'nearbyRadar':
        return const [Color(0xFF059669), Color(0xFF0EA5E9)]; // hijau-biru
      default:
        return const [AppColors.primaryRed, AppColors.deepSambalRed];
    }
  }

  Widget _navItem(
      BuildContext context, int index, MmIconType icon, String label) {
    final selected = navigationShell.currentIndex == index;
    final inactive = context.mm.iconMuted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: () => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              MmIcon(
                icon,
                size: 24,
                filled: selected,
                color: selected ? AppColors.primaryRed : inactive,
                accent: selected ? AppColors.primaryRed : inactive,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.primaryRed : inactive,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bekas branch untuk [StatefulShellRoute].
///
/// Ini sengaja menjadi PageView di dalam shell router (bukan GestureDetector
/// di akar aplikasi): Flutter gesture arena memberi keutamaan kepada carousel,
/// chip rail dan media PageView yang disentuh pengguna. Navigator setiap tab
/// dibalut keep-alive supaya state/scroll/cursor sedia ada tidak dibina semula
/// apabila pengguna kembali ke tab itu.
Widget buildMainNavigationContainer(
  BuildContext context,
  StatefulNavigationShell navigationShell,
  List<Widget> children,
) =>
    MainNavigationPager(
      currentIndex: navigationShell.currentIndex,
      children: children,
      onBranchSelected: (index) => navigationShell.goBranch(index),
    );

/// PageView yang menyegerakkan swipe dengan indeks StatefulShellRoute.
///
/// Kelas ini awam supaya kontrak swipe/tap boleh diuji tanpa router atau
/// Firebase. Ia tidak memiliki data halaman dan tidak mengubah route history.
class MainNavigationPager extends StatefulWidget {
  const MainNavigationPager({
    super.key,
    required this.currentIndex,
    required this.children,
    required this.onBranchSelected,
  });

  final int currentIndex;
  final List<Widget> children;
  final ValueChanged<int> onBranchSelected;

  @override
  State<MainNavigationPager> createState() => _MainNavigationPagerState();
}

class _MainNavigationPagerState extends State<MainNavigationPager> {
  late final PageController _controller;
  late int _currentIndex;

  /// Animasi yang dimulakan oleh ketukan tab. Selagi ia berjalan, halaman yang
  /// dilalui bukan pilihan pengguna dan tidak dilaporkan.
  int _tabAnimation = 0;
  bool _animatingToTab = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.currentIndex;
    _controller = PageController(initialPage: _currentIndex);
  }

  @override
  void didUpdateWidget(covariant MainNavigationPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex == _currentIndex) return;
    _currentIndex = widget.currentIndex;
    if (!_controller.hasClients) return;
    unawaited(_showTab(_currentIndex));
  }

  Future<void> _showTab(int index) async {
    final run = ++_tabAnimation;
    final page = _controller.page ?? index.toDouble();
    // Tab yang jauh dibuka terus: animasi merentas halaman akan membina dan
    // memilih setiap halaman di antaranya.
    if ((page - index).abs() > 1) {
      _animatingToTab = true;
      _controller.jumpToPage(index);
      _animatingToTab = false;
      return;
    }
    _animatingToTab = true;
    await _controller.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    if (!mounted || run != _tabAnimation) return;
    _animatingToTab = false;
    // Sentuhan boleh menghentikan animasi di halaman lain: ikut apa yang dilihat.
    final landed = _controller.page?.round() ?? index;
    if (landed != _currentIndex) _select(landed);
  }

  void _select(int index) {
    if (index == _currentIndex) return;
    _currentIndex = index;
    widget.onBranchSelected(index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
        controller: _controller,
        itemCount: widget.children.length,
        onPageChanged: (index) {
          if (!_animatingToTab) _select(index);
        },
        itemBuilder: (_, index) => _KeepAliveBranch(
          key: ValueKey('main-navigation-branch-$index'),
          child: widget.children[index],
        ),
      );
}

class _KeepAliveBranch extends StatefulWidget {
  const _KeepAliveBranch({super.key, required this.child});
  final Widget child;

  @override
  State<_KeepAliveBranch> createState() => _KeepAliveBranchState();
}

class _KeepAliveBranchState extends State<_KeepAliveBranch>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
