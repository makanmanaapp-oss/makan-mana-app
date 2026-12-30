import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_controller.dart';
import 'own_data_fixtures.dart';

/// Di dalam [ownBounds], lebih 100 m antara satu sama lain.
const here = (latitude: 3.14, longitude: 101.69);
const nextStreet = (latitude: 3.142, longitude: 101.69);
const nextHouse = (latitude: 3.1405, longitude: 101.69);
const elsewhere = OwnDataBounds(5.3, 5.4, 100.3, 100.4);

void main() {
  late FakeOwnDataRepository repo;
  late OwnDataMapController controller;
  setUp(() {
    repo = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    controller = OwnDataMapController(repo);
  });
  tearDown(() {
    if (controller.mounted) controller.dispose();
  });

  /// Masa palsu, supaya jeda peta diuji tepat tanpa menunggu.
  void timed(void Function(FakeAsync time) body) => fakeAsync((time) {
        body(time);
        controller.dispose();
        time.flushTimers();
      });

  test('the first area loads at once; every later area loads by itself', () {
    timed((time) {
      controller.show(ownBounds);
      expect(repo.calls, hasLength(1));
      expect(controller.state.loading, isTrue);
      time.flushMicrotasks();
      expect(controller.state.total, 1);
      expect(controller.state.loading, isFalse);

      repo.onArea = (_, __, ___) async =>
          OwnDataPage([ownPlace('PLC-B'), ownPlace('PLC-C')], null);
      controller.show(elsewhere);
      expect(controller.state.total, 1, reason: 'angka tadi kekal, dimalapkan');
      expect(controller.state.loading, isTrue);
      expect(repo.calls, hasLength(1), reason: 'peta masih bergerak');
      time.elapse(OwnDataMapController.settle);
      expect(repo.calls.last.$1, elsewhere);
      expect(controller.state.total, 2);
      expect(
        [for (final p in controller.state.places) p.canonicalId],
        ['PLC-B', 'PLC-C'],
      );
    });
  });

  test('one question after a long drag, for where it stopped', () {
    timed((time) {
      controller.show(ownBounds);
      time.flushMicrotasks();
      late OwnDataBounds last;
      for (var i = 1; i <= 20; i++) {
        last = OwnDataBounds(3.1 + i * .01, 3.2 + i * .01, 101.6, 101.7);
        controller.show(last);
        time.elapse(const Duration(milliseconds: 60));
      }
      time.elapse(const Duration(seconds: 2));
      expect(repo.calls, hasLength(2));
      expect(repo.calls.last.$1, last);
    });
  });

  test('a movement too small to see asks nothing', () {
    timed((time) {
      controller.show(ownBounds);
      time.flushMicrotasks();
      controller.show(const OwnDataBounds(3.1003, 3.2003, 101.6, 101.7));
      controller.show(ownBounds);
      time.elapse(const Duration(seconds: 2));
      expect(repo.calls, hasLength(1));
    });
  });

  test('a late answer for the old area never replaces the new one', () {
    timed((time) {
      final a = Completer<OwnDataPage>(), b = Completer<OwnDataPage>();
      repo.onArea =
          (_, __, ___) => repo.calls.length == 1 ? a.future : b.future;
      controller.show(ownBounds);
      controller.show(elsewhere);
      // Yang lama sampai semasa yang baharu belum pun ditanya.
      a.complete(OwnDataPage([ownPlace('PLC-A')], null));
      time.flushMicrotasks();
      expect(controller.state.places, isEmpty);
      expect(controller.state.loading, isTrue);
      time.elapse(OwnDataMapController.settle);
      b.complete(OwnDataPage([ownPlace('PLC-B')], null));
      time.flushMicrotasks();
      expect(controller.state.places.single.canonicalId, 'PLC-B');
      expect(controller.state.loading, isFalse);
    });
  });

  test('a dropped connection is tried once more, then reported honestly', () {
    timed((time) {
      controller.show(ownBounds);
      time.flushMicrotasks();
      final drawn = controller.state.marks;
      repo.onArea = (_, __, ___) async =>
          throw const OwnDataException(OwnDataProblem.unavailable);
      controller.show(elsewhere);
      time.elapse(OwnDataMapController.settle);
      expect(repo.calls, hasLength(2));
      expect(controller.state.problem, isNull, reason: 'masih dicuba');
      expect(controller.state.loading, isTrue);
      time.elapse(OwnDataMapController.retryAfter);
      expect(repo.calls, hasLength(3));
      time.elapse(const Duration(minutes: 5));
      expect(repo.calls, hasLength(3), reason: 'tidak mencuba selamanya');
      expect(controller.state.problem, OwnDataProblem.unavailable);
      expect(controller.state.total, isNull, reason: 'bukan 0 dan bukan lama');
      expect(controller.state.places, isEmpty);
      expect(controller.state.marks, drawn, reason: 'pinnya masih betul');

      repo.onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
      controller.refresh();
      time.flushMicrotasks();
      expect(controller.state.problem, isNull);
      expect(controller.state.total, 1);
    });
  });

  test('a second try that works leaves no error behind', () {
    timed((time) {
      repo.onArea = (_, __, ___) async => repo.calls.length == 1
          ? throw const OwnDataException(OwnDataProblem.unavailable)
          : OwnDataPage([ownPlace()], null);
      controller.show(ownBounds);
      time.elapse(OwnDataMapController.retryAfter);
      expect(repo.calls, hasLength(2));
      expect(controller.state.total, 1);
      expect(controller.state.problem, isNull);
    });
  });

  test('a wrong answer is not tried again and moving on recovers', () {
    timed((time) {
      repo.onArea = (_, __, ___) async =>
          throw const OwnDataException(OwnDataProblem.invalidResponse);
      controller.show(ownBounds);
      time.elapse(const Duration(seconds: 5));
      expect(repo.calls, hasLength(1));
      expect(controller.state.problem, OwnDataProblem.invalidResponse);
      repo.onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
      controller.show(elsewhere);
      time.elapse(OwnDataMapController.settle);
      expect(controller.state.total, 1);
    });
  });

  test('my position orders the list only while it is on the visible map', () {
    timed((time) {
      controller.show(ownBounds);
      time.flushMicrotasks();
      expect(repo.near, [null]);
      expect(controller.state.nearMe, isFalse);
      controller.locate(here);
      time.elapse(OwnDataMapController.settle);
      expect(repo.near.last, here);
      expect(controller.state.nearMe, isTrue);
      controller.show(elsewhere);
      time.elapse(OwnDataMapController.settle);
      expect(repo.near.last, isNull);
      expect(controller.state.nearMe, isFalse);
      expect(controller.state.me, here, reason: 'titik biru kekal');
    });
  });

  test('walking reorders the list after 100 m, not at every step', () {
    timed((time) {
      controller.show(ownBounds);
      controller.locate(here);
      time.elapse(const Duration(seconds: 1));
      final before = repo.calls.length;
      controller.locate(nextHouse);
      time.elapse(const Duration(seconds: 1));
      expect(repo.calls, hasLength(before));
      expect(controller.state.me, nextHouse, reason: 'titik biru ikut');
      controller.locate(nextStreet);
      time.elapse(const Duration(seconds: 1));
      expect(repo.calls, hasLength(before + 1));
      expect(repo.near.last, nextStreet);
    });
  });

  test('a chip searches at once, typing waits, and only the last word asks',
      () {
    timed((time) {
      controller.show(ownBounds);
      time.flushMicrotasks();
      controller.filter(const OwnDataAreaFilters(meal: MealTime.night));
      expect(repo.filtersUsed.last.meal, MealTime.night);
      time.flushMicrotasks();
      final before = repo.calls.length;
      for (final term in ['r', 'ro', 'rot', 'roti']) {
        controller.filter(
          controller.state.filters.copyWith(term: term),
          wait: const Duration(milliseconds: 500),
        );
        time.elapse(const Duration(milliseconds: 120));
      }
      expect(repo.calls, hasLength(before));
      time.elapse(const Duration(seconds: 1));
      expect(repo.calls, hasLength(before + 1));
      expect(
        repo.filtersUsed.last,
        const OwnDataAreaFilters(term: 'roti', meal: MealTime.night),
      );
      controller.filter(controller.state.filters);
      time.elapse(const Duration(seconds: 1));
      expect(repo.calls, hasLength(before + 1), reason: 'tiada yang berubah');
    });
  });

  test('a term that is too long asks nothing until it is shortened', () {
    timed((time) {
      controller.show(ownBounds);
      time.flushMicrotasks();
      controller.filter(OwnDataAreaFilters(term: 'x' * 81));
      controller.show(elsewhere);
      controller.refresh();
      time.elapse(const Duration(seconds: 2));
      expect(repo.calls, hasLength(1));
      expect(controller.state.loading, isFalse);
      controller.filter(const OwnDataAreaFilters(term: 'x'));
      time.flushMicrotasks();
      expect(repo.calls.last.$1, elsewhere);
    });
  });

  test('more pages keep the same question, order and total', () {
    timed((time) {
      final all = [for (var i = 0; i < 65; i++) ownPlace('PLC-$i')];
      repo.onArea = (_, __, ___) async => OwnDataPage(all, null);
      controller.show(ownBounds);
      controller.locate(here);
      time.elapse(const Duration(seconds: 1));
      expect(controller.state.total, 65);
      expect(controller.state.places, hasLength(30));
      expect(controller.state.hasMore, isTrue);
      controller.locate(nextHouse); // Belum cukup jauh untuk menyusun semula.
      unawaited(controller.more());
      unawaited(controller.more()); // Skrol laju tidak bertanya dua kali.
      time.flushMicrotasks();
      expect(repo.offsets.last, 30);
      expect(repo.near.last, here);
      unawaited(controller.more());
      time.flushMicrotasks();
      expect(
        [for (final p in controller.state.places) p.canonicalId],
        [for (final p in all) p.canonicalId],
      );
      expect(controller.state.hasMore, isFalse);
      final calls = repo.calls.length;
      unawaited(controller.more());
      time.flushMicrotasks();
      expect(repo.calls, hasLength(calls));
      expect(controller.state.marks, hasLength(65), reason: 'pin kekal');
    });
  });

  test('a page for the old area is dropped when the map moves', () {
    timed((time) {
      final page = Completer<OwnDataPage>();
      final all = [for (var i = 0; i < 40; i++) ownPlace('PLC-$i')];
      repo.onArea = (_, __, ___) => repo.calls.length == 2
          ? page.future
          : Future.value(OwnDataPage(all, null));
      controller.show(ownBounds);
      time.flushMicrotasks();
      unawaited(controller.more());
      controller.show(elsewhere);
      page.complete(OwnDataPage(all, null));
      time.elapse(const Duration(seconds: 1));
      expect(controller.state.places, hasLength(30));
      expect(controller.state.loadingMore, isFalse);
      unawaited(controller.more());
      time.flushMicrotasks();
      expect(controller.state.places, hasLength(40));
    });
  });

  test('a failed page keeps what is shown and can be tried again', () {
    timed((time) {
      final all = [for (var i = 0; i < 40; i++) ownPlace('PLC-$i')];
      repo.onArea = (_, __, ___) async => repo.calls.length == 2
          ? throw const OwnDataException(OwnDataProblem.unavailable)
          : OwnDataPage(all, null);
      controller.show(ownBounds);
      time.flushMicrotasks();
      unawaited(controller.more());
      time.flushMicrotasks();
      expect(controller.state.places, hasLength(30));
      expect(controller.state.moreFailed, isTrue);
      expect(controller.state.total, 40);
      unawaited(controller.more());
      time.flushMicrotasks();
      expect(controller.state.places, hasLength(40));
      expect(controller.state.moreFailed, isFalse);
    });
  });

  test('a withdrawn shop leaves the map, the list and the count', () async {
    repo.onArea = (_, __, ___) async =>
        OwnDataPage([ownPlace(), ownPlace('PLC-B')], null);
    controller.show(ownBounds);
    await pumpEventQueue();
    await controller.select('PLC-A');
    expect(controller.state.detail, isNotNull);
    expect(controller.state.total, 2);
    repo.onDetail = (_) async => null;
    await controller.select('PLC-A');
    expect(repo.detailCalls, hasLength(2), reason: 'sentiasa diambil semula');
    expect(controller.state.detail, isNull);
    expect(controller.state.detailWithdrawn, isTrue);
    expect(controller.state.total, 1);
    expect(controller.state.marks.single.id, 'PLC-B');
    expect(controller.state.places.single.canonicalId, 'PLC-B');
  });

  test('a network failure is not reported as a withdrawn shop', () async {
    repo.onDetail = (_) async => throw Exception('offline');
    await controller.select('PLC-A');
    expect(controller.state.detail, isNull);
    expect(controller.state.detailLoading, isFalse);
    expect(controller.state.detailWithdrawn, isFalse);
  });

  test('nothing in flight touches a closed map', () async {
    final page = Completer<OwnDataPage>(), detail = Completer<OwnDataPlace?>();
    repo
      ..onArea = ((_, __, ___) => page.future)
      ..onDetail = (_) => detail.future;
    controller.show(ownBounds);
    final selected = controller.select('PLC-A');
    controller.dispose();
    page.complete(OwnDataPage([ownPlace()], null));
    detail.complete(ownPlace());
    await selected;
    await pumpEventQueue();
  });

  test('distance is right to the metre at Malaysian latitudes', () {
    // Satu darjah latitud ialah 111.19 km pada sfera berjejari 6371 km.
    expect(
      ownDataDistanceKm(
        (latitude: 3, longitude: 101),
        (latitude: 4, longitude: 101),
      ),
      closeTo(111.19, .01),
    );
    expect(ownDataDistanceKm(here, here), 0);
  });
}
