import 'dart:math' as math;

import '../../features/taste/taste_compat.dart';
import '../../models/user_profile.dart';
import '../own_data/own_data_place.dart' show MealTime;
import '../own_data/taste_shops.dart';
import 'taste_memory.dart';
import 'taste_tags.dart';

/// Apa yang orang ini beritahu dalam Profil Citarasa.
class TasteProfile {
  const TasteProfile({
    this.loves = const {},
    this.curious = const {},
    this.avoids = const {},
    this.flavours = const {},
    this.goals = const {},
    this.diets = const {},
    this.allergies = const {},
    this.spice = 'medium',
    this.halalRequired = true,
    this.halalPreferred = false,
    this.budgetMax = 30,
    this.distanceKm = 3,
    this.repeat = 'balanced_repeat_and_new',
    this.discovery = 'slightly_adventurous',
    this.balance = const {},
  });

  final Set<String> loves, curious, avoids, flavours, goals, diets, allergies;
  final String spice, repeat, discovery;
  final bool halalRequired, halalPreferred;
  final int budgetMax;
  final double distanceKm;
  final Map<String, String> balance;

  /// [moreAllergies] ialah senarai dalam konteks app. Kedua-duanya dikira:
  /// alahan yang hilang dari satu tempat tidak boleh diabaikan.
  factory TasteProfile.from(UserProfile p,
      {Iterable<String> moreAllergies = const [], double? distanceKm}) {
    final halal = p.halalPreferenceId ??
        canonicalHalalIdFromLegacyBool(p.halalPreference);
    Set<String> clean(Iterable<String> v) =>
        {for (final x in v) x.trim().toLowerCase()}..remove('');
    return TasteProfile(
      loves: clean(p.favoriteCuisines),
      curious: clean(p.exploreCuisineIds),
      avoids: clean(p.avoidedCuisineIds),
      flavours: clean(p.tastePreferenceIds),
      goals: clean([
        if (p.primaryFoodGoal != null) p.primaryFoodGoal!,
        ...p.secondaryFoodGoals,
      ]),
      diets: clean([canonicalDietId(p.dietType), ...p.dietaryPatternIds]),
      allergies: clean([
        ...p.allergies,
        ...moreAllergies,
        for (final e in p.allergyEntries) '${e['id'] ?? ''}',
      ])
        ..remove('no_known_allergy'),
      spice: p.spiceToleranceId ??
          canonicalSpiceIdFromLegacyInt(p.spicyPreference),
      halalRequired: halal == 'halal_required',
      halalPreferred: halal == 'halal_preferred',
      budgetMax: p.budgetMax,
      distanceKm: p.preferredDistanceKm ?? distanceKm ?? 3,
      repeat: p.repeatToleranceId ?? 'balanced_repeat_and_new',
      discovery: p.discoveryPreferenceId ?? 'slightly_adventurous',
      balance: p.mealBalancePreferences,
    );
  }

  Set<String> get blockedTags =>
      {for (final a in allergies) ...?kAllergyTags[a]};
}

/// Bila dan dalam mood apa cadangan ini diminta.
class TasteMoment {
  const TasteMoment(
      {required this.now, required this.mood, required this.radiusKm});
  final DateTime now;
  final String mood;
  final double radiusKm;

  /// Jam di Malaysia, walau apa pun zon masa telefon.
  int get hour => now.toUtc().add(const Duration(hours: 8)).hour;

  /// Waktu makan yang ada datanya; null pada petang dan waktu makan malam.
  MealTime? get meal => switch (hour) {
        >= 5 && < 11 => MealTime.breakfast,
        >= 11 && < 15 => MealTime.lunch,
        >= 22 || < 5 => MealTime.night,
        _ => null,
      };
}

/// Satu kedai dengan sebab ia dipilih. [score] 0.5 bermakna tiada apa-apa yang
/// menyokong atau menolaknya.
class TastePick {
  const TastePick(this.shop, this.score, this.reasons, this.cautions, this.open,
      {this.lastResort = false});
  final TasteShop shop;
  final double score;

  /// Kunci teks, yang paling kuat dahulu.
  final List<String> reasons;
  final List<String> cautions;
  final bool? open;

  /// Boleh jadi tidak halal: hanya keluar jika pilihan lain sudah habis.
  final bool lastResort;

  TastePick because(String reason) => TastePick(
      shop, score, {reason, ...reasons}.take(3).toList(), cautions, open,
      lastResort: lastResort);

  /// Peratus padanan. Setiap sebab tambahan memberi kesan yang makin kecil, jadi
  /// hampir 100 hanya jika hampir semuanya kena.
  int get match {
    final e = math.exp(3.2 * (score - 0.5));
    return (100 * e / (e + 1)).round().clamp(20, 98);
  }
}

/// Bagaimana setiap mood mengubah pilihan.
const Map<String, ({Set<String> more, Set<String> less, String reason})>
    kMoodTastes = {
  'moodLapar': (
    more: {'rice', 'heavy', 'mamak', 'fast_food'},
    less: {'snacks', 'drinks', 'dessert'},
    reason: 'reasonFilling'
  ),
  'moodJimat': (more: {'cheap'}, less: {'pricey'}, reason: 'tasteReasonCheap'),
  'moodPedas': (more: {'spicy'}, less: {'sweet'}, reason: 'reasonSpicy'),
  'moodCafe': (
    more: {'cafe', 'coffee', 'bakery', 'dessert'},
    less: {'heavy'},
    reason: 'reasonCafeVibe'
  ),
  'moodHujan': (more: {'soupy'}, less: {'dessert'}, reason: 'tasteReasonSoupy'),
  'moodSupper': (
    more: {'mamak', 'street_food', 'fast_food'},
    less: {'bakery'},
    reason: 'reasonSupper'
  ),
  'moodHealthy': (
    more: {'healthy_food', 'light', 'vegetarian'},
    less: {'fried', 'heavy', 'sweet'},
    reason: 'reasonHealthier'
  ),
};

/// Menyusun kedai ikut selera. Semua kiraan berlaku dalam telefon.
class TasteRanker {
  TasteRanker(this.profile, this.memory, this.moment, {math.Random? random})
      : _random = random ?? math.Random();

  final TasteProfile profile;
  final TasteMemory memory;
  final TasteMoment moment;
  final math.Random _random;
  final Map<String, double> _luck = {};

  /// Jenis makanan untuk dicari di sekitar, yang paling penting dahulu.
  static List<String> wanted(
          TasteProfile profile, TasteMemory memory, TasteMoment moment) =>
      <String>{
        for (final d in ['vegan', 'vegetarian'])
          if (profile.diets.contains(d)) d,
        ...profile.loves.where(kKindTags.contains).take(8),
        ...?kMoodTastes[moment.mood]?.more,
        ...memory.liked(moment.now, limit: 5),
        ...profile.curious.where(kKindTags.contains).take(4),
        for (final f in profile.flavours) ...?_flavourTags[f],
      }.take(TasteShopsRepository.maxWanted).toList();

  static const Map<String, Set<String>> _flavourTags = {
    'sweet': {'sweet'},
    'sour': {'sour'},
    'smoky': {'grilled'},
    'creamy': {'creamy'},
    'crispy': {'fried'},
    'soupy': {'soupy'},
    'grilled': {'grilled'},
    'fried': {'fried'},
    'fresh_light': {'light'},
    'rich_heavy': {'heavy'},
  };

  /// Kedai yang selamat dan boleh dicadangkan, tanpa mengira pernah dilihat.
  bool suits(TasteShop s) {
    final tags = s.tags, halal = s.place.halalStatus;
    if (s.place.businessStatus != 'active' || s.openAt(moment.now) == false) {
      return false;
    }
    if (tags.any(profile.blockedTags.contains)) return false;
    if (profile.halalRequired &&
        (halal == 'not_halal' ||
            (tags.contains('nonhalal') && halal == 'unknown'))) {
      return false;
    }
    final diets = profile.diets;
    if (diets.contains('vegan') && !tags.contains('vegan')) return false;
    if (diets.any(const {'vegetarian', 'plant_based'}.contains) &&
        !tags.contains('vegetarian')) {
      return false;
    }
    if (diets.contains('gluten_free') && tags.contains('has_gluten')) {
      return false;
    }
    if (diets.contains('dairy_free') && tags.contains('has_dairy')) {
      return false;
    }
    return !tags.any(profile.avoids.contains);
  }

  /// Masih dalam tempoh rehat, atau baru sahaja makan di situ.
  bool resting(TasteShop s) =>
      memory.restingUntil(s.id, moment.now) != null ||
      (profile.repeat != 'repeat_favourites' &&
          memory.ateAt(s.id, moment.now.subtract(const Duration(days: 3))));

  TastePick score(TasteShop s) {
    final tags = s.tags, now = moment.now;
    final kinds = tags.where(kKindTags.contains).toSet();
    final reasons = <(double, String)>[];
    var total = 0.5;
    void add(double v, [String? reason]) {
      total += v;
      if (reason != null && v > 0) reasons.add((v, reason));
    }

    // Kegemaran yang dipilih sendiri: paling berat.
    final careful = profile.discovery == 'familiar_only';
    if (kinds.any(profile.loves.contains)) {
      add(0.26, 'tasteReasonFavourite');
    } else if (kinds.any(profile.curious.contains)) {
      add(careful ? 0.08 : 0.16, 'tasteReasonCurious');
    } else if (kinds.any(_nearLoves.contains)) {
      add(0.14, 'tasteReasonAlike');
    } else if (profile.loves.isNotEmpty) {
      final bold =
          const {'adventurous', 'surprise_me'}.contains(profile.discovery) ||
              profile.goals.contains('discover_new');
      if (bold && kinds.isNotEmpty) {
        add(0.03, 'tasteReasonNew');
      } else {
        add(careful ? -0.16 : -0.07);
      }
    }

    if (profile.diets
        .any(const {'vegan', 'vegetarian', 'plant_based'}.contains)) {
      add(0.15, 'tasteReasonDiet'); // Yang tidak sesuai sudah ditapis.
    }

    // Dipelajari daripada leretan dan tempat makan sebenar.
    var known = 0.0, weights = 0.0, likesKind = false;
    for (final tag in tags.where(isTasteTag)) {
      final lean = memory.leaning(tag, now);
      if (lean == 0) continue;
      final w = kKindTags.contains(tag) ? 1.0 : 0.5;
      known += lean * w;
      weights += w;
      if (w == 1 && lean > 0.1) likesKind = true;
    }
    if (weights > 0) {
      add(0.4 * known / math.max(1.5, weights),
          likesKind ? 'tasteReasonLearned' : null);
    }
    if (memory.likedShop(s.id)) {
      add(
          switch (profile.repeat) {
            'repeat_favourites' => 0.14,
            'mostly_new' => -0.12,
            'avoid_recent_repeats' => -0.06,
            _ => 0.05,
          },
          'tasteReasonLikedShop');
    }

    // Mood sekarang.
    final mood = kMoodTastes[moment.mood];
    if (mood != null) {
      if (tags.any(mood.more.contains)) {
        add(0.17, mood.reason);
      } else if (tags.any(mood.less.contains)) {
        add(-0.15);
      } else {
        add(-0.05);
      }
    }

    // Pedas, rasa, matlamat, bajet dan imbangan makan.
    if (tags.contains('spicy')) {
      switch (profile.spice) {
        case 'none' || 'very_mild':
          add(-0.2);
        case 'mild':
          add(-0.08);
        case 'spicy' || 'very_spicy' || 'extreme':
          add(0.05, 'tasteReasonSpicyFan');
      }
    }
    final flavours = profile.flavours
        .where((f) => (_flavourTags[f] ?? const {}).any(tags.contains))
        .length;
    if (flavours > 0) add(0.05 * math.min(2, flavours), 'tasteReasonFlavour');
    _goals(tags, add);
    if (profile.budgetMax <= 15 && tags.contains('pricey')) add(-0.12);
    if (profile.budgetMax <= 15 && tags.contains('cheap')) {
      add(0.05, 'tasteReasonCheap');
    }
    final price = const {
      'budget': 8,
      'mid': 20,
      'premium': 45,
      'luxury': 90
    }[s.place.priceRange];
    if (price != null) {
      add(price <= profile.budgetMax ? 0.06 : -0.12, 'withinBudget');
    }

    // Waktu makan dan buka.
    final open = s.openAt(now);
    _timing(s, open, add);

    // Jarak.
    final km = s.meters / 1000, usual = profile.distanceKm.clamp(0.5, 50.0);
    final care = (1 + memory.stayClose) *
        (moment.mood == 'moodNearby'
            ? 2.2
            : profile.goals.contains('quick_convenient')
                ? 1.5
                : 1.0);
    if (km <= usual) {
      add(0.1 * care * (1 - km / usual), km <= 1 ? 'nearLocation' : null);
    } else {
      add(-0.2 * care * math.min(1, (km - usual) / usual));
    }

    // Kelainan: jangan jenis yang sama dengan semalam.
    final recent = memory.eatenSince(now.subtract(const Duration(days: 2)));
    final again = kinds.any(recent.contains);
    if (again) {
      add(switch (profile.repeat) {
        'repeat_favourites' => 0.02,
        'mostly_new' || 'avoid_recent_repeats' => -0.14,
        _ => -0.07,
      });
    }

    if (s.place.reviewed) add(0.05);
    // Kedai yang mengaku halal didahulukan bagi yang memerlukannya, tetapi
    // tetap diberitahu bahawa sijilnya belum disemak. Yang ada sijil dalam
    // direktori JAKIM lebih didahulukan, tanpa amaran itu.
    final claimed = tags.contains('halal_claimed');
    final listed = tags.contains('halal_jakim');
    final unsureHalal = tags.contains('halal_unsure') &&
        !claimed &&
        s.place.halalStatus == 'unknown';
    if (unsureHalal && profile.halalPreferred) add(-0.12);
    if (claimed && (profile.halalRequired || profile.halalPreferred)) {
      add(listed ? 0.1 : 0.06);
    }

    reasons.sort((a, b) => b.$1.compareTo(a.$1));
    return TastePick(
      s,
      total,
      {for (final (_, key) in reasons) key}.take(3).toList(),
      [
        if (profile.allergies.isNotEmpty) 'allergy_data_unknown',
        if ((profile.halalRequired || profile.halalPreferred) &&
            !listed &&
            !const {'verified_halal', 'muslim_owned'}
                .contains(s.place.halalStatus))
          claimed ? 'halal_claimed_only' : 'halal_status_unknown',
        if (km > usual) 'beyond_preferred_distance',
        if (again) 'similar_to_recent',
        if (open == null) 'hours_unverified',
      ],
      open,
      // Restoran Jepun yang memang digemari tidak ditolak ke belakang.
      lastResort: profile.halalRequired &&
          unsureHalal &&
          !tags.contains('nonhalal') &&
          !kinds.any(profile.loves.contains),
    );
  }

  late final Set<String> _nearLoves = {
    for (final k in profile.loves) ...?kRelatedKinds[k]
  };

  void _goals(Set<String> tags, void Function(double, [String?]) add) {
    bool has(Iterable<String> any) => any.any(tags.contains);
    final g = profile.goals;
    if (g.any(
        const {'eat_healthier', 'weight_loss', 'balanced_eating'}.contains)) {
      if (has(const ['healthy_food', 'light'])) add(0.08, 'reasonHealthier');
      if (has(const ['fried', 'heavy', 'sweet'])) add(-0.06);
    }
    if (g.contains('save_money')) {
      if (has(const ['cheap'])) add(0.07, 'tasteReasonCheap');
      if (has(const ['pricey'])) add(-0.1);
    }
    if (g.contains('family_friendly') && has(const ['group'])) add(0.05);
    const parts = {
      'treats_desserts': ['dessert', 'sweet'],
      'healthy_light_meals': ['light', 'healthy_food'],
      'rich_heavy_meals': ['heavy'],
    };
    parts.forEach((part, any) {
      if (!has(any)) return;
      switch (profile.balance[part]) {
        case 'rarely':
          add(-0.06);
        case 'often' || 'most_of_the_time':
          add(0.04);
      }
    });
  }

  /// Tag yang menunjukkan ada makanan berat, bukan minuman atau kudapan sahaja.
  static const _meals = {
    'rice', 'noodles', 'heavy', 'malay', 'mamak', 'indian', 'chinese', //
    'thai', 'indonesian', 'western', 'arab', 'seafood', 'fast_food', 'japanese',
    'korean', 'middle_eastern', 'vegetarian',
  };

  void _timing(TasteShop s, bool? open, void Function(double, [String?]) add) {
    final tags = s.tags, hour = moment.hour;
    if (open == true) {
      add(0.08, 'tasteReasonOpen');
      // Tutup dalam setengah jam: mungkin tak sempat sampai.
      if (s.openAt(moment.now.add(const Duration(minutes: 30))) == false) {
        add(-0.15);
      }
    } else if (s.suitsMeal) {
      add(0.08, 'tasteReasonMealTime');
    } else if (hour >= 22 || hour < 5) {
      add(-0.25); // Kebanyakan kedai sudah tutup.
    }
    final snack = !tags.any(_meals.contains) &&
        tags.any(const {'snacks', 'drinks', 'dessert', 'cafe'}.contains);
    if (snack) {
      final chosen = moment.mood == 'moodCafe';
      if (hour >= 15 && hour < 18) {
        add(0.06, 'tasteReasonTeaTime');
      } else if (!chosen && (hour >= 11 && hour < 15 || hour >= 18)) {
        add(-0.14);
      }
    } else if (hour >= 5 &&
        hour < 11 &&
        !s.suitsMeal &&
        tags.any(const {'grilled', 'group', 'japanese', 'korean', 'western'}
            .contains)) {
      add(-0.12);
    }
  }

  /// Sedikit nasib, tetap bagi setiap kedai sepanjang satu pusingan.
  double _chance(String id) => _luck.putIfAbsent(id, () {
        final wide = moment.mood == 'moodSurprise'
            ? 0.16
            : switch (profile.discovery) {
                'familiar_only' => 0.03,
                'adventurous' => 0.09,
                'surprise_me' => 0.14,
                _ => 0.05,
              };
        return (_random.nextDouble() * 2 - 1) * wide;
      });

  /// Kedai terbaik seterusnya selepas [before]. Null jika sudah habis.
  TastePick? next(Iterable<TasteShop> shops, List<TasteShop> before) {
    final used = {for (final s in before) s.id};
    final chains = {for (final s in before) _chain(s.place.name)};
    final last = before.reversed.take(4).toList();
    // Sesekali sesuatu di luar kegemaran, ikut keberanian orang itu.
    final every = switch (profile.discovery) {
      'familiar_only' => 0,
      'adventurous' => 3,
      'surprise_me' => 2,
      _ => 5,
    };
    final explore = every > 0 &&
        profile.loves.isNotEmpty &&
        before.length % every == every - 1;
    TastePick? best;
    var top = double.negativeInfinity;
    for (final s in shops) {
      if (used.contains(s.id) || !suits(s) || resting(s)) continue;
      final pick = score(s);
      var v = pick.score + _chance(s.id);
      if (pick.lastResort) v -= 10;
      if (explore && s.tags.any(kKindTags.contains) && !_familiar(s)) v += 0.35;
      if (chains.contains(_chain(s.place.name))) v -= 0.25;
      // Jangan tunjuk jenis yang sama berturut-turut.
      for (var i = 0; i < last.length; i++) {
        final same = s.tags
            .where((t) => kKindTags.contains(t) && last[i].tags.contains(t))
            .length;
        if (same > 0) v -= 0.09 / (i + 1);
      }
      if (v > top) {
        top = v;
        best = pick;
      }
    }
    if (explore && best != null && !_familiar(best.shop)) {
      return best.because('tasteReasonNew');
    }
    return best;
  }

  bool _familiar(TasteShop s) =>
      s.tags.any(profile.loves.contains) || s.tags.any(_nearLoves.contains);

  /// Dua perkataan pertama yang bermakna: "ZUS Coffee Setia Alam" -> "zus coffee".
  static String _chain(String name) {
    final words = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), '')
        .split(' ')
        .where((w) =>
            w.isNotEmpty &&
            !const {'restoran', 'kedai', 'warung', 'gerai', 'the', 'makan'}
                .contains(w));
    return words.take(2).join(' ');
  }
}
