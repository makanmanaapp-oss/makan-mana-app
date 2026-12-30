import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/own_data/own_data_place.dart';
import '../../../core/own_data/own_data_repository.dart';

typedef OwnDataPoint = ({double latitude, double longitude});

/// Jarak garis lurus dalam km.
double ownDataDistanceKm(OwnDataPoint from, OwnDataPoint to) {
  double rad(double d) => d * math.pi / 180;
  final a = math.pow(math.sin(rad(to.latitude - from.latitude) / 2), 2) +
      math.cos(rad(from.latitude)) *
          math.cos(rad(to.latitude)) *
          math.pow(math.sin(rad(to.longitude - from.longitude) / 2), 2);
  return 12742 * math.asin(math.min(1, math.sqrt(a)));
}

class OwnDataMapState {
  const OwnDataMapState({
    this.viewport,
    this.filters = const OwnDataAreaFilters(),
    this.me,
    this.total,
    this.hasReviewed = false,
    this.marks = const [],
    this.places = const [],
    this.nearMe = false,
    this.loading = false,
    this.loadingMore = false,
    this.moreFailed = false,
    this.problem,
    this.selectedId,
    this.detail,
    this.detailLoading = false,
    this.detailWithdrawn = false,
  });

  /// Kawasan yang sedang dilihat.
  final OwnDataBounds? viewport;
  final OwnDataAreaFilters filters;

  /// Kedudukan pengguna, jika dibenarkan.
  final OwnDataPoint? me;

  /// Bilangan kedai pada jawapan terakhir; null jika belum diketahui atau
  /// jawapan untuk kawasan ini gagal. Semasa [loading] ia milik kawasan tadi.
  final int? total;
  final bool hasReviewed;
  final List<OwnDataMark> marks;

  /// Yang sudah dimuatkan, paling dekat dahulu: dengan pengguna jika [nearMe],
  /// jika tidak dengan tengah peta.
  final List<OwnDataPlace> places;
  final bool nearMe;
  final bool loading, loadingMore, moreFailed;
  final OwnDataProblem? problem;
  final String? selectedId;
  final OwnDataPlace? detail;
  final bool detailLoading, detailWithdrawn;

  bool get hasMore =>
      total != null &&
      places.length < total! &&
      places.length < OwnDataMapController.maxPlaces;

  OwnDataMapState copyWith({
    OwnDataBounds? viewport,
    OwnDataAreaFilters? filters,
    OwnDataPoint? Function()? me,
    int? Function()? total,
    bool? hasReviewed,
    List<OwnDataMark>? marks,
    List<OwnDataPlace>? places,
    bool? nearMe,
    bool? loading,
    bool? loadingMore,
    bool? moreFailed,
    OwnDataProblem? Function()? problem,
    String? Function()? selectedId,
    OwnDataPlace? Function()? detail,
    bool? detailLoading,
    bool? detailWithdrawn,
  }) =>
      OwnDataMapState(
        viewport: viewport ?? this.viewport,
        filters: filters ?? this.filters,
        me: me == null ? this.me : me(),
        total: total == null ? this.total : total(),
        hasReviewed: hasReviewed ?? this.hasReviewed,
        marks: marks ?? this.marks,
        places: places ?? this.places,
        nearMe: nearMe ?? this.nearMe,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        moreFailed: moreFailed ?? this.moreFailed,
        problem: problem == null ? this.problem : problem(),
        selectedId: selectedId == null ? this.selectedId : selectedId(),
        detail: detail == null ? this.detail : detail(),
        detailLoading: detailLoading ?? this.detailLoading,
        detailWithdrawn: detailWithdrawn ?? this.detailWithdrawn,
      );
}

/// Peta yang sentiasa mengikut apa yang dilihat: setiap kali kawasan, penapis
/// atau kedudukan pengguna berubah, jumlah dan kedainya diambil semula.
///
/// Jawapan yang lambat untuk kawasan lama tidak pernah menggantikan yang baharu,
/// dan pin lama kekal di skrin sehingga yang baharu sampai.
class OwnDataMapController extends StateNotifier<OwnDataMapState> {
  OwnDataMapController(this.repository) : super(const OwnDataMapState());

  final OwnDataRepository repository;
  static const pageSize = 30, maxPlaces = HttpOwnDataRepository.maxOffset;

  /// Menunggu jari berhenti sebelum bertanya kepada pelayan.
  static const settle = Duration(milliseconds: 350);

  /// Sambungan telefon yang terputus sekejap dicuba sekali lagi sendiri.
  static const retryAfter = Duration(milliseconds: 1500);

  Timer? _timer;
  int _query = 0, _detail = 0, _offset = 0;

  /// Soalan bagi senarai yang sedang dipaparkan, supaya halaman seterusnya
  /// disusun dari titik yang sama.
  ({
    OwnDataBounds area,
    OwnDataPoint? near,
    OwnDataAreaFilters filters
  })? _asked;

  /// Kawasan yang kini dilihat. Gerakan yang tidak ketara diabaikan.
  void show(OwnDataBounds b) {
    final now = state.viewport;
    if (!b.valid || b == now) return;
    if (now != null && state.problem == null && _same(now, b)) return;
    state = state.copyWith(viewport: b);
    _schedule(now == null ? Duration.zero : settle);
  }

  static bool _same(OwnDataBounds a, OwnDataBounds b) {
    final lat = (a.north - a.south) * .01, lng = (a.east - a.west) * .01;
    return (a.south - b.south).abs() < lat &&
        (a.north - b.north).abs() < lat &&
        (a.west - b.west).abs() < lng &&
        (a.east - b.east).abs() < lng;
  }

  /// Pengguna bergerak. Senarai disusun semula apabila jaraknya cukup berubah.
  void locate(OwnDataPoint? me) {
    state = state.copyWith(me: () => me);
    final near = _asked?.near;
    final inside = _inside(me);
    if (inside == null ? near == null : near != null && _close(near, inside)) {
      return;
    }
    if (state.viewport != null) _schedule(settle);
  }

  static bool _close(OwnDataPoint a, OwnDataPoint b) =>
      ownDataDistanceKm(a, b) < .1;

  /// Kedudukan pengguna hanya menentukan susunan jika ia di dalam kawasan;
  /// melihat Pulau Pinang dari KL disusun dari tengah peta.
  OwnDataPoint? _inside(OwnDataPoint? me) {
    final b = state.viewport;
    return me != null &&
            b != null &&
            me.latitude >= b.south &&
            me.latitude <= b.north &&
            me.longitude >= b.west &&
            me.longitude <= b.east
        ? me
        : null;
  }

  /// [wait] untuk teks yang sedang ditaip; cip dan butang terus mencari.
  void filter(OwnDataAreaFilters filters, {Duration wait = Duration.zero}) {
    if (filters == state.filters) return;
    state = state.copyWith(filters: filters);
    if (!filters.validTerm) {
      _timer?.cancel();
      _query++;
      state = state.copyWith(loading: false, loadingMore: false);
    } else if (state.viewport != null) {
      _schedule(wait);
    }
  }

  /// Ambil semula kawasan ini, contohnya selepas gagal atau aplikasi dibuka
  /// semula.
  void refresh() {
    if (state.viewport != null && state.filters.validTerm) {
      _schedule(Duration.zero);
    }
  }

  void _schedule(Duration wait) {
    if (!state.filters.validTerm) return;
    _timer?.cancel();
    _query++; // Jawapan yang masih dalam perjalanan sudah lapuk.
    state = state.copyWith(loading: true, loadingMore: false);
    if (wait == Duration.zero) {
      unawaited(_load());
    } else {
      _timer = Timer(wait, () => unawaited(_load()));
    }
  }

  Future<void> _load({bool again = false}) async {
    final token = ++_query, area = state.viewport!, filters = state.filters;
    final near = _inside(state.me);
    try {
      final answer = await repository.map(
        area,
        near: near,
        limit: pageSize,
        filters: filters,
      );
      if (!mounted || token != _query) return;
      _asked = (area: area, near: near, filters: filters);
      _offset = answer.places.length;
      state = state.copyWith(
        total: () => answer.total,
        hasReviewed: answer.hasReviewed,
        marks: answer.marks,
        places: answer.places,
        nearMe: near != null,
        loading: false,
        moreFailed: false,
        problem: () => null,
      );
    } on Object catch (error) {
      if (!mounted || token != _query) return;
      final problem = error is OwnDataException
          ? error.problem
          : OwnDataProblem.unavailable;
      if (problem == OwnDataProblem.unavailable && !again) {
        _timer = Timer(retryAfter, () => unawaited(_load(again: true)));
        return;
      }
      _asked = null;
      // Pin yang sudah ada kekal betul; jumlah dan senarai bukan untuk sini.
      state = state.copyWith(
        total: () => null,
        places: const [],
        loading: false,
        problem: () => problem,
      );
    }
  }

  /// Halaman seterusnya bagi senarai yang sama.
  Future<void> more() async {
    final asked = _asked;
    if (asked == null || state.loading || state.loadingMore || !state.hasMore) {
      return;
    }
    final token = _query;
    state = state.copyWith(loadingMore: true, moreFailed: false);
    try {
      final answer = await repository.map(
        asked.area,
        near: asked.near,
        limit: pageSize,
        offset: _offset,
        marks: false,
        filters: asked.filters,
      );
      if (!mounted || token != _query) return;
      final have = {for (final p in state.places) p.canonicalId};
      _offset += answer.places.length;
      state = state.copyWith(
        loadingMore: false,
        // Kedai yang ditarik balik di tengah jalan boleh menamatkan senarai awal.
        moreFailed: answer.places.isEmpty,
        places: List.unmodifiable([
          ...state.places,
          for (final p in answer.places)
            if (have.add(p.canonicalId)) p,
        ]),
      );
    } catch (_) {
      if (!mounted || token != _query) return;
      state = state.copyWith(loadingMore: false, moreFailed: true);
    }
  }

  Future<void> select(String id) async {
    final token = ++_detail;
    state = state.copyWith(
      selectedId: () => id,
      detail: () => null,
      detailLoading: true,
      detailWithdrawn: false,
    );
    try {
      final p = await repository.detail(id);
      if (!mounted || token != _detail) return;
      final shown = p == null &&
          (state.marks.any((m) => m.id == id) ||
              state.places.any((x) => x.canonicalId == id));
      state = state.copyWith(
        detail: () => p,
        detailLoading: false,
        detailWithdrawn: p == null,
        // Pin kedai yang ditarik balik hilang serta-merta.
        total: shown && state.total != null ? () => state.total! - 1 : null,
        marks: shown
            ? [
                for (final m in state.marks)
                  if (m.id != id) m,
              ]
            : null,
        places: shown
            ? [
                for (final x in state.places)
                  if (x.canonicalId != id) x,
              ]
            : null,
      );
    } catch (_) {
      if (!mounted || token != _detail) return;
      state = state.copyWith(detailLoading: false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _query++;
    _detail++;
    super.dispose();
  }
}
