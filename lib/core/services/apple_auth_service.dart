import 'package:firebase_auth/firebase_auth.dart';

import '../utils/app_store.dart';

/// Native iOS provider: Firebase handles the nonce and Apple authorization.
/// No web Service ID or invented client ID is required for this native flow.
class AppleAuthService {
  static Future<UserCredential> signIn() {
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    return FirebaseAuth.instance.signInWithProvider(provider);
  }

  /// Putuskan "Log masuk dengan Apple" apabila akaun diminta dipadam
  /// (syarat App Store). Apple meminta pengguna mengesahkan sekali lagi.
  /// Permintaan padam sudah direkod sebelum ini, jadi kegagalan atau
  /// pembatalan di sini tidak menghalangnya.
  static Future<void> revoke(User? user) async {
    if (!isAppleStore ||
        user == null ||
        !user.providerData.any((p) => p.providerId == 'apple.com')) {
      return;
    }
    try {
      final again = await user.reauthenticateWithProvider(AppleAuthProvider());
      final code = again.additionalUserInfo?.authorizationCode;
      if (code != null) {
        await FirebaseAuth.instance.revokeTokenWithAuthorizationCode(code);
      }
    } catch (_) {
      // Pemilik memutuskannya semasa memproses permintaan padam.
    }
  }
}
