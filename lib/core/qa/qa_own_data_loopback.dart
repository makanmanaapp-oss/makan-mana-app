/// QA-only USB route to the local own-data gateway — the decision half, kept
/// free of I/O so it can be tested directly.
///
/// WHY THIS EXISTS. The own-data map reads public PostgREST RPCs, and
/// `OwnDataSettings.configured` accepts only an HTTPS origin. The only isolated
/// own-data backend is the loopback Supabase stack on the workstation, which
/// speaks plain HTTP. There is no QA HTTPS endpoint, and production is out of
/// bounds. So the QA debug build on a phone could not reach any own-data backend.
///
/// THE RULE. Plain HTTP is accepted for exactly one origin,
/// `http://127.0.0.1:56321`, reached over `adb reverse`, and only when ALL hold:
///
///   * the build passed `--dart-define=MM_QA_OWN_DATA_LOOPBACK_HTTP=true`;
///   * it is the QA flavour, a debug build, on Android;
///   * the Firebase emulator gate (`demo-makanmana-qa`) has already passed;
///   * the port answered FROM THE PHONE (so the USB tunnel really exists).
///
/// Anything else keeps the HTTPS-only rule, and the publishable-key check
/// applies to the loopback origin too. Delivery builds never get here: the QA
/// bootstrap is the only caller, and `OwnDataSettings` also requires
/// `kDebugMode` for the HTTP branch.
library;

import 'package:flutter/foundation.dart';

import 'qa_isolation.dart';

/// The explicit test flag: `--dart-define=MM_QA_OWN_DATA_LOOPBACK_HTTP=true`.
const bool kQaOwnDataLoopbackHttpFlag =
    bool.fromEnvironment('MM_QA_OWN_DATA_LOOPBACK_HTTP');

/// The only host accepted: loopback ON THE PHONE, tunnelled by `adb reverse`.
const String kQaOwnDataLoopbackHost = '127.0.0.1';

/// The local own-data API gateway port: the `[api] port` of the isolated
/// Supabase test stack (`mmstep9r`), mapped with `adb reverse tcp:56321 tcp:56321`.
const int kQaOwnDataLoopbackPort = 56321;

/// Is [origin] exactly `http://127.0.0.1:56321` (explicit port, no path,
/// query, fragment or credentials)?
bool isQaOwnDataLoopbackOrigin(Uri origin) =>
    origin.scheme == 'http' &&
    origin.host == kQaOwnDataLoopbackHost &&
    origin.hasPort &&
    origin.port == kQaOwnDataLoopbackPort &&
    origin.userInfo.isEmpty &&
    (origin.path.isEmpty || origin.path == '/') &&
    !origin.hasQuery &&
    !origin.hasFragment;

/// The outcome: the origin may be used over HTTP, or the reason it may not.
@immutable
class QaOwnDataLoopbackDecision {
  const QaOwnDataLoopbackDecision._(this.origin, this.blockedReason);

  const QaOwnDataLoopbackDecision.allowed(Uri origin) : this._(origin, null);

  const QaOwnDataLoopbackDecision.blocked(String reason) : this._(null, reason);

  /// The accepted loopback origin. Null whenever [blockedReason] is set.
  final Uri? origin;

  /// Why HTTP stays off. Null only when it may be used.
  final String? blockedReason;

  bool get isAllowed => blockedReason == null;
}

/// Decide whether this build may read own-data over the USB loopback. Pure.
QaOwnDataLoopbackDecision decideQaOwnDataLoopback({
  required bool flagOn,
  required bool isDebugBuild,
  required String? flavor,
  required bool isAndroid,
  required bool isolationReady,
  required String origin,
}) {
  if (!flagOn) {
    return const QaOwnDataLoopbackDecision.blocked(
      'MM_QA_OWN_DATA_LOOPBACK_HTTP is off: own-data stays HTTPS-only.',
    );
  }
  if (flavor != kQaFlavorName) {
    return const QaOwnDataLoopbackDecision.blocked(
      'The own-data loopback route is for the QA flavour only.',
    );
  }
  if (!isDebugBuild) {
    return const QaOwnDataLoopbackDecision.blocked(
      'The own-data loopback route is for debug builds only.',
    );
  }
  if (!isAndroid) {
    return const QaOwnDataLoopbackDecision.blocked(
      'The own-data loopback route uses adb reverse and is Android-only.',
    );
  }
  if (!isolationReady) {
    return const QaOwnDataLoopbackDecision.blocked(
      'The Firebase emulator gate (demo-makanmana-qa) has not passed.',
    );
  }
  final uri = Uri.tryParse(origin);
  if (uri == null || !isQaOwnDataLoopbackOrigin(uri)) {
    return QaOwnDataLoopbackDecision.blocked(
      'MM_OWN_DATA_URL must be exactly '
      'http://$kQaOwnDataLoopbackHost:$kQaOwnDataLoopbackPort for the loopback '
      'route; got "$origin".',
    );
  }
  return QaOwnDataLoopbackDecision.allowed(uri);
}

/// Confirm the gateway port answers FROM THE PHONE before allowing the route.
/// A port open on the workstation says nothing about the USB tunnel.
Future<QaOwnDataLoopbackDecision> probeQaOwnDataLoopback({
  required QaOwnDataLoopbackDecision decision,
  required QaPortProbe probe,
}) async {
  if (!decision.isAllowed) return decision;
  var reachable = false;
  try {
    reachable = await probe(kQaOwnDataLoopbackHost, kQaOwnDataLoopbackPort);
  } catch (_) {
    reachable = false;
  }
  if (!reachable) {
    return const QaOwnDataLoopbackDecision.blocked(
      'The own-data gateway did not answer from the device on '
      '$kQaOwnDataLoopbackHost:$kQaOwnDataLoopbackPort. Map it with '
      '`adb reverse tcp:$kQaOwnDataLoopbackPort tcp:$kQaOwnDataLoopbackPort`.',
    );
  }
  return decision;
}
