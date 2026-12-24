import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/localization/app_localizations.dart';

/// Tempat yang hendak dituju. Koordinat digunakan bila ada; jika tidak, nama
/// dan alamat dicari oleh aplikasi peta pengguna sendiri.
class MapDestination {
  const MapDestination({
    required this.name,
    this.address = '',
    this.lat,
    this.lng,
  });

  final String name, address;
  final double? lat, lng;

  bool get hasPoint => lat != null && lng != null;
  String get query => '$name $address'.trim();
}

enum MapApp { waze, phoneMap }

/// Pautan keluar sahaja: tiada kunci API dan tiada data peta diambil.
Uri mapAppUri(MapApp app, MapDestination to,
    {required TargetPlatform platform}) {
  final q = Uri.encodeComponent(to.query), point = '${to.lat},${to.lng}';
  if (app == MapApp.waze) {
    return Uri.parse(to.hasPoint
        ? 'https://waze.com/ul?ll=$point&navigate=yes'
        : 'https://waze.com/ul?q=$q&navigate=yes');
  }
  if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
    return Uri.parse(to.hasPoint
        ? 'https://maps.apple.com/?ll=$point&q=${Uri.encodeComponent(to.name)}'
        : 'https://maps.apple.com/?q=$q');
  }
  return Uri.parse(to.hasPoint
      ? 'geo:$point?q=$point(${Uri.encodeComponent(to.name)})'
      : 'geo:0,0?q=$q');
}

/// Pautan peta OpenStreetMap untuk dikongsi, atau null tanpa koordinat.
String? shareMapLink(double? lat, double? lng) => lat == null || lng == null
    ? null
    : 'https://www.openstreetmap.org/?mlat=$lat&mlon=$lng#map=18/$lat/$lng';

/// Biar pengguna memilih aplikasi peta. true jika aplikasi benar-benar dibuka.
Future<bool> showNavigationSheet(
    BuildContext context, MapDestination to) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final app = await showModalBottomSheet<MapApp>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              '${l.t('navigateTo')} ${to.name}',
              textAlign: TextAlign.center,
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
          ),
          ListTile(
            key: const Key('navigate-waze'),
            leading: const Icon(Icons.navigation_rounded),
            title: const Text('Waze'),
            onTap: () => Navigator.of(sheet).pop(MapApp.waze),
          ),
          ListTile(
            key: const Key('navigate-phone-map'),
            leading: const Icon(Icons.map_outlined),
            title: Text(l.t('navigatePhoneMap')),
            onTap: () => Navigator.of(sheet).pop(MapApp.phoneMap),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (app == null) return false;
  try {
    final opened = await launchUrl(
      mapAppUri(app, to, platform: defaultTargetPlatform),
      mode: LaunchMode.externalApplication,
    );
    if (opened) return true;
  } catch (e) {
    debugPrint('MakanMana: buka peta gagal: ${e.runtimeType}');
  }
  messenger?.showSnackBar(SnackBar(content: Text(l.t('navigateFailed'))));
  return false;
}
