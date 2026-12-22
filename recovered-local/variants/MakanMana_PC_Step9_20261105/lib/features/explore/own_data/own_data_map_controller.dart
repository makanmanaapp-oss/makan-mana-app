import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/own_data/own_data_place.dart';

class OwnDataMapState {
  const OwnDataMapState({
    this.viewport,
    this.places = const [],
    this.cursor,
    this.loading = false,
    this.searched = false,
    this.capped = false,
    this.problem,
    this.selectedId,
    this.detail,
    this.detailLoading = false,
    this.detailWithdrawn = false,
    this.detailError = false,
  });
  final OwnDataBounds? viewport;
  final List<OwnDataPlace> places;
  final String? cursor, selectedId;
  final bool loading,
      searched,
      capped,
      detailLoading,
      detailWithdrawn,
      detailError;
  final OwnDataProblem? problem;
  final OwnDataPlace? detail;
}

class OwnDataMapController extends StateNotifier<OwnDataMapState> {
  OwnDataMapController(this.repository) : super(const OwnDataMapState());
  final OwnDataRepository repository;
  int _query = 0, _detail = 0;
  static const maxPlaces = 300;
  void viewportChanged(OwnDataBounds b) {
    if (b == state.viewport) return;
    _query++;
    _detail++;
    state = OwnDataMapState(
      viewport: b,
      problem: b.searchable ? null : OwnDataProblem.areaTooLarge,
    );
  }

  void clearSession() {
    _query++;
    _detail++;
    state = const OwnDataMapState();
  }

  Future<void> search({bool more = false}) async {
    final before = state, b = state.viewport;
    if (b == null ||
        state.loading ||
        (more && (state.cursor == null || state.capped))) {
      return;
    }
    if (!b.searchable) {
      state = OwnDataMapState(
        viewport: b,
        problem: OwnDataProblem.areaTooLarge,
      );
      return;
    }
    final token = ++_query;
    _detail++;
    final retained = more ? before.places : <OwnDataPlace>[];
    state = OwnDataMapState(
      viewport: b,
      places: retained,
      cursor: more ? before.cursor : null,
      loading: true,
      searched: true,
    );
    try {
      final page = await repository.area(b, after: more ? before.cursor! : '');
      if (!mounted || token != _query) return;
      final ids = retained.map((p) => p.canonicalId).toSet();
      if (page.places.any((p) => !ids.add(p.canonicalId))) {
        throw const OwnDataException(OwnDataProblem.invalidResponse);
      }
      final all = [...retained, ...page.places];
      state = OwnDataMapState(
        viewport: b,
        places: List.unmodifiable(all.take(maxPlaces)),
        cursor: all.length >= maxPlaces ? null : page.nextCursor,
        searched: true,
        capped: all.length >= maxPlaces && page.nextCursor != null,
      );
    } catch (e) {
      if (!mounted || token != _query) return;
      state = OwnDataMapState(
        viewport: b,
        places: retained,
        cursor: more ? before.cursor : null,
        searched: true,
        problem: e is OwnDataException ? e.problem : OwnDataProblem.unavailable,
      );
    }
  }

  Future<void> select(String id) async {
    final token = ++_detail;
    void update({
      OwnDataPlace? detail,
      bool loading = false,
      bool withdrawn = false,
      bool error = false,
      List<OwnDataPlace>? places,
    }) {
      final s = state;
      state = OwnDataMapState(
        viewport: s.viewport,
        places: places ?? s.places,
        cursor: s.cursor,
        searched: s.searched,
        capped: s.capped,
        loading: s.loading,
        problem: s.problem,
        selectedId: id,
        detail: detail,
        detailLoading: loading,
        detailWithdrawn: withdrawn,
        detailError: error,
      );
    }

    update(loading: true);
    try {
      final p = await repository.detail(id);
      if (!mounted || token != _detail) return;
      update(
        detail: p,
        withdrawn: p == null,
        places: List.unmodifiable(state.places.expand((old) {
          if (old.canonicalId != id) return [old];
          return p != null && (state.viewport?.contains(p) ?? false)
              ? [p]
              : <OwnDataPlace>[];
        })),
      );
    } catch (_) {
      if (mounted && token == _detail) update(error: true);
    }
  }

  @override
  void dispose() {
    _query++;
    _detail++;
    super.dispose();
  }
}
