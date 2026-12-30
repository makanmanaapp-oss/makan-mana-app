/// Gambar hiasan ikut jenis kedai, dipakai apabila kedai tiada gambar sendiri.
///
/// Ini BUKAN gambar kedai itu. `PlaceImage` melabelkannya "Gambar hiasan" pada
/// gambar yang cukup besar, dan Explore menerangkannya di atas senarai.
/// Semua gambar tanpa babi, arak, orang, tulisan dan jenama.
enum ShopPicture {
  melayu,
  restoran,
  kafe,
  kopi,
  thai,
  cina,
  mamak,
  mi,
  ayam,
  segera,
  sarapan,
  bakeri,
  gerai,
  india,
  laut,
  jepun,
  manis,
  minuman,
  barat,
  arab;

  String get asset => 'assets/images/shop_types/$name.webp';

  /// Jenis yang jelas menentukan gambar terus. Jenis yang luas seperti
  /// "Restoran" dilihat pada nama kedai dahulu.
  static ShopPicture of(String name, [String? category]) {
    final kind = (category ?? '').trim().toLowerCase();
    final text = name.toLowerCase();
    // Kedai tanpa daging tidak pernah ditunjukkan dengan gambar daging.
    if (_meatless.hasMatch(kind) || _meatless.hasMatch(text)) return restoran;
    if (_specific[kind] case final exact?) return exact;
    for (final (pattern, picture) in _byName) {
      if (pattern.hasMatch(text)) return picture;
    }
    if (_broad[kind] case final usual?) return usual;
    // Jenis daripada sumber lain, contohnya "Japanese Restaurant".
    for (final (pattern, picture) in _byName) {
      if (pattern.hasMatch(kind)) return picture;
    }
    return restoran;
  }

  static final _meatless =
      RegExp(r'vegetarian|\bvegan\b|\bveggie\b|makanan sihat|\bsalad|素');

  static const _specific = <String, ShopPicture>{
    'kafe': kafe,
    'cafe': kafe,
    'kopi': kopi,
    'coffee': kopi,
    'thai': thai,
    'cina': cina,
    'chinese': cina,
    'dim sum': cina,
    'taiwan': cina,
    'mamak': mamak,
    'mi': mi,
    'sup': mi,
    'vietnam': mi,
    'ayam': ayam,
    'indonesia': ayam,
    'indonesian': ayam,
    'burger': segera,
    'makanan segera': segera,
    'fast_food': segera,
    'kopitiam': sarapan,
    'bakeri': bakeri,
    'donat': bakeri,
    'sandwic': bakeri,
    'pasar malam': gerai,
    'pasar pagi': gerai,
    'pasar tani': gerai,
    'pasar awam': gerai,
    'lok-lok': gerai,
    'bakar-bakar': gerai,
    'india': india,
    'indian': india,
    'pakistan': india,
    'makanan laut': laut,
    'seafood': laut,
    'jepun': jepun,
    'japanese': jepun,
    'korea': jepun,
    'korean': jepun,
    'pencuci mulut': manis,
    'dessert': manis,
    'aiskrim': manis,
    'teh susu': minuman,
    'teh': minuman,
    'jus': minuman,
    'barat': barat,
    'western': barat,
    'pizza': barat,
    'itali': barat,
    'stik': barat,
    'mexico': barat,
    'arab': arab,
    'turki': arab,
    'kebab': arab,
  };

  static const _broad = <String, ShopPicture>{
    'masakan malaysia': melayu,
    'melayu': melayu,
    'malay': melayu,
    'malaysian': melayu,
    'sarapan': sarapan,
    'breakfast': sarapan,
    'gerai': gerai,
    'kedai serbaneka': minuman,
  };

  /// Yang pertama sepadan menang, jadi susunannya penting.
  static final _byName = <(RegExp, ShopPicture)>[
    (RegExp(r'\bmamak|nasi kandar|roti canai|teh tarik'), mamak),
    (RegExp(r'tom ?yam|tom ?yum|\bthai|\bsiam'), thai),
    (RegExp(r'\barab|shawa?rma|\bkebab|\bkabab|\bmandy\b|\bturkish'), arab),
    (
      RegExp(
        r'banana leaf|daun pisang|\bbri?ya?ni|\bberiani|tandoori|\bth?osai|\bindian?\b',
      ),
      india
    ),
    (
      RegExp(
        r'sushi|\bramen|takoyaki|\bjapan|\bkorea|bibimbap|\budon\b|izakaya|donburi',
      ),
      jepun
    ),
    (RegExp(r'burger|mcdonald|\ba&w\b|marrybrown|fast food'), segera),
    (
      RegExp(
        r'\bpizz|western|\bsteak|\bpasta|spag|\bchop\b|\bitalian|\bamerican',
      ),
      barat
    ),
    (RegExp(r'\bsatay|\bsate\b|lok.?lok|\bbbq\b|\bgrill|\bpasar\b'), gerai),
    (RegExp(r'seafood|ikan bakar|makanan laut|\bketam\b|海[鲜鮮]'), laut),
    (
      RegExp(r'nasi lemak|kopitiam|\bkaya\b|roti bakar|lontong|sarapan'),
      sarapan
    ),
    (
      RegExp(
        r'\bayam|\bchicken|\bkfc\b|\bpenyet|\bgepuk|\bindonesia|nasi padang',
      ),
      ayam
    ),
    (
      RegExp(
        r'\bmee\b|\bmie\b|\bmi (?:kari|goreng|celup|rebus|bandung)|laksa|noodle|bakso|\bpan ?mee|wan ?tan|k[uw]e?[iy] ?t[ei][ao]|\bbihun|\bmihun|\bsoto\b|\bsup\b|[面麵粉]',
      ),
      mi
    ),
    (
      RegExp(
        r'cendol|ice ?cream|ais ?krim|gelato|dessert|ais kacang|\babc\b|llaollao',
      ),
      manis
    ),
    (
      RegExp(
        r'bakery|bakeri|\bcakes?\b|\bkek\b|do(?:ugh)?nut|\bdonat|pastry|patisserie|croissant',
      ),
      bakeri
    ),
    (
      RegExp(
        r'\bboba\b|bubble tea|milk tea|teh susu|tealive|chatime|\bjuice|\bjus\b|air balang|\bkelapa|air tebu',
      ),
      minuman
    ),
    (RegExp(r'dim ?sum|steam ?boat|hot ?pot|claypot|[茶飯饭餐酒粥]'), cina),
    (RegExp(r'coffee|\bkopi|espresso|\broaster'), kopi),
    (
      RegExp(r'nasi campur|masakan (?:kampung|melayu|panas)|asam pedas|nasi '
          r'(?:dagang|kerabu|ulam|berlauk|kukus)|\bwar[uo]ng|\blauk'),
      melayu
    ),
    (RegExp(r'\bcaf[eé]|\bkafe|\bbistro|secret recipe'), kafe),
    (RegExp(r'food truck|\bgerai|\bstall\b'), gerai),
  ];
}
