import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_controller.dart';
import 'own_data_fixtures.dart';

void main() {
  late FakeOwnDataRepository repo;
  late OwnDataMapController controller;
  setUp(() {
    repo = FakeOwnDataRepository();
    controller = OwnDataMapController(repo);
  });
  tearDown(() {
    if (controller.mounted) controller.dispose();
  });
  test('viewport movement never fetches until explicit search', () async {
    controller.viewportChanged(ownBounds);
    expect(repo.calls, isEmpty);
    await controller.search();
    expect(repo.calls.length, 1);
    expect(controller.state.searched, isTrue);
  });
  test('late old-area response cannot overwrite new-area results', () async {
    final a = Completer<OwnDataPage>(), b = Completer<OwnDataPage>();
    repo.onArea = (_, __, ___) => repo.calls.length == 1 ? a.future : b.future;
    controller.viewportChanged(ownBounds);
    final first = controller.search();
    controller.viewportChanged(const OwnDataBounds(3.1, 3.25, 101.6, 101.7));
    final second = controller.search();
    b.complete(OwnDataPage([ownPlace('PLC-B')], null));
    await second;
    a.complete(OwnDataPage([ownPlace('PLC-A')], null));
    await first;
    expect(controller.state.places.single.canonicalId, 'PLC-B');
  });
  test(
    'refresh failure clears prior pins and does not retain stale results',
    () async {
      repo.onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
      controller.viewportChanged(ownBounds);
      await controller.search();
      repo.onArea = (_, __, ___) async =>
          throw const OwnDataException(OwnDataProblem.unavailable);
      await controller.search();
      expect(controller.state.places, isEmpty);
      expect(controller.state.problem, OwnDataProblem.unavailable);
    },
  );
  test(
    'cursor belongs to current viewport and is reset by area change',
    () async {
      repo.onArea = (_, after, ___) async => OwnDataPage([
            ownPlace(after.isEmpty ? 'PLC-A' : 'PLC-B'),
          ], after.isEmpty ? 'PLC-A' : null);
      controller.viewportChanged(ownBounds);
      await controller.search();
      await controller.search(more: true);
      expect(repo.calls.last.$2, 'PLC-A');
      expect(controller.state.places.length, 2);
      controller.viewportChanged(const OwnDataBounds(3.1, 3.25, 101.6, 101.7));
      expect(controller.state.places, isEmpty);
      await controller.search();
      expect(repo.calls.last.$2, '');
    },
  );
  test(
    'changing filters invalidates the old cursor and in-flight page',
    () async {
      final oldPage = Completer<OwnDataPage>();
      controller.viewportChanged(ownBounds);
      repo.onArea = (_, after, __) async =>
          after.isEmpty ? OwnDataPage([ownPlace()], 'PLC-A') : oldPage.future;
      await controller.search();
      final more = controller.search(more: true);
      const filters = OwnDataAreaFilters(term: 'Bangi');
      controller.filtersChanged(filters);
      expect(controller.state.places, isEmpty);
      expect(controller.state.cursor, isNull);
      expect(repo.calls, hasLength(2));
      repo.onArea =
          (_, __, ___) async => OwnDataPage([ownPlace('PLC-C')], null);
      await controller.search();
      oldPage.complete(OwnDataPage([ownPlace('PLC-B')], null));
      await more;
      expect(repo.calls.last.$2, '');
      expect(repo.filtersUsed.last, filters);
      expect(controller.state.places.single.canonicalId, 'PLC-C');
    },
  );

  test(
    'detail is fetched again and withdrawal removes the current pin',
    () async {
      repo.onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
      controller.viewportChanged(ownBounds);
      await controller.search();
      await controller.select('PLC-A');
      expect(controller.state.detail, isNotNull);
      repo.onDetail = (_) async => null;
      await controller.select('PLC-A');
      expect(repo.detailCalls.length, 2);
      expect(controller.state.detail, isNull);
      expect(controller.state.detailWithdrawn, isTrue);
      expect(controller.state.places, isEmpty);
    },
  );
  test('loading another page does not restore a withdrawn pin', () async {
    final next = Completer<OwnDataPage>();
    repo.onArea = (_, after, __) async =>
        after.isEmpty ? OwnDataPage([ownPlace()], 'PLC-A') : next.future;
    controller.viewportChanged(ownBounds);
    await controller.search();
    final paging = controller.search(more: true);
    repo.onDetail = (_) async => null;
    await controller.select('PLC-A');
    next.complete(OwnDataPage([ownPlace('PLC-B')], null));
    await paging;
    expect(controller.state.places.single.canonicalId, 'PLC-B');
    expect(controller.state.selectedId, 'PLC-A');
    expect(controller.state.detailWithdrawn, isTrue);
  });

  test('network failure is not reported as a withdrawn restaurant', () async {
    await controller.select('PLC-A');
    repo.onDetail = (_) async => throw Exception('offline');
    await controller.select('PLC-A');
    expect(controller.state.detail, isNull);
    expect(controller.state.detailError, isTrue);
    expect(controller.state.detailWithdrawn, isFalse);
  });
  test('account reset and disposal invalidate in-flight detail work', () async {
    final p = Completer<OwnDataPlace?>();
    repo.onDetail = (_) => p.future;
    final selected = controller.select('PLC-A');
    controller.clearSession();
    p.complete(ownPlace());
    await selected;
    expect(controller.state.selectedId, isNull);
    expect(controller.state.detail, isNull);
    final q = Completer<OwnDataPage>();
    repo.onArea = (_, __, ___) => q.future;
    controller.viewportChanged(ownBounds);
    final search = controller.search();
    controller.dispose();
    q.complete(OwnDataPage([ownPlace()], null));
    await search;
  });
  test('one search loads every page, then stops at the last or at 300',
      () async {
    List<OwnDataPlace> rows(String after) {
      final start = after.isEmpty ? 0 : int.parse(after.substring(4)) + 1;
      return List.generate(
        100,
        (i) => ownPlace('PLC-${(start + i).toString().padLeft(4, '0')}'),
      );
    }

    var last = 2;
    repo.onArea = (_, after, limit) async {
      expect(limit, 100);
      final page = rows(after);
      return OwnDataPage(
        page,
        repo.calls.length == last ? null : page.last.canonicalId,
      );
    };
    controller.viewportChanged(ownBounds);
    await controller.searchAll();
    expect(controller.state.places.length, 200);
    expect(controller.state.capped, isFalse);
    repo.calls.clear();
    last = 99;
    await controller.searchAll();
    expect(repo.calls.length, 3);
    expect(controller.state.places.length, 300);
    expect(controller.state.capped, isTrue);
  });
  test('moving the map or a failed page ends the page loading', () async {
    repo.onArea = (_, after, __) async {
      if (after.isEmpty) return OwnDataPage([ownPlace()], 'PLC-A');
      controller.viewportChanged(const OwnDataBounds(3.1, 3.25, 101.6, 101.7));
      return OwnDataPage([ownPlace('PLC-B')], 'PLC-B');
    };
    controller.viewportChanged(ownBounds);
    await controller.searchAll();
    expect(repo.calls.length, 2);
    expect(controller.state.places, isEmpty);
    repo.onArea = (_, after, __) async => after.isEmpty
        ? OwnDataPage([ownPlace()], 'PLC-A')
        : throw const OwnDataException(OwnDataProblem.unavailable);
    await controller.searchAll();
    expect(repo.calls.length, 4);
    expect(controller.state.places.single.canonicalId, 'PLC-A');
    expect(controller.state.cursor, 'PLC-A', reason: 'boleh cuba lagi');
  });
  test('map accumulation is capped at 300 and requests stop', () async {
    var page = 0;
    repo.onArea = (_, __, ___) async {
      final rows = List.generate(
        50,
        (i) => ownPlace('PLC-${(page * 50 + i).toString().padLeft(4, '0')}'),
      );
      page++;
      return OwnDataPage(rows, rows.last.canonicalId);
    };
    controller.viewportChanged(ownBounds);
    await controller.search();
    for (var i = 0; i < 6; i++) {
      await controller.search(more: true);
    }
    expect(controller.state.places.length, 300);
    expect(controller.state.capped, isTrue);
    expect(repo.calls.length, 6);
  });
  test(
    'fresh detail updates moved pin or removes it from the old viewport',
    () async {
      repo.onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
      controller.viewportChanged(ownBounds);
      await controller.search();
      repo.onDetail = (_) async => OwnDataPlace.fromJson({
            ...ownRow(),
            'display_name': 'Reviewed new name',
            'latitude': 3.16,
          });
      await controller.select('PLC-A');
      expect(controller.state.places.single.name, 'Reviewed new name');
      expect(controller.state.places.single.latitude, 3.16);
      repo.onDetail =
          (_) async => OwnDataPlace.fromJson({...ownRow(), 'latitude': 4.0});
      await controller.select('PLC-A');
      expect(controller.state.places, isEmpty);
      expect(controller.state.detail!.latitude, 4.0);
      expect(controller.state.detailWithdrawn, isFalse);
    },
  );
}
