import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/providers/location_context_provider.dart';
import '../core/providers/makanmana_user_context_provider.dart';

/// SP7.2: bila akaun bertukar (log masuk/keluar), kosongkan state berskop
/// pengguna yang TIDAK berbentuk strim (StateNotifier/State). Provider strim
/// di-reset automatik melalui authRepositoryProvider. Config global
/// (bahasa/tema/l10n) TIDAK disentuh.
///
/// Dipanggil oleh pendengar `currentUidProvider` dalam [MakanManaApp]. Diasingkan
/// ke fungsi yang menerima [ProviderContainer] supaya tingkah lakunya boleh
/// diuji tanpa membina seluruh aplikasi.
void handleAccountSwitch(ProviderContainer container, String? prev, String next) {
  if (prev == next) return;
  final userCtx = container.read(makanManaUserContextProvider.notifier);
  userCtx.clear();
  // D1 — clear() membuang koordinat sesi (currentLat/currentLng/grid/negeri),
  // tetapi locationContextProvider masih memegang keputusan GPS LAMA dan tidak
  // akan memanggil updateLocation semula. Tanpa invalidasi ini, Home preview
  // selepas log masuk semula menghantar lat/lng null lalu pelayan jatuh ke KL,
  // dan cip Home/label Explore memaparkan "Sekitar KL (lokasi lalai)".
  // Invalidasi = GPS diselesaikan SEMULA untuk akaun baharu (berskop-UID).
  container.invalidate(locationContextProvider);
  if (next.isNotEmpty) userCtx.loadForUser(next);
  container.invalidate(currentSuggestionProvider);
  container.invalidate(suggestionActionControllerProvider);
  // PROMPT 12: luputkan Pro Trial kupon yang tamat (server-side,
  // fire-and-forget). Sandaran kepada scheduled expireCouponTrials.
  if (next.isNotEmpty) {
    container.read(couponServiceProvider).refreshPlanStatus();
  }
}
