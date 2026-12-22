import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'location_context_provider.dart';

/// How long a Home card waits for the authoritative location before it stops
/// spinning. Same budget as Explore (`ExplorePaginationController`): long enough
/// to read a permission dialog, short enough that a location request that never
/// completes cannot leave the card spinning (D1, SM-A055F).
const Duration kHomeLocationBudget = Duration(seconds: 20);

/// Awaits [source] for at most [budget] on behalf of the provider owning [ref].
///
/// Returns null when the budget runs out. Each call gets its own timer (no
/// shared field, no `Future.timeout`), and the timer is cancelled when the
/// provider is disposed, so no timer outlives the provider.
///
/// A location that arrives AFTER the budget refreshes the provider instead of
/// being dropped, so the card leaves its retry state by itself once the user
/// answers a slow permission dialog.
Future<LocationRequestContext?> awaitLocationWithinBudget(
  Ref ref,
  Future<LocationRequestContext> source, {
  Duration budget = kHomeLocationBudget,
}) {
  final result = Completer<LocationRequestContext?>();
  var disposed = false;
  final timer = Timer(budget, () {
    if (!result.isCompleted) result.complete(null);
  });
  // Disposal only stops the timer. It must not complete the result: a caller
  // that awaited `provider.future` after the last listener left (an autoDispose
  // provider read once) still gets the real location when it arrives.
  ref.onDispose(() {
    disposed = true;
    timer.cancel();
  });
  source.then(
    (value) {
      timer.cancel();
      if (!result.isCompleted) {
        result.complete(value);
      } else if (!disposed) {
        ref.invalidateSelf();
      }
    },
    onError: (Object error, StackTrace stack) {
      timer.cancel();
      if (!result.isCompleted) result.completeError(error, stack);
    },
  );
  return result.future;
}
