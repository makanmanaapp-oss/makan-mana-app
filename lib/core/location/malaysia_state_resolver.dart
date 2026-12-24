import 'package:flutter/foundation.dart';

import 'malaysia_state_boundaries.dart';
import 'malaysia_state_hero_voice.dart';

/// Batas yang boleh dimock supaya ujian tidak bergantung kepada GPS atau
/// geocoder rangkaian/peranti sebenar.
abstract class MalaysiaAdministrativeGeocoder {
  Future<MalaysiaAdministrativeArea?> reverse(
      double latitude, double longitude);
}

class MalaysiaAdministrativeArea {
  const MalaysiaAdministrativeArea({
    required this.country,
    required this.administrativeArea,
  });

  final String? country;
  final String? administrativeArea;
}

/// Mencari negeri pada peranti daripada sempadan domain awam. Tiada panggilan
/// rangkaian, jadi lokasi pengguna tidak dihantar kepada sesiapa.
class OfflineMalaysiaAdministrativeGeocoder
    implements MalaysiaAdministrativeGeocoder {
  const OfflineMalaysiaAdministrativeGeocoder();

  @override
  Future<MalaysiaAdministrativeArea?> reverse(
      double latitude, double longitude) async {
    for (final state in malaysiaStates) {
      if (state.rings.any((r) => _contains(r, latitude, longitude))) {
        return MalaysiaAdministrativeArea(
          country: 'MY',
          administrativeArea: state.name,
        );
      }
    }
    return null;
  }

  static bool _contains(List<double> ring, double lat, double lng) {
    var inside = false;
    for (var i = 0, j = ring.length - 2; i < ring.length; j = i, i += 2) {
      final x1 = ring[i], y1 = ring[i + 1], x2 = ring[j], y2 = ring[j + 1];
      if ((y1 > lat) != (y2 > lat) &&
          lng < (x2 - x1) * (lat - y1) / (y2 - y1) + x1) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// Resolver coarse-state bagi sesi semasa. Cache termasuk keputusan null/error
/// agar Home tidak mencuba geocode berulang untuk grid lokasi yang sama.
class MalaysiaStateResolver {
  MalaysiaStateResolver({required MalaysiaAdministrativeGeocoder geocoder})
      : _geocoder = geocoder;

  final MalaysiaAdministrativeGeocoder _geocoder;
  final Map<String, String?> _cache = {};

  // QA multi-state sahaja: dart-define ini dibaca dalam debug, tiada UI dan
  // kDebugMode memastikan release tidak boleh mengaktifkannya.
  static const _debugStateDefine =
      String.fromEnvironment('MM_DEBUG_MALAYSIA_STATE');

  /// Suntikan QA peranti sahaja. Dalam release nilainya sentiasa null.
  static String? get debugStateForQa =>
      kDebugMode ? MalaysiaStateHeroVoice.normalize(_debugStateDefine) : null;

  Future<String?> resolve(double latitude, double longitude) async {
    final key = _keyFor(latitude, longitude);
    if (_cache.containsKey(key)) return _cache[key];

    final debugState = debugStateForQa;
    if (debugState != null) {
      _cache[key] = debugState;
      return debugState;
    }

    String? resolved;
    try {
      final area = await _geocoder.reverse(latitude, longitude);
      if (_isMalaysia(area?.country)) {
        resolved = MalaysiaStateHeroVoice.normalize(area?.administrativeArea);
      }
    } catch (_) {
      // Safe fallback: coordinates remain usable; Hero stays language-only.
      resolved = null;
    }
    _cache[key] = resolved;
    if (kDebugMode) {
      debugPrint('MakanMana local Hero state: ${resolved ?? 'unavailable'}');
    }
    return resolved;
  }

  static String keyFor(double latitude, double longitude) =>
      _keyFor(latitude, longitude);

  static String _keyFor(double latitude, double longitude) =>
      '${latitude.toStringAsFixed(3)},${longitude.toStringAsFixed(3)}';

  static bool _isMalaysia(String? country) {
    final value = country?.trim().toLowerCase();
    return value == 'malaysia' || value == 'my';
  }
}
