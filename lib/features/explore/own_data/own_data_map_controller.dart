import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/own_data/own_data_place.dart';

class OwnDataMapState {
  const OwnDataMapState({
    this.viewport,
    this.filters = const OwnDataAreaFilters(),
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
  final OwnDataAreaFilters filters;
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
  static const maxPlaces = 300, pageSize = 100;
  void viewportChanged(OwnDataBounds b) {
    if (b == state.viewport) return;
    _query++;
    _detail++;
    state = OwnDataMapState(
      viewport: b,
      filters: state.filters,
      problem: b.searchable ? null : OwnDataProblem.areaTooLarge,
    );
  }

  void filtersChanged(OwnDataAreaFilters filters) {
    if (filters == state.filters) return;
    _query++;
    _detail++;
    final viewport = state.viewport;
    state = OwnDataMapState(
      viewport: viewport,
      filters: filters,
      problem: viewport != null && !viewport.searchable
          ? OwnDataProblem.areaTooLarge
          : null,
    );
  }

  void clearSession({bool preserveFilters = false}) {
    _query++;
    _detail++;
    state = OwnDataMapState(
      filters: preserveFilters ? state.filters : const OwnDataAreaFilters(),
    );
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
        filters: before.filters,
        problem: OwnDataProblem.areaTooLarge,
      );
      return;
    }
    final token = ++_query;
    if (!more) _detail++;
    void updatePage({
      required List<OwnDataPlace> places,
      String? cursor,
      bool loading = false,
      bool capped = false,
      OwnDataProblem? problem,
    }) {
      final selection = more ? state : null;
      state = OwnDataMapState(
        viewport: b,
        filters: before.filters,
        places: places,
        cursor: cursor,
        loading: loading,
        searched: true,
        capped: capped,
        problem: problem,
        selectedId: selection?.selectedId,
        detail: selection?.detail,
        detailLoading: selection?.detailLoading ?? false,
        detailWithdrawn: selection?.detailWithdrawn ?? false,
        detailError: selection?.detailError ?? false,
      );
    }

    updatePage(
      places: more ? before.places : const [],
      cursor: more ? before.cursor : null,
      loading: true,
    );
    try {
      final page = await repository.area(
        b,
        after: more ? before.cursor! : '',
        limit: pageSize,
        filters: before.filters,
      );
      if (!mounted || token != _query) return;
      // A detail request can remove a withdrawn pin while the next page loads.
      final retained = state.places;
      final ids = retained.map((p) => p.canonicalId).toSet();
      if (page.places.any((p) => !ids.add(p.canonicalId))) {
        throw const OwnDataException(OwnDataProblem.invalidResponse);
      }
      final all = [...retained, ...page.places];
      updatePage(
        places: List.unmodifiable(all.take(maxPlaces)),
        cursor: all.length >= maxPlaces ? null : page.nextCursor,
        capped: all.length >= maxPlaces && page.nextCursor != null,
      );
    } catch (e) {
      if (!mounted || token != _query) return;
      updatePage(
        places: state.places,
        cursor: more ? before.cursor : null,
        problem: e is OwnDataException ? e.problem : OwnDataProblem.unavailable,
      );
    }
  }

  /// One tap on search loads up to [maxPlaces], page by page, so the first pins
  /// show early. Moving the map or changing a filter stops it.
  Future<void> searchAll() async {
    await search();
    while (mounted &&
        !state.loading &&
        state.problem == null &&
        state.cursor != null) {
      await search(more: true);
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
        filters: s.filters,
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
        places: List.unmodifiable(
          state.places.expand((old) {
            if (old.canonicalId != id) return [old];
            if (p == null ||
                !(state.viewport?.contains(p) ?? false) ||
                !state.filters.acceptsPublishedFlags(p)) {
              return <OwnDataPlace>[];
            }
            // Search was evaluated by the server. If searched text changed,
            // wait for the next area query rather than guessing its collation.
            if (state.filters.term.trim().isNotEmpty &&
                (p.name != old.name ||
                    p.branch != old.branch ||
                    p.address != old.address ||
                    p.category != old.category)) {
              return <OwnDataPlace>[];
            }
            return [p];
          }),
        ),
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
