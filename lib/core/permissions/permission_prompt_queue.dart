import 'dart:async';

/// Serialises the app's runtime-permission prompts.
///
/// Android shows ONE permission dialog at a time. A second request made while
/// a dialog is on screen is answered with an EMPTY result, and the geolocator
/// Android plugin (5.0.3, `PermissionManager.onRequestPermissionsResult`)
/// returns early on an empty result WITHOUT completing its callback. The Dart
/// future of `Geolocator.requestPermission()` then never completes.
///
/// Observed on SM-A055F (Step9R device run, defect D1): on first launch the
/// POST_NOTIFICATIONS prompt from `NotificationService.init` raced the location
/// prompt from `LocationService.getPosition`. The location dialog never showed,
/// the permission stayed un-asked, and Home's AI Pick spun for over 5 minutes.
///
/// Every runtime-permission prompt goes through [run], so the prompts appear
/// one after another. A prompt still unfinished after [maxWait] stops holding
/// the queue: one stuck prompt must not block every later prompt forever.
class PermissionPromptQueue {
  PermissionPromptQueue({this.maxWait = const Duration(seconds: 90)});

  /// The queue shared by every permission prompt in the app.
  static final PermissionPromptQueue instance = PermissionPromptQueue();

  /// How long a prompt waits for the one before it.
  final Duration maxWait;

  Future<void> _tail = Future<void>.value();

  /// Runs [prompt] after every earlier prompt has settled (or after [maxWait]).
  Future<T> run<T>(Future<T> Function() prompt) {
    final previous = _tail;
    final settled = Completer<void>();
    _tail = settled.future;
    void release() {
      if (!settled.isCompleted) settled.complete();
    }

    final result = _waitFor(previous).then((_) => prompt());
    result.then((_) => release(), onError: (Object _) => release());
    return result;
  }

  Future<void> _waitFor(Future<void> previous) {
    final ready = Completer<void>();
    final timer = Timer(maxWait, () {
      if (!ready.isCompleted) ready.complete();
    });
    previous.whenComplete(() {
      timer.cancel();
      if (!ready.isCompleted) ready.complete();
    });
    return ready.future;
  }
}
