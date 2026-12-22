import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ANDROID RELEASE PRIORITY — konfigurasi keluaran Android yang boleh diuji.
///
/// Sisi NATIF notifikasi hilang daripada cawangan keluaran walaupun ia
/// dihantar dalam binaan Play sedia ada: `MainActivity` ialah stub 5-baris,
/// tiada saluran dicipta, tiada ikon dulang monokrom, dan `MethodChannel`
/// yang dipanggil Dart tidak mempunyai pengendali. Ujian ini menguncinya.
void main() {
  String read(String p) => File(p).readAsStringSync();

  final manifest = read('android/app/src/main/AndroidManifest.xml');
  final qaManifest = read('android/app/src/qa/AndroidManifest.xml');
  final gradle = read('android/app/build.gradle.kts');
  final mainActivity = read(
      'android/app/src/main/kotlin/com/makanmana/makan_mana/MainActivity.kt');

  group('identiti aplikasi', () {
    test('applicationId produksi dan akhiran QA terkunci', () {
      expect(gradle.contains('applicationId = "com.makanmana.apps"'), isTrue);
      expect(gradle.contains('applicationIdSuffix = ".qa"'), isTrue);
    });

    test('QA menunjuk ke projek Firebase demo, bukan produksi', () {
      final qa = jsonDecode(read('android/app/src/qa/google-services.json'))
          as Map<String, dynamic>;
      final prod = jsonDecode(read('android/app/google-services.json'))
          as Map<String, dynamic>;
      final qaProject =
          (qa['project_info'] as Map)['project_id'] as String;
      final prodProject =
          (prod['project_info'] as Map)['project_id'] as String;
      expect(qaProject, 'demo-makanmana-qa');
      expect(prodProject, 'makanmana-c59f3');
      expect(qaProject, isNot(prodProject));
    });

    test('QA membuang FirebaseInitProvider dan auto-init yang menelefon pulang',
        () {
      expect(qaManifest.contains('FirebaseInitProvider'), isTrue);
      expect(qaManifest.contains('tools:node="remove"'), isTrue);
      expect(qaManifest.contains('firebase_messaging_auto_init_enabled'), isTrue);
      expect(qaManifest.contains('firebase_crashlytics_collection_enabled'),
          isTrue);
    });
  });

  group('penandatanganan keluaran gagal-tertutup', () {
    test('release TIDAK PERNAH jatuh ke kunci debug', () {
      expect(gradle.contains('signingConfigs.getByName("debug")'), isFalse);
      // Gate mesti menembak pada whenReady — bukan doFirst, yang terlalu lewat
      // (AAB sudah ditulis ke cakera sebelum gate menembak).
      expect(gradle.contains('gradle.taskGraph.whenReady'), isTrue);
      expect(gradle.contains('throw GradleException'), isTrue);
    });

    test('kelengkapan kunci disemak, bukan sekadar kewujudan fail', () {
      for (final k in ['keyAlias', 'keyPassword', 'storeFile', 'storePassword']) {
        expect(gradle.contains('"$k"'), isTrue, reason: '$k tidak disemak');
      }
      expect(gradle.contains('signingStoreMissing'), isTrue);
    });

    test('tiada rahsia dalam sumber yang dijejaki', () {
      expect(File('android/key.properties').existsSync(), isFalse,
          reason: 'key.properties tidak boleh wujud dalam checkout ini');
      expect(gradle.contains('keystoreProperties["keyPassword"] as String'),
          isTrue);
      // Sebab kegagalan hanya menamakan medan yang HILANG, bukan nilainya.
      expect(gradle.contains('missingSigningKeys.joinToString'), isTrue);
    });
  });

  group('notifikasi — sisi natif', () {
    test('MainActivity mencipta saluran FCM berjenama', () {
      expect(mainActivity.contains('NotificationChannel'), isTrue,
          reason: 'saluran tidak pernah dicipta; push Android O+ jatuh/digugurkan');
      expect(mainActivity.contains('"makanmana_activity"'), isTrue);
      expect(mainActivity.contains('"makanmana_important"'), isTrue);
    });

    test('MethodChannel yang dipanggil Dart mempunyai pengendali natif', () {
      const channel = 'makanmana/notif_settings';
      final dart =
          read('lib/features/notifications/notification_settings_provider.dart');
      expect(dart.contains("MethodChannel('$channel')"), isTrue);
      expect(mainActivity.contains('"$channel"'), isTrue,
          reason: 'Dart memanggil channel yang tiada pengendali natif');
      for (final method in ['openNotificationSettings', 'getTimezone']) {
        expect(dart.contains("'$method'"), isTrue);
        expect(mainActivity.contains('"$method"'), isTrue,
            reason: '$method tiada pengendali natif');
      }
    });

    test('manifest menetapkan saluran lalai dan ikon monokrom', () {
      expect(
          manifest.contains(
              'com.google.firebase.messaging.default_notification_channel_id'),
          isTrue);
      expect(manifest.contains('android:value="makanmana_activity"'), isTrue);
      expect(
          manifest
              .contains('com.google.firebase.messaging.default_notification_icon'),
          isTrue);
      expect(manifest.contains('@drawable/ic_stat_makanmana'), isTrue);
    });

    test('ikon dulang ialah siluet putih pada alfa telus', () {
      final icon =
          read('android/app/src/main/res/drawable/ic_stat_makanmana.xml');
      expect(icon.contains('<vector'), isTrue);
      expect(icon.contains('#FFFFFFFF'), isTrue,
          reason: 'ikon mesti putih; sistem mewarnakan topeng alfa');
      // Ikon berwarna menjadi segi empat putih pejal dalam bar status.
      expect(RegExp(r'fillColor="#(?!FFFFFFFF)').hasMatch(icon), isFalse);
    });

    test('saluran yang dirujuk manifest BENAR-BENAR dicipta', () {
      final referenced = RegExp(r'android:value="(makanmana_\w+)"')
          .allMatches(manifest)
          .map((m) => m.group(1)!)
          .toSet();
      expect(referenced, isNotEmpty);
      for (final channel in referenced) {
        expect(mainActivity.contains('"$channel"'), isTrue,
            reason: 'manifest merujuk saluran $channel yang tidak dicipta');
      }
    });
  });

  group('kebenaran', () {
    test('hanya kebenaran yang diperlukan diminta', () {
      final requested = RegExp(r'uses-permission android:name="([^"]+)"')
          .allMatches(manifest)
          .map((m) => m.group(1)!)
          .toSet();
      expect(requested, contains('android.permission.INTERNET'));
      expect(requested, contains('android.permission.ACCESS_FINE_LOCATION'));
      expect(requested, contains('android.permission.POST_NOTIFICATIONS'));
      // AD_ID dibuang secara eksplisit — pengiklanan tidak digunakan.
      expect(manifest.contains('com.google.android.gms.permission.AD_ID'), isTrue);
      expect(manifest.contains('tools:node="remove"'), isTrue);
      const forbidden = [
        'android.permission.READ_CONTACTS',
        'android.permission.RECORD_AUDIO',
        'android.permission.READ_SMS',
        'android.permission.ACCESS_BACKGROUND_LOCATION',
        'android.permission.QUERY_ALL_PACKAGES',
      ];
      for (final p in forbidden) {
        expect(requested.contains(p), isFalse, reason: '$p diminta');
      }
    });
  });
}
