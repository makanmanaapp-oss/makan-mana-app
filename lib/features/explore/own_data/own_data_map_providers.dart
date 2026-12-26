import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/own_data/own_data_place.dart';
import '../../../core/own_data/own_data_repository.dart';
import '../../../core/providers.dart';
import '../../../core/services/location_service.dart';
import 'own_data_map_controller.dart';
import 'own_data_map_view.dart';
import 'own_data_native_map.dart';

final ownDataSettingsProvider = Provider<OwnDataSettings>(
  (ref) => const OwnDataSettings.environment(),
);

/// Bukti log masuk semasa, dihantar hanya apabila pengguna mengisi sesuatu.
/// Null jika tetamu.
final ownDataIdTokenProvider = Provider<Future<String?> Function()>(
  (ref) => () async => ref.read(firebaseReadyProvider)
      ? FirebaseAuth.instance.currentUser?.getIdToken()
      : null,
);
final ownDataRepositoryProvider = Provider.autoDispose<OwnDataRepository>((
  ref,
) {
  final client = http.Client();
  ref.onDispose(client.close);
  return HttpOwnDataRepository(ref.watch(ownDataSettingsProvider), client);
});
final ownDataMapControllerProvider =
    StateNotifierProvider.autoDispose<OwnDataMapController, OwnDataMapState>((
  ref,
) {
  ref.watch(
    currentUidProvider,
  ); // Account changes recreate the complete session.
  return OwnDataMapController(ref.watch(ownDataRepositoryProvider));
});
final ownDataMapBuilderProvider = Provider<OwnDataMapBuilder>(
  (ref) => (context, view) => OwnDataNativeMap(view: view),
);
typedef OwnDataLocationReader = Future<({double latitude, double longitude})?>
    Function();
final ownDataLocationReaderProvider = Provider<OwnDataLocationReader>(
  (ref) => () async {
    final service = ref.read(locationServiceProvider);
    final p = await service.getPosition(uid: ref.read(currentUidProvider));
    if (p == null || service.lastSource != LocationSource.live) return null;
    return (latitude: p.latitude, longitude: p.longitude);
  },
);
