import 'package:shared_preferences/shared_preferences.dart';

/// Simpanan tempatan ringkas (bahasa, status dev login, onboarding, profil offline).
class AppPrefs {
  AppPrefs(this._prefs);

  final SharedPreferences _prefs;

  static const _kLanguage = 'language';
  static const _kDevLoggedIn = 'devLoggedIn';
  static const _kOnboardingDone = 'onboardingDone';
  static const _kProfileJson = 'profileJson';
  static const _kSpinTheme = 'spinTheme';
  static const _kSpinShape = 'spinShape';

  String? get language => _prefs.getString(_kLanguage);
  Future<void> setLanguage(String code) => _prefs.setString(_kLanguage, code);

  bool get devLoggedIn => _prefs.getBool(_kDevLoggedIn) ?? false;
  Future<void> setDevLoggedIn(bool value) =>
      _prefs.setBool(_kDevLoggedIn, value);

  bool get onboardingDone => _prefs.getBool(_kOnboardingDone) ?? false;
  Future<void> setOnboardingDone(bool value) =>
      _prefs.setBool(_kOnboardingDone, value);

  String? get profileJson => _prefs.getString(_kProfileJson);
  Future<void> setProfileJson(String json) =>
      _prefs.setString(_kProfileJson, json);

  /// Bentuk spin pilihan pengguna; kosong bermaksud kejutan setiap kali.
  String get spinShape => _prefs.getString(_kSpinShape) ?? '';
  Future<void> setSpinShape(String value) =>
      _prefs.setString(_kSpinShape, value);

  /// Hidangan pelan makan yang dipilih, berasingan bagi setiap akaun.
  String? mealPlanFor(String uid) => _prefs.getString('mealPlan_$uid');
  Future<void> setMealPlanFor(String uid, String json) =>
      _prefs.setString('mealPlan_$uid', json);

  /// Pelan menu 90 hari, berasingan bagi setiap akaun dan sukan.
  String? sportPlanFor(String uid, String sport) =>
      _prefs.getString('sportPlan_${uid}_$sport');
  Future<void> setSportPlanFor(String uid, String sport, String json) =>
      _prefs.setString('sportPlan_${uid}_$sport', json);

  /// Leretan ke kanan yang belum masuk kiraan badge, bagi setiap akaun.
  int spinLikesFor(String uid) => _prefs.getInt('spinLikes_$uid') ?? 0;
  Future<void> setSpinLikesFor(String uid, int value) =>
      _prefs.setInt('spinLikes_$uid', value);

  /// Bila semua sumber badge terakhir dikira.
  DateTime? badgesCountedAt(String uid) =>
      switch (_prefs.getInt('badgesCounted_$uid')) {
        final ms? => DateTime.fromMillisecondsSinceEpoch(ms),
        null => null,
      };
  Future<void> setBadgesCountedAt(String uid, DateTime at) =>
      _prefs.setInt('badgesCounted_$uid', at.millisecondsSinceEpoch);

  String get spinTheme => _prefs.getString(_kSpinTheme) ?? 'magicPlate';
  Future<void> setSpinTheme(String value) =>
      _prefs.setString(_kSpinTheme, value);

  // SP10: Appearance (system | light | dark) — keutamaan PERANTI supaya
  // skrin pra-login pun ikut pilihan; dicermin ke users doc untuk sync.
  static const _kAppearance = 'appearance';

  // BRIGHT MODE spec: lalai = Bright; 'system'/'dark' hanya jika pengguna
  // pilih sendiri (pilihan tersimpan dihormati sepenuhnya).
  String get appearance => _prefs.getString(_kAppearance) ?? 'light';
  Future<void> setAppearance(String value) =>
      _prefs.setString(_kAppearance, value);

  // Fallback mod dev (tanpa Firebase): rekod makan & kiraan spin tempatan.
  static const _kMealsJson = 'devMealsJson';

  String? get mealsJson => _prefs.getString(_kMealsJson);
  Future<void> setMealsJson(String json) =>
      _prefs.setString(_kMealsJson, json);

  int devSpinUsedFor(String dateKey) =>
      _prefs.getInt('devSpinUsed_$dateKey') ?? 0;
  Future<void> setDevSpinUsedFor(String dateKey, int value) =>
      _prefs.setInt('devSpinUsed_$dateKey', value);

  /// Kiraan spin setiap akaun pada telefon ini. Hari lama dibuang.
  int spinUsedFor(String uid, String dateKey) =>
      _prefs.getInt('spinUsed_${uid}_$dateKey') ?? 0;
  Future<void> setSpinUsedFor(String uid, String dateKey, int value) async {
    for (final key in _prefs.getKeys().toList()) {
      if (key.startsWith('spinUsed_${uid}_') && !key.endsWith(dateKey)) {
        await _prefs.remove(key);
      }
    }
    await _prefs.setInt('spinUsed_${uid}_$dateKey', value);
  }

  /// Ingatan selera (TasteMemory) setiap akaun, dalam telefon sahaja.
  String? tasteMemoryFor(String uid) => _prefs.getString('tasteMemory_$uid');
  Future<void> setTasteMemoryFor(String uid, String? json) => json == null
      ? _prefs.remove('tasteMemory_$uid')
      : _prefs.setString('tasteMemory_$uid', json);

  // Check-in kedai (bukti dine-in untuk rating walk-in).
  Future<void> setCheckin(String placeId, DateTime time) =>
      _prefs.setString('checkin_$placeId', time.toIso8601String());

  DateTime? checkinTime(String placeId) {
    final raw = _prefs.getString('checkin_$placeId');
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }
}
