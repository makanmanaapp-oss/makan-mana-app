// Compile-only fallback for credential-free CI from the recovery snapshot.
// Copy to lib/firebase_options.dart only for analyze/unit tests. Never release.
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform =>
      throw StateError('CI test fixture: Firebase initialization is disabled');
}
