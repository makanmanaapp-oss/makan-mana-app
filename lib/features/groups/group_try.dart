import 'package:flutter/material.dart';

import '../../app/localization/app_localizations.dart';
import '../social/own/own_social_service.dart' show threadsProblemKey;

/// Jalankan [act] dan beritahu hasilnya: [done] (kunci teks) jika berjaya,
/// sebab sebenar jika gagal. Memulangkan sama ada ia berjaya.
Future<bool> tryForUser(BuildContext context, Future<void> Function() act,
    {String? done}) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void tell(String key) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(l.t(key))));
  try {
    await act();
  } catch (error) {
    final key = threadsProblemKey(error);
    // "Siaran ini sudah tiada" bukan jawapan untuk grup.
    tell(key == 'threadsPostGone' ? 'groupGone' : key);
    return false;
  }
  if (done != null) tell(done);
  return true;
}
