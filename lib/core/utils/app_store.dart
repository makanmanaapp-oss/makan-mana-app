import 'package:flutter/foundation.dart';

/// Kedai aplikasi telefon ini. App Store tidak membenarkan teks tentang kedai
/// lain, kod yang membuka ciri berbayar, atau diskaun yang tidak boleh
/// dibuktikan, jadi beberapa skrin bertanya di sini dahulu.
bool get isAppleStore => defaultTargetPlatform == TargetPlatform.iOS;

String get appStoreName => isAppleStore ? 'App Store' : 'Google Play';

/// Isi `{store}` dalam teks yang diterjemah.
String withStoreName(String text) => text.replaceAll('{store}', appStoreName);
