import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/theme.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/own_data/own_data_place.dart';
import '../../../core/utils/place_display_format.dart';
import '../../../core/utils/shop_picture.dart';
import '../../../core/widgets/place_image.dart';
import '../../add_shop/add_shop_screen.dart';
import '../../add_shop/shop_pin_map.dart' show ShopPinMap;
import '../../saved_places/saved_places_screen.dart';
import 'own_data_areas.dart';
import 'own_data_map_controller.dart';
import 'own_data_map_groups.dart';
import 'own_data_map_providers.dart';
import 'own_data_map_view.dart';
import 'own_place_card.dart';

/// Jenis yang boleh dipilih dengan gambar: kunci nama, istilah carian (nama jenis
/// dalam data) dan gambarnya.
const exploreTypes = <(String, String, ShopPicture)>[
  ('Melayu', 'Masakan Malaysia', ShopPicture.melayu),
  ('Mamak', 'Mamak', ShopPicture.mamak),
  ('Thai', 'Thai', ShopPicture.thai),
  ('Burger', 'Burger', ShopPicture.segera),
  ('Ayam', 'Ayam', ShopPicture.ayam),
  ('Cina', 'Cina', ShopPicture.cina),
  ('India', 'India', ShopPicture.india),
  ('Laut', 'Makanan laut', ShopPicture.laut),
  ('Gerai', 'Gerai', ShopPicture.gerai),
  ('Kafe', 'Kafe', ShopPicture.kafe),
  ('Kopi', 'Kopi', ShopPicture.kopi),
  ('Bakeri', 'Bakeri', ShopPicture.bakeri),
  ('Pizza', 'Pizza', ShopPicture.barat),
  ('Barat', 'Barat', ShopPicture.barat),
  ('Jepun', 'Jepun', ShopPicture.jepun),
  ('Korea', 'Korea', ShopPicture.jepun),
  ('Arab', 'Arab', ShopPicture.arab),
  ('Manis', 'Pencuci mulut', ShopPicture.manis),
  ('TehSusu', 'Teh susu', ShopPicture.minuman),
];

/// Explore: peta dahulu. Peta dibuka di tempat pengguna berada, dan jumlah
/// kedai, pin dan senarai sentiasa mengikut kawasan yang sedang dilihat.
class OwnDataExploreScreen extends ConsumerStatefulWidget {
  const OwnDataExploreScreen({super.key});
  @override
  ConsumerState<OwnDataExploreScreen> createState() =>
      _OwnDataExploreScreenState();
}

class _OwnDataExploreScreenState extends ConsumerState<OwnDataExploreScreen>
    with WidgetsBindingObserver {
  /// Cukup dekat untuk melihat gambar setiap kedai.
  static const _nearZoom = 14.5;

  /// Kamera mengikut pengguna selepas berjalan sejauh ini.
  static const _step = .06; // km

  /// Selepas selama ini di skrin lain, kawasan yang sama diambil semula.
  static const _staleAfter = Duration(minutes: 2);

  bool _ready = false, _mapFailed = false;
  int _nonce = 0, _moves = 0;
  OwnDataFocus? _focus, _start;

  bool _locating = false, _locationOff = false;

  /// Kamera mengikut pengguna sehingga peta digerakkan dengan jari.
  bool _following = false;

  /// Pengguna sudah memilih kawasan sendiri; lokasi yang lambat tidak menarik
  /// peta balik.
  bool _touched = false;
  bool _askedLocation = false, _onScreen = false;
  int _gps = 0;
  OwnDataPoint? _followed, _waiting;
  StreamSubscription<OwnDataPoint>? _walk;
  Timer? _slow;

  /// GPS melaporkan ralat selepas kedudukan terakhir.
  bool _lost = false;
  DateTime? _left;
  GoRouterDelegate? _routes;

  final _term = TextEditingController(), _termFocus = FocusNode();
  final _sheet = DraggableScrollableController();
  final _topKey = GlobalKey();

  /// Tinggi panel sekarang sebagai pecahan skrin, untuk butang di atasnya.
  final _sheetSize = ValueNotifier<double>(_middle);
  static const _middle = .4;
  Timer? _settling;
  EdgeInsets _covered = EdgeInsets.zero;
  double _height = 0, _width = 0, _drag = 0;

  OwnDataMapController get _map =>
      ref.read(ownDataMapControllerProvider.notifier);
  OwnDataMapState get _shown => ref.read(ownDataMapControllerProvider);

  /// Pengguna sedang membaca senarai; jangan ubah susunannya.
  bool get _reading => _sheetSize.value > _middle + .08;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sheet.addListener(_sheetMoved);
    _termFocus.addListener(_settle);
    if (ref.read(ownDataLocationHintProvider)() case final hint?) {
      _start = OwnDataFocus(hint.latitude, hint.longitude, 0, zoom: _nearZoom);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final routes = GoRouter.maybeOf(context)?.routerDelegate;
    if (routes != _routes) {
      _routes?.removeListener(_seen);
      _routes = routes?..addListener(_seen);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _seen());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _seen();

  /// Tab ini kekal hidup di belakang tab lain. GPS hanya dibaca semasa peta
  /// benar-benar di hadapan pengguna.
  void _seen() {
    if (!mounted || !ref.read(ownDataSettingsProvider).configured) return;
    final life = WidgetsBinding.instance.lifecycleState;
    // `inactive` masih kelihatan: dialog kebenaran, atau skrin berpisah.
    final now = (life == null ||
            life == AppLifecycleState.resumed ||
            life == AppLifecycleState.inactive) &&
        (_routes == null ||
            _routes!.currentConfiguration.isEmpty ||
            StatefulNavigationShell.maybeOf(context) == null ||
            _routes!.currentConfiguration.uri.path
                .startsWith(RoutePaths.explore));
    if (now == _onScreen) return;
    _onScreen = now;
    if (!now) {
      _left = DateTime.now();
      _stopWalking();
      return;
    }
    if (!_askedLocation) {
      _askedLocation = true;
      unawaited(_locate(opening: true));
      return;
    }
    // Tidak meminta kebenaran lagi, tetapi terus berfungsi jika pengguna baru
    // membenarkannya dalam tetapan telefon.
    _startWalking();
    if (_left case final left?
        when DateTime.now().difference(left) > _staleAfter) {
      _map.refresh();
    }
  }

  /// [opening]: peta mencari sendiri semasa dibuka. Butang lokasi sentiasa
  /// membawa peta ke titik biru.
  Future<void> _locate({bool opening = false}) async {
    final known = _shown.me;
    if (!opening) {
      _touched = false;
      if (known != null) _goTo(known.latitude, known.longitude, follow: true);
      // Aliran yang hidup lebih tepat daripada satu bacaan baharu.
      if (known != null && _walk != null && !_lost) return;
      _stopWalking();
    }
    if (_locating) return;
    final token = ++_gps;
    setState(() {
      _locating = true;
      _locationOff = false;
    });
    // Bacaan yang lambat masih diterima; hanya tanda sibuk yang dihentikan.
    _slow = Timer(const Duration(seconds: 20), () {
      if (mounted && token == _gps) setState(() => _locating = false);
    });
    OwnDataPoint? at;
    try {
      at = await ref.read(ownDataLocationReaderProvider)();
    } catch (_) {}
    if (!mounted || token != _gps) return;
    _slow?.cancel();
    setState(() => _locating = false);
    if (at != null && _possible(at)) {
      _found(at);
    } else if (_shown.me == null || _lost) {
      setState(() => _locationOff = true);
    }
    // Bacaan pertama boleh gagal di dalam bangunan; aliran ini menyambungnya.
    _startWalking();
  }

  /// Kedudukan baharu: titik biru bergerak, dan peta ikut jika diminta.
  void _found(OwnDataPoint at) {
    final first = _shown.me == null;
    _lost = false;
    _map.locate(at);
    if (_locationOff) setState(() => _locationOff = false);
    if (_mapFailed) {
      if (first && !_touched) _listAround(at.latitude, at.longitude);
      return;
    }
    if (_touched || (!_following && !first)) return;
    if (!_following) {
      _goTo(at.latitude, at.longitude, follow: true);
    } else if (_followed == null ||
        ownDataDistanceKm(_followed!, at) >= _step) {
      _goTo(at.latitude, at.longitude, follow: true, zoom: null);
    }
  }

  static bool _possible(OwnDataPoint p) =>
      p.latitude.isFinite &&
      p.longitude.isFinite &&
      p.latitude.abs() <= 90 &&
      p.longitude.abs() <= 180 &&
      (p.latitude != 0 || p.longitude != 0);

  void _startWalking() {
    if (_walk != null || !_onScreen) return;
    _walk = ref.read(ownDataLocationWatcherProvider)().listen(
      (at) {
        if (!mounted || !_possible(at)) return;
        if (_reading) {
          _waiting = at;
        } else {
          _waiting = null;
          _found(at);
        }
      },
      // Isyarat hilang sekejap (terowong, tempat letak kereta) bukan tamat.
      onError: (Object _) => _lost = true,
      onDone: () => _walk = null,
    );
  }

  void _stopWalking() {
    unawaited(_walk?.cancel());
    _walk = null;
  }

  /// Menggerakkan peta (atau kawasan senarai jika peta gagal).
  void _goTo(
    double lat,
    double lng, {
    bool follow = false,
    double? zoom = _nearZoom,
  }) {
    setState(() {
      _following = follow;
      _followed = follow ? (latitude: lat, longitude: lng) : null;
      _focus = OwnDataFocus(lat, lng, ++_moves, zoom: zoom);
      // Peta yang dibuka semula selepas gagal bermula di sini juga.
      _start = OwnDataFocus(lat, lng, 0, zoom: zoom ?? _nearZoom);
    });
    if (_mapFailed) _listAround(lat, lng);
  }

  void _listAround(double lat, double lng) => _map.show(
        OwnDataBounds(
          math.max(lat - .02, -90),
          math.min(lat + .02, 90),
          math.max(lng - .02, -180),
          math.min(lng + .02, 180),
        ),
      );

  void _status({required bool ready, required bool failed}) {
    if (!mounted || (ready == _ready && failed == _mapFailed)) return;
    setState(() {
      _ready = ready;
      _mapFailed = failed;
    });
    // Tanpa peta, senarai tetap berfungsi di tempat yang sama.
    if (failed && _shown.viewport == null) {
      final at = _focus ?? _start;
      _listAround(
        at?.latitude ?? ownDataDefaultLatitude,
        at?.longitude ?? ownDataDefaultLongitude,
      );
    }
  }

  void _panned(PointerMoveEvent e) {
    _drag += e.delta.distance;
    if (_drag < 14 || (_touched && !_following)) return;
    setState(() {
      _touched = true;
      _following = false;
    });
  }

  void _sheetMoved() {
    if (!_sheet.isAttached) return;
    _sheetSize.value = _sheet.size;
    _settling?.cancel();
    _settling = Timer(const Duration(milliseconds: 180), _settle);
  }

  /// Kawasan yang dikira ialah peta di antara kotak carian dan panel.
  void _settle() {
    if (!mounted || _termFocus.hasFocus) return;
    final top =
        (_topKey.currentContext?.findRenderObject() as RenderBox?)?.size.height;
    final covered = EdgeInsets.only(
      top: top ?? 0,
      bottom: (math.min(_sheetSize.value, _middle) * _height).roundToDouble(),
    );
    if (covered != _covered) setState(() => _covered = covered);
    if (_waiting case final at? when !_reading) {
      _waiting = null;
      _found(at);
    }
  }

  void _filter(OwnDataAreaFilters filters, {Duration wait = Duration.zero}) {
    _map.filter(filters, wait: wait);
  }

  void _setTerm(String term) {
    _term.text = term;
    _filter(_shown.filters.copyWith(term: term));
  }

  Future<void> _pickArea() async {
    final b = _shown.viewport;
    final area = await pickOwnDataArea(
      context,
      near: b == null ? null : ((b.north + b.south) / 2, (b.east + b.west) / 2),
    );
    if (area == null || !mounted) return;
    _touched = true;
    _goTo(area.$2, area.$3);
  }

  /// Dua tahap zum keluar dari kawasan ini.
  void _wider() {
    final b = _shown.viewport;
    if (b == null) return;
    final zoom =
        math.log(_width * 360 / (512 * (b.east - b.west))) / math.ln2 - 2;
    _touched = true;
    final lat = (b.north + b.south) / 2, lng = (b.east + b.west) / 2;
    if (!_mapFailed) return _goTo(lat, lng, zoom: zoom.clamp(5.0, 15.0));
    final tall = (b.north - b.south) * 2, wide = (b.east - b.west) * 2;
    _map.show(OwnDataBounds(
      math.max(lat - tall, -90),
      math.min(lat + tall, 90),
      math.max(lng - wide, -180),
      math.min(lng + wide, 180),
    ));
  }

  /// Bermula di tempat yang sedang dilihat jika peta sudah cukup dekat.
  void _addShop() {
    final b = _shown.viewport;
    final close = !_mapFailed &&
        b != null &&
        b.north - b.south <= ShopPinMap.tightest * 2;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AddShopScreen(
            start: close
                ? (
                    latitude: (b.north + b.south) / 2,
                    longitude: (b.east + b.west) / 2,
                  )
                : null,
          ),
        ),
      ),
    );
  }

  /// Beberapa kedai di titik yang sama: pengguna memilih yang mana satu.
  Future<void> _tapped(List<String> ids) async {
    if (ids.length == 1) return _details(ids.single);
    final marks = [
      for (final m in _shown.marks)
        if (ids.contains(m.id) && m.name != null) m,
    ]..sort((a, b) => a.name!.toLowerCase().compareTo(b.name!.toLowerCase()));
    if (marks.isEmpty) return;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ChooseShop(marks: marks),
    );
    if (chosen != null && mounted) _details(chosen);
  }

  void _details(String id) {
    unawaited(_map.select(id));
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _OwnDataDetails(canonicalId: id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (!ref.watch(ownDataSettingsProvider).configured) {
      return SafeArea(child: Center(child: Text(l.t('ownMapNotReady'))));
    }
    final state = ref.watch(ownDataMapControllerProvider);
    final mapBuilder = ref.watch(ownDataMapBuilderProvider);
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, box) {
          final height = box.maxHeight,
              scale = MediaQuery.textScalerOf(context);
          // Papan kekunci menutup peta tanpa mengubah saiznya.
          final tallest =
              box.maxWidth == _width ? math.max(_tallest, height) : height;
          if (height != _height || box.maxWidth != _width) {
            _height = height;
            _width = box.maxWidth;
            _tallest = tallest;
            WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
          }
          final low = ((58 + scale.scale(46)) / height).clamp(.14, .34);
          final high = math.max(
            .7,
            1 - (scale.scale(24) + 44) / height,
          );
          return Stack(
            key: const Key('own-data-explore'),
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: tallest,
                child: Listener(
                  onPointerDown: (_) => _drag = 0,
                  onPointerMove: _panned,
                  child: KeyedSubtree(
                    key: ValueKey(_nonce),
                    child: mapBuilder(
                      context,
                      OwnDataMapView(
                        marks: state.marks,
                        selectedId: state.selectedId,
                        me: state.me,
                        start: _start,
                        focus: _focus,
                        covered: _covered,
                        onViewport: (b) {
                          if (!_mapFailed) _map.show(b);
                        },
                        onSelect: _tapped,
                        onStatus: _status,
                      ),
                    ),
                  ),
                ),
              ),
              if (_mapFailed)
                Positioned.fill(
                  bottom: height * low,
                  child: _MapFailed(
                    onRetry: () => setState(() {
                      _nonce++;
                      _ready = false;
                      _mapFailed = false;
                    }),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Column(
                  key: _topKey,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SearchBar(
                      controller: _term,
                      focusNode: _termFocus,
                      filters: state.filters,
                      onChanged: (term) => _filter(
                        _shown.filters.copyWith(term: term.trim()),
                        // Mencari sendiri sebaik pengguna berhenti menaip.
                        wait: const Duration(milliseconds: 500),
                      ),
                      onSubmitted: () {
                        _termFocus.unfocus();
                        _map.refresh();
                      },
                      onClear: () => _setTerm(''),
                    ),
                    _TypeChips(
                      selected: state.filters.term,
                      onPick: (term) =>
                          _setTerm(state.filters.term == term ? '' : term),
                    ),
                    if (state.filters.validTerm)
                      _CountPill(
                        state: state,
                        // Apa yang sedang ditunggu sebelum jawapan pertama.
                        waitingFor: !_ready && !_mapFailed
                            ? 'ownMapMapLoading'
                            : _locating
                                ? 'exploreFindingMe'
                                : 'exploreCounting',
                        onRetry: _map.refresh,
                      ),
                  ],
                ),
              ),
              _AboveSheet(
                size: _sheetSize,
                height: height,
                middle: _middle,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const SizedBox(width: 8),
                    Expanded(
                      child: _mapFailed
                          ? const SizedBox.shrink()
                          : const Align(
                              alignment: Alignment.bottomLeft,
                              child: _MapCredit(),
                            ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _RoundButton(
                          key: const Key('own-data-add'),
                          tooltip: l.t('addShopTitle'),
                          icon: Icons.add_business_outlined,
                          onPressed: _addShop,
                        ),
                        const SizedBox(height: 10),
                        _RoundButton(
                          key: const Key('own-data-locate'),
                          tooltip: l.t('ownMapLocation'),
                          icon: _locationOff
                              ? Icons.location_disabled
                              : _following
                                  ? Icons.my_location
                                  : Icons.location_searching,
                          active: _following,
                          busy: _locating && state.me == null,
                          onPressed: () => unawaited(_locate()),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: DraggableScrollableSheet(
                    controller: _sheet,
                    initialChildSize: _middle,
                    minChildSize: low,
                    maxChildSize: high,
                    snap: true,
                    snapSizes: const [_middle],
                    builder: (context, scroll) => _ShopSheet(
                      scroll: scroll,
                      state: state,
                      locationOff: _locationOff && !_locating,
                      onOpenSettings: () => unawaited(
                        ref.read(ownDataLocationSettingsProvider)(),
                      ),
                      onPickArea: () => unawaited(_pickArea()),
                      onFilter: _filter,
                      onRetry: _map.refresh,
                      onWider: _wider,
                      onMore: () => unawaited(_map.more()),
                      onOpen: _details,
                      onAddShop: _addShop,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  double _tallest = 0;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routes?.removeListener(_seen);
    _gps++;
    _slow?.cancel();
    _stopWalking();
    _settling?.cancel();
    _sheet.dispose();
    _sheetSize.dispose();
    _term.dispose();
    _termFocus.dispose();
    super.dispose();
  }
}

/// Satu baris cip yang boleh dileret ke tepi.
class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final child in children)
              Padding(padding: const EdgeInsets.only(right: 8), child: child),
          ],
        ),
      );
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.filters,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final OwnDataAreaFilters filters;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted, onClear;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    OutlineInputBorder border([Color? color]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: color == null
              ? BorderSide.none
              : BorderSide(color: color, width: 1.5),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: theme.colorScheme.surface,
              elevation: 3,
              shadowColor: Colors.black45,
              borderRadius: BorderRadius.circular(28),
              child: TextField(
                key: const Key('own-data-term'),
                controller: controller,
                focusNode: focusNode,
                maxLength: OwnDataAreaFilters.maxTermLength,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.t('ownMapSearchTerm'),
                  hintMaxLines: 1,
                  counterText: '',
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.surface,
                  errorText:
                      filters.validTerm ? null : l.t('ownMapTermTooLong'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: filters.term.isEmpty
                      ? null
                      : IconButton(
                          key: const Key('own-data-term-clear'),
                          tooltip: l.t('exploreClear'),
                          icon: const Icon(Icons.close),
                          onPressed: onClear,
                        ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: border(),
                  enabledBorder: border(),
                  focusedBorder: border(theme.colorScheme.primary),
                ),
                onChanged: onChanged,
                onSubmitted: (_) => onSubmitted(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundButton(
            key: const Key('own-data-saved'),
            tooltip: l.t('savedOpen'),
            icon: Icons.bookmarks_outlined,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SavedPlacesScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Butang bulat terapung di atas peta.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
    this.busy = false,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool active, busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      elevation: 3,
      shadowColor: Colors.black45,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tooltip,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        color: active ? const Color(0xFF2563EB) : scheme.onSurface,
        icon: busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Icon(icon),
        onPressed: busy ? null : onPressed,
      ),
    );
  }
}

/// Pilih jenis makanan dengan gambar; tekan sekali lagi untuk membuangnya.
class _TypeChips extends StatelessWidget {
  const _TypeChips({required this.selected, required this.onPick});
  final String selected;
  final void Function(String term) onPick;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SingleChildScrollView(
      key: const Key('own-data-types'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
      child: Row(
        children: [
          for (final (name, term, picture) in exploreTypes)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                button: true,
                selected: selected == term,
                child: Material(
                  key: ValueKey('own-data-type-$name'),
                  color: selected == term ? scheme.primary : scheme.surface,
                  elevation: 2,
                  shadowColor: Colors.black38,
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onPick(term),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(5, 4, 14, 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipOval(
                              child: Image.asset(
                                picture.asset,
                                width: 34,
                                height: 34,
                                fit: BoxFit.cover,
                                cacheHeight: (34 *
                                        MediaQuery.devicePixelRatioOf(context))
                                    .ceil(),
                                excludeFromSemantics: true,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox.square(
                                  dimension: 34,
                                  child: Icon(Icons.restaurant, size: 20),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l.t('exploreType$name'),
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: selected == term
                                    ? scheme.onPrimary
                                    : scheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bilangan sebenar kedai di bahagian peta yang sedang dilihat.
class _CountPill extends StatelessWidget {
  const _CountPill({
    required this.state,
    required this.waitingFor,
    required this.onRetry,
  });
  final OwnDataMapState state;

  final String waitingFor;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = state.total;
    final failed = state.problem != null && !state.loading;
    final text = failed
        ? l.t('exploreRetry')
        : total == null
            ? l.t(waitingFor)
            : l.t('exploreHere').replaceAll('{n}', formatCount(total));
    final busy = state.loading || total == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Semantics(
        liveRegion: true,
        button: failed,
        child: Material(
          color: scheme.inverseSurface,
          elevation: 3,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('own-data-pill'),
            onTap: failed ? onRetry : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: !failed && busy
                        ? Padding(
                            padding: const EdgeInsets.all(1),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.onInverseSurface,
                            ),
                          )
                        : Icon(
                            failed ? Icons.refresh : Icons.storefront,
                            size: 18,
                            color: scheme.onInverseSurface,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      text,
                      key: const Key('own-data-count'),
                      // Angka kawasan tadi dimalapkan sementara dikira semula.
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onInverseSurface.withValues(
                          alpha: total != null && state.loading ? .6 : 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kawalan peta yang naik dan turun bersama panel, dan hilang apabila panel
/// menutup peta.
class _AboveSheet extends StatelessWidget {
  const _AboveSheet({
    required this.size,
    required this.height,
    required this.middle,
    required this.child,
  });
  final ValueNotifier<double> size;
  final double height, middle;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: size,
        child: child,
        builder: (context, now, child) {
          final hidden = ((now - middle) * 6).clamp(0.0, 1.0);
          return Positioned(
            left: 0,
            right: 0,
            bottom: math.min(now, middle) * height + 10,
            child: IgnorePointer(
              ignoring: hidden > .5,
              child: ExcludeSemantics(
                excluding: hidden > .5,
                child: Opacity(opacity: 1 - hidden, child: child),
              ),
            ),
          );
        },
      );
}

/// Kredit peta wajib; sentiasa kelihatan di atas peta.
class _MapCredit extends StatelessWidget {
  const _MapCredit();

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          key: const Key('own-data-map-credit'),
          onTap: () => unawaited(
            launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: Text(
              '© OpenStreetMap · OpenFreeMap',
              style: TextStyle(fontSize: 10, color: Color(0xFF333333)),
            ),
          ),
        ),
      );
}

class _MapFailed extends StatelessWidget {
  const _MapFailed({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.t('ownMapNotReady')),
              TextButton(onPressed: onRetry, child: Text(l.t('ownMapRetry'))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Panel kedai yang boleh ditarik ke atas: penapis dan senarai terdekat.
class _ShopSheet extends StatelessWidget {
  const _ShopSheet({
    required this.scroll,
    required this.state,
    required this.locationOff,
    required this.onOpenSettings,
    required this.onPickArea,
    required this.onFilter,
    required this.onRetry,
    required this.onWider,
    required this.onMore,
    required this.onOpen,
    required this.onAddShop,
  });
  final ScrollController scroll;
  final OwnDataMapState state;
  final bool locationOff;
  final VoidCallback onOpenSettings, onPickArea, onRetry, onWider, onMore;
  final VoidCallback onAddShop;
  final ValueChanged<OwnDataAreaFilters> onFilter;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final filters = state.filters, me = state.me, total = state.total;
    // Jaraknya sentiasa dari pengguna. Kawasan lain disusun oleh pelayan dari
    // tengah peta.
    final origin =
        me == null ? null : OwnDataFocus(me.latitude, me.longitude, 0);
    final places =
        state.nearMe ? nearestFirst(state.places, origin) : state.places;
    final failed = state.problem != null && !state.loading;
    return Material(
      color: context.mm.appBackground,
      elevation: 10,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: CustomScrollView(
        key: const PageStorageKey('own-data-list'),
        controller: scroll,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l.t(state.nearMe ? 'exploreNearMe' : 'exploreInArea'),
                          style: theme.textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (places.isNotEmpty && total != null)
                        Text(
                          l
                              .t('exploreShown')
                              .replaceAll(
                                '{shown}',
                                formatCount(places.length),
                              )
                              .replaceAll('{n}', formatCount(total)),
                          key: const Key('own-data-shown'),
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                _ChipRow(
                  children: [
                    ActionChip(
                      key: const Key('own-data-area-all'),
                      avatar: const Icon(Icons.place_outlined, size: 18),
                      label: Text(l.t('mealPickArea')),
                      onPressed: onPickArea,
                    ),
                    for (final meal in MealTime.values)
                      FilterChip(
                        key: Key('own-data-${meal.name}-filter'),
                        label: Text(l.t('${meal.name}Title')),
                        selected: filters.meal == meal,
                        onSelected: (value) => onFilter(
                          filters.copyWith(meal: () => value ? meal : null),
                        ),
                      ),
                    FilterChip(
                      key: const Key('own-data-halal-filter'),
                      label: Text(l.t('halalFilter')),
                      selected: filters.verifiedHalal,
                      onSelected: (value) =>
                          onFilter(filters.copyWith(verifiedHalal: value)),
                    ),
                    // Tiada kedai mempunyai harga selagi belum ada yang
                    // disemak, jadi penapisnya hanya akan mengosongkan peta.
                    if (state.hasReviewed || filters.priceRange != null)
                      for (final price in OwnDataPriceRange.values)
                        FilterChip(
                          key: Key('own-data-price-${price.name}'),
                          label: Text(l.t(priceCategoryKey(price.index + 1)!)),
                          selected: filters.priceRange == price,
                          onSelected: (value) => onFilter(
                            filters.copyWith(
                              priceRange: () => value ? price : null,
                            ),
                          ),
                        ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (filters.meal case final meal?)
                        Text(
                          l.t('${meal.name}MapNote'),
                          style: theme.textTheme.bodySmall,
                        ),
                      if (filters.verifiedHalal)
                        Text(
                          l.t('halalFilterNote'),
                          key: const Key('own-data-halal-note'),
                          style: theme.textTheme.bodySmall,
                        ),
                      if (locationOff)
                        _Notice(
                          icon: Icons.location_disabled,
                          text: l.t('ownMapLocationError'),
                          action: l.t('exploreOpenSettings'),
                          actionKey: const Key('own-data-location-settings'),
                          onAction: onOpenSettings,
                        ),
                      if (failed)
                        _Notice(
                          icon: Icons.cloud_off,
                          text: l.t('ownMapUnavailable'),
                          action: l.t('ownMapRetry'),
                          actionKey: const Key('own-data-retry'),
                          onAction: onRetry,
                        )
                      else if (total == 0 && !state.loading)
                        _Notice(
                          icon: Icons.search_off,
                          text: l.t(
                            filters.active ? 'ownMapNoMatches' : 'ownMapEmpty',
                          ),
                          action: l.t('exploreWider'),
                          actionKey: const Key('own-data-wider'),
                          onAction: onWider,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.separated(
              itemCount: places.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                // Halaman seterusnya dimuat sebelum sampai ke hujung.
                if (index >= places.length - 6 &&
                    state.hasMore &&
                    !state.loading &&
                    !state.loadingMore &&
                    !state.moreFailed) {
                  WidgetsBinding.instance.addPostFrameCallback((_) => onMore());
                }
                final p = places[index];
                return OwnPlaceCard(
                  key: ValueKey('own-place-${p.canonicalId}'),
                  place: p,
                  selected: state.selectedId == p.canonicalId,
                  origin: origin,
                  onTap: () => onOpen(p.canonicalId),
                );
              },
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.loadingMore)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      ),
                    )
                  else if (state.moreFailed)
                    OutlinedButton(
                      key: const Key('own-data-more'),
                      onPressed: onMore,
                      child: Text(l.t('ownMapMore')),
                    ),
                  if (total != null)
                    TextButton.icon(
                      onPressed: onAddShop,
                      icon: const Icon(Icons.add_business_outlined),
                      label: Text(l.t('addShopTitle')),
                    ),
                  Text(
                    [
                      if (places.isNotEmpty) l.t('shopPictureNote'),
                      l.t('ownMapLegend'),
                      '© OpenStreetMap · OpenMapTiles · OpenFreeMap · Overture Maps',
                    ].join('\n'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.text,
    required this.action,
    required this.actionKey,
    required this.onAction,
  });
  final IconData icon;
  final String text, action;
  final Key actionKey;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
            Flexible(
              child: TextButton(
                key: actionKey,
                onPressed: onAction,
                child: Text(action, textAlign: TextAlign.end),
              ),
            ),
          ],
        ),
      );
}

/// Kedai yang berkongsi satu titik, contohnya di dalam pusat beli-belah.
class _ChooseShop extends StatelessWidget {
  const _ChooseShop({required this.marks});
  final List<OwnDataMark> marks;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .7,
          ),
          child: ListView.builder(
            key: const Key('own-data-choose'),
            shrinkWrap: true,
            itemCount: marks.length,
            itemBuilder: (context, i) => ListTile(
              key: ValueKey('own-choose-${marks[i].id}'),
              leading: PlaceImage(
                name: marks[i].name!,
                category: marks[i].category,
                width: 48,
                height: 48,
                borderRadius: 12,
                monogramFontSize: 16,
              ),
              title: Text(marks[i].name!),
              subtitle:
                  marks[i].category == null ? null : Text(marks[i].category!),
              onTap: () => Navigator.of(context).pop(marks[i].id),
            ),
          ),
        ),
      );
}

class _OwnDataDetails extends ConsumerWidget {
  const _OwnDataDetails({required this.canonicalId});
  final String canonicalId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context),
        s = ref.watch(ownDataMapControllerProvider);
    final p = s.selectedId == canonicalId ? s.detail : null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.t('ownMapDetail'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (s.selectedId == canonicalId && s.detailLoading)
              const LinearProgressIndicator()
            else if (p == null) ...[
              Text(
                l.t(
                  s.selectedId == canonicalId && s.detailWithdrawn
                      ? 'ownMapWithdrawn'
                      : 'ownMapUnavailable',
                ),
              ),
              TextButton(
                onPressed: () => unawaited(
                  ref
                      .read(ownDataMapControllerProvider.notifier)
                      .select(canonicalId),
                ),
                child: Text(l.t('ownMapRetry')),
              ),
            ] else ...[
              OwnPlaceDetailContent(place: p),
            ],
          ],
        ),
      ),
    );
  }
}
