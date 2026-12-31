part 'made_dishes.dart';
part 'more_dishes.dart';

/// Hidangan biasa di Malaysia dengan anggaran nutrisi purata, disemak dengan
/// senarai kalori KKM (lihat [kFoods] dalam foods.dart).
///
/// Senarai ini ditulis sendiri, bukan menu mana-mana kedai. [has] ialah bahan
/// yang BIASANYA ada (sengaja ditulis lebih daripada kurang) supaya alahan
/// boleh ditapis; ia bukan jaminan resipi sesebuah kedai.
class Dish {
  const Dish(
    this.id,
    this.names,
    this.calories,
    this.protein,
    this.carbs,
    this.fat, {
    required this.price,
    required this.slots,
    this.cuisines = const {},
    this.has = const {},
    this.balanced = true,
    String? main,
  }) : _main = main;

  final String id;

  /// ms, en, zh, ta.
  final List<String> names;
  final int calories, protein, carbs, fat, price;

  /// breakfast | lunch | tea | dinner | supper.
  final Set<String> slots;

  /// ID masakan kedai yang biasa menjualnya.
  final Set<String> cuisines;

  /// meat | red_meat | seafood | egg | fish | shellfish | dairy | nuts | gluten |
  /// soy | coconut | spicy | fried | sweet (gula ditambah) | salty (kuah atau
  /// sos yang masin).
  final Set<String> has;
  final bool balanced;

  final String? _main;

  /// Lauk atau bahan utama. Hidangan yang berkongsi lauk tidak dicadangkan
  /// serentak atau berturut-turut.
  String get main => _main ?? _mains[id] ?? id;

  /// Nama Melayu ialah nilai tetap yang disimpan dalam rekod.
  String get canonicalName => names.first;

  String nameFor(String languageCode) => names[
      const ['ms', 'en', 'zh', 'ta'].indexOf(languageCode).clamp(0, 3)];
}

/// Lauk utama bagi hidangan yang ditulis satu-satu, dengan ID bahagian yang
/// sama seperti dalam [kMadeDishes].
const _mains = {
  'ikan_bakar': 'ikan_bakar',
  'ikan_bakar_ulam': 'ikan_bakar',
  'nasi_kerabu_ikan': 'ikan_bakar',
  'nasi_asam_pedas': 'asam_pedas',
  'nasi_kari_ikan': 'kari_ikan',
  'tosai_ikan': 'kari_ikan',
  'nasi_singgang': 'ikan_singgang',
  'nasi_ikan_kukus': 'ikan_kukus',
  'ikan_tauhu': 'ikan_kukus',
  'ikan_kentang': 'ikan_lemon',
  'nasi_perang_salmon': 'salmon',
  'nasi_sambal_udang': 'sambal_udang',
  'nasi_perang_ayam': 'ayam_kukus',
  'ayam_panggang_salad': 'ayam_panggang',
  'ayam_kentang': 'ayam_panggang',
  'ayam_hummus': 'ayam_panggang',
  'mandi_separuh': 'ayam_panggang',
  'mandi_penuh': 'ayam_panggang',
  'nasi_ayam_tambah': 'ayam_panggang',
  'nasi_ayam_lemak': 'ayam_lemak',
  'capati_ayam': 'kari_ayam',
  'capati_tandoori': 'ayam_tandoori',
  'tandoori_salad': 'ayam_tandoori',
  'naan_tandoori': 'ayam_tandoori',
  'sate_timun': 'sate_ayam',
  'tomyam': 'tomyam_ayam',
  'tomyam_tanpa_nasi': 'tomyam_campur',
  'sup_ayam_bayam': 'sup_ayam',
  'nasi_daging_kunyit': 'daging_kunyit',
  'nasi_daging_brokoli': 'daging_lada',
  'nasi_sup_daging': 'sup_daging',
  'nasi_rendang': 'rendang',
  'stik_salad': 'stik',
  'nasi_kacang_kuda': 'kari_kacang_kuda',
  'mangkuk_kacang': 'kacang_kuda',
  'nasi_tempe_tauhu': 'tempe',
  'tauhu_avokado': 'tauhu_bakar',
  'telur_dadar_kobis': 'telur_dadar',
  'nasi_bayam_telur': 'telur_dua',
  'telur_avokado': 'telur_dua',
  'keledek_telur': 'telur_dua',
  'roti_telur_rebus': 'telur_dua',
  'salad_tuna': 'tuna',
  'bihun_sup_ayam': 'ayam_carik',
  'bubur_ikan': 'isi_ikan',
};

const _main = {'lunch', 'dinner'};
const _any = {'breakfast', 'lunch', 'dinner', 'supper'};
const _light = {'breakfast', 'tea', 'supper'};

const List<Dish> kDishes = [
  Dish('nasi_ayam', [
    'Nasi ayam tanpa kulit + telur',
    'Skinless chicken rice + egg',
    '去皮鸡饭 + 鸡蛋',
    'தோல் நீக்கிய சிக்கன் ரைஸ் + முட்டை',
  ], 620, 42, 72, 16,
      price: 10,
      slots: _main,
      cuisines: {'malay', 'chinese'},
      has: {'meat', 'egg', 'soy', 'gluten'}),
  Dish('ayam_bakar', [
    'Ayam bakar + nasi separuh + sayur',
    'Grilled chicken + half rice + vegetables',
    '烤鸡 + 半份饭 + 蔬菜',
    'கிரில் சிக்கன் + அரை சோறு + காய்கறி',
  ], 510, 45, 48, 15,
      price: 13,
      slots: _main,
      cuisines: {'malay', 'indonesian', 'western'},
      has: {'meat', 'soy', 'gluten', 'sweet'}),
  Dish('ikan_bakar', [
    'Ikan bakar + nasi + ulam',
    'Grilled fish + rice + herbs',
    '烤鱼 + 米饭 + 生菜叶',
    'கிரில் மீன் + சோறு + கீரை',
  ], 520, 40, 52, 14,
      price: 15,
      slots: _main,
      cuisines: {'malay', 'seafood'},
      has: {'seafood', 'fish', 'shellfish', 'spicy', 'soy', 'gluten'}),
  Dish('sup_ayam', [
    'Sup ayam + nasi separuh',
    'Chicken soup + half rice',
    '鸡汤 + 半份饭',
    'சிக்கன் சூப் + அரை சோறு',
  ], 400, 32, 45, 10,
      price: 9,
      slots: _any,
      cuisines: {'malay', 'thai'},
      has: {'meat', 'salty'}),
  Dish('nasi_campur', [
    'Nasi campur: ayam + 2 sayur',
    'Mixed rice: chicken + 2 vegetables',
    '杂饭：鸡肉 + 两样蔬菜',
    'நாசி சம்புர்: சிக்கன் + 2 காய்கறி',
  ], 650, 38, 78, 18,
      price: 10,
      slots: _main,
      cuisines: {'malay'},
      has: {'meat', 'coconut', 'spicy', 'shellfish', 'soy', 'gluten'}),
  Dish('tomyam', [
    'Tomyam ayam + nasi putih',
    'Chicken tom yam + white rice',
    '鸡肉冬炎汤 + 白饭',
    'சிக்கன் டாம்யம் + வெள்ளை சோறு',
  ], 530, 34, 62, 16,
      price: 11,
      slots: {'lunch', 'dinner', 'supper'},
      cuisines: {'thai'},
      has: {'meat', 'fish', 'shellfish', 'spicy', 'salty'}),
  Dish('chicken_chop', [
    'Chicken chop bakar + salad',
    'Grilled chicken chop + salad',
    '烤鸡扒 + 沙拉',
    'கிரில் சிக்கன் சாப் + சாலட்',
  ], 580, 44, 40, 24,
      price: 16,
      slots: _main,
      cuisines: {'western', 'american'},
      has: {'meat', 'dairy', 'gluten', 'egg'}),
  Dish('nasi_kandar', [
    'Nasi kandar ayam + sayur, kuah sikit',
    'Nasi kandar chicken + vegetables, less gravy',
    '扁担饭鸡肉 + 蔬菜，少酱汁',
    'நாசி கண்டார் சிக்கன் + காய்கறி, குறைந்த குழம்பு',
  ], 720, 36, 88, 22,
      price: 11,
      slots: _main,
      cuisines: {'mamak', 'indian_muslim', 'penang'},
      has: {'meat', 'coconut', 'spicy', 'fried', 'dairy', 'gluten', 'salty'},
      balanced: false),
  Dish('tosai', [
    'Tosai + dal, 2 keping',
    'Thosai + dhal, 2 pieces',
    '多赛 + 豆糊，2 片',
    'தோசை + பருப்பு, 2',
  ], 420, 14, 70, 9,
      price: 6,
      slots: {'breakfast', 'lunch', 'tea', 'dinner', 'supper'},
      cuisines: {'indian', 'mamak', 'indian_muslim'},
      has: {'coconut', 'spicy'}),
  Dish('mee_sup', [
    'Mi sup ayam',
    'Chicken noodle soup',
    '鸡丝汤面',
    'சிக்கன் நூடுல் சூப்',
  ], 420, 26, 52, 12,
      price: 8,
      slots: _any,
      cuisines: {'malay', 'chinese'},
      has: {'meat', 'gluten', 'soy', 'egg', 'salty'}),
  Dish('nasi_lemak', [
    'Nasi lemak biasa + telur',
    'Plain nasi lemak + egg',
    '椰浆饭 + 鸡蛋',
    'நாசி லெமாக் + முட்டை',
  ], 480, 15, 60, 20,
      price: 6,
      slots: {'breakfast', 'supper'},
      cuisines: {'malay', 'mamak'},
      has: {'egg', 'fish', 'shellfish', 'nuts', 'coconut', 'spicy', 'seafood', 'sweet'},
      balanced: false),
  Dish('mee_goreng', [
    'Mi goreng mamak',
    'Mamak fried noodles',
    '嘛嘛炒面',
    'மாமாக் மீ கோரேங்',
  ], 600, 20, 78, 23,
      price: 8,
      slots: {'lunch', 'dinner', 'supper'},
      cuisines: {'mamak', 'indian_muslim'},
      has: {'meat', 'egg', 'gluten', 'soy', 'spicy', 'fried', 'shellfish', 'sweet', 'salty'},
      balanced: false),
  Dish('roti_telur', [
    'Roti telur + dal',
    'Egg roti + dhal',
    '鸡蛋煎饼 + 豆糊',
    'முட்டை ரொட்டி + பருப்பு',
  ], 430, 14, 52, 18,
      price: 5,
      slots: {'breakfast', 'supper'},
      cuisines: {'mamak', 'indian_muslim', 'indian'},
      has: {'egg', 'gluten', 'dairy', 'fried', 'spicy'},
      balanced: false),
  Dish('kebab', [
    'Kebab ayam, lebih ayam kurang mayo',
    'Chicken kebab, extra chicken less mayo',
    '鸡肉卷饼，多肉少蛋黄酱',
    'சிக்கன் கெபாப், அதிக சிக்கன் குறைந்த மயோ',
  ], 450, 32, 44, 16,
      price: 12,
      slots: {'lunch', 'tea', 'dinner', 'supper'},
      cuisines: {'arab', 'middle_eastern', 'turkish', 'western'},
      has: {'meat', 'egg', 'gluten', 'dairy', 'spicy'}),
  Dish('salad_ayam', [
    'Salad ayam panggang',
    'Grilled chicken salad bowl',
    '烤鸡沙拉碗',
    'கிரில் சிக்கன் சாலட்',
  ], 420, 38, 24, 18,
      price: 18,
      slots: _main,
      cuisines: {'healthy_food', 'cafe', 'western'},
      has: {'meat', 'egg', 'dairy'}),
  Dish('nasi_goreng', [
    'Nasi goreng ayam, minta kurang minyak',
    'Chicken fried rice, ask for less oil',
    '鸡肉炒饭，少油',
    'சிக்கன் ஃப்ரைட் ரைஸ், குறைந்த எண்ணெய்',
  ], 640, 28, 78, 22,
      price: 9,
      slots: {'lunch', 'dinner', 'supper'},
      cuisines: {'malay', 'chinese', 'thai'},
      has: {'meat', 'egg', 'soy', 'gluten', 'fried', 'shellfish', 'salty'},
      balanced: false),
  Dish('rice_bowl', [
    'Mangkuk nasi ayam + telur',
    'Chicken rice bowl + egg',
    '鸡肉盖饭 + 鸡蛋',
    'சிக்கன் ரைஸ் பவுல் + முட்டை',
  ], 560, 40, 64, 16,
      price: 15,
      slots: _main,
      cuisines: {'korean', 'japanese', 'cafe'},
      has: {'meat', 'egg', 'soy', 'gluten', 'sweet'}),
  Dish('sushi', [
    'Set sushi + sup miso',
    'Sushi set + miso soup',
    '寿司套餐 + 味噌汤',
    'சூஷி செட் + மிசோ சூப்',
  ], 480, 24, 70, 10,
      price: 20,
      slots: _main,
      cuisines: {'japanese'},
      has: {'seafood', 'fish', 'shellfish', 'soy', 'gluten', 'egg', 'salty'}),
  Dish('kuetiau_sup', [
    'Kuetiau sup daging',
    'Beef kuey teow soup',
    '牛肉粿条汤',
    'மாட்டிறைச்சி குவே தியாவ் சூப்',
  ], 430, 28, 56, 10,
      price: 10,
      slots: _any,
      cuisines: {'malay', 'thai', 'chinese', 'vietnamese'},
      has: {'meat', 'soy', 'red_meat', 'gluten', 'salty'}),
  Dish('burger_ayam', [
    'Burger ayam panggang tanpa keju',
    'Grilled chicken burger, no cheese',
    '烤鸡汉堡，不加芝士',
    'கிரில் சிக்கன் பர்கர், சீஸ் இல்லாமல்',
  ], 430, 26, 42, 17,
      price: 12,
      slots: {'lunch', 'tea', 'dinner', 'supper'},
      cuisines: {'western', 'american', 'fast_food', 'street_food'},
      has: {'meat', 'egg', 'gluten', 'dairy', 'salty'},
      balanced: false),
  Dish('telur_roti', [
    'Telur separuh masak 2 biji + roti bakar',
    '2 soft-boiled eggs + toast',
    '两颗半熟蛋 + 烤面包',
    '2 அரைவேக முட்டை + டோஸ்ட்',
  ], 330, 17, 32, 14,
      price: 6,
      slots: {'breakfast', 'tea'},
      cuisines: {'cafe', 'chinese', 'malay'},
      has: {'egg', 'gluten', 'dairy', 'soy'}),
  Dish('oat_pisang', [
    'Oat + pisang',
    'Oatmeal + banana',
    '燕麦 + 香蕉',
    'ஓட்ஸ் + வாழைப்பழம்',
  ], 300, 10, 54, 6,
      price: 5,
      slots: _light,
      cuisines: {'cafe', 'healthy_food'},
      has: {'gluten'}),
  Dish('bubur_ayam', [
    'Bubur ayam',
    'Chicken porridge',
    '鸡肉粥',
    'சிக்கன் கஞ்சி',
  ], 270, 20, 36, 5,
      price: 7,
      slots: _light,
      cuisines: {'malay', 'chinese', 'indonesian', 'fast_food'},
      has: {'meat', 'soy', 'gluten', 'salty'}),
  Dish('capati', [
    'Capati + dal, 2 keping',
    'Chapati + dhal, 2 pieces',
    '印度薄饼 + 豆糊，2 片',
    'சப்பாத்தி + பருப்பு, 2',
  ], 460, 16, 74, 11,
      price: 6,
      slots: {'breakfast', 'lunch', 'dinner', 'supper'},
      cuisines: {'indian', 'mamak', 'indian_muslim'},
      has: {'gluten', 'spicy'}),
  Dish('idli', [
    'Idli + sambar, 3 biji',
    'Idli + sambar, 3 pieces',
    '蒸米糕 + 豆汤，3 个',
    'இட்லி + சாம்பார், 3',
  ], 360, 12, 66, 5,
      price: 6,
      slots: {'breakfast', 'tea', 'supper'},
      cuisines: {'indian'},
      has: {'spicy'}),
  Dish('tauhu_sayur', [
    'Nasi + tauhu + 2 sayur',
    'Rice + tofu + 2 vegetables',
    '米饭 + 豆腐 + 两样蔬菜',
    'சோறு + டோஃபு + 2 காய்கறி',
  ], 520, 22, 72, 15,
      price: 8,
      slots: _main,
      cuisines: {'malay', 'chinese', 'vegetarian'},
      has: {'soy', 'gluten'}),
  Dish('tempe_ulam', [
    'Nasi separuh + tempe + ulam',
    'Half rice + tempeh + herbs',
    '半份饭 + 天贝 + 生菜叶',
    'அரை சோறு + டெம்பே + கீரை',
  ], 450, 24, 52, 16,
      price: 8,
      slots: _main,
      cuisines: {'malay', 'indonesian'},
      has: {'soy'}),
  Dish('nasi_dal', [
    'Nasi + dal + sayur',
    'Rice + dhal + vegetables',
    '米饭 + 豆糊 + 蔬菜',
    'சோறு + பருப்பு + காய்கறி',
  ], 540, 19, 88, 11,
      price: 9,
      slots: _main,
      cuisines: {'indian', 'vegetarian', 'indian_muslim'},
      has: {'spicy'}),
  Dish('yong_tau_foo', [
    'Yong tau foo sup, lebih sayur dan tauhu',
    'Yong tau foo soup, more vegetables and tofu',
    '酿豆腐汤，多蔬菜和豆腐',
    'யோங் தாவ் ஃபூ சூப், அதிக காய்கறி மற்றும் டோஃபு',
  ], 380, 25, 34, 15,
      price: 10,
      slots: _main,
      cuisines: {'chinese', 'malay'},
      has: {'seafood', 'fish', 'shellfish', 'soy', 'gluten', 'egg', 'salty'}),
  Dish('telur_dadar', [
    'Nasi separuh + telur dadar + sayur',
    'Half rice + omelette + vegetables',
    '半份饭 + 煎蛋 + 蔬菜',
    'அரை சோறு + ஆம்லெட் + காய்கறி',
  ], 440, 19, 46, 19,
      price: 7,
      slots: _any,
      cuisines: {'malay', 'thai'},
      has: {'egg', 'soy', 'gluten'}),
  Dish('sup_sayur_tauhu', [
    'Sup sayur + tauhu',
    'Vegetable and tofu soup',
    '蔬菜豆腐汤',
    'காய்கறி டோஃபு சூப்',
  ], 210, 14, 16, 10,
      price: 8,
      slots: {'lunch', 'dinner', 'supper'},
      cuisines: {'chinese', 'thai', 'vegetarian', 'malay'},
      has: {'soy', 'gluten', 'salty'}),
  Dish('buah', [
    'Buah potong',
    'Cut fruit',
    '切水果',
    'வெட்டிய பழங்கள்',
  ], 110, 1, 27, 0,
      price: 4,
      slots: _light,
      cuisines: {'street_food', 'dessert'}),
  Dish('jagung', [
    'Jagung rebus',
    'Boiled corn',
    '水煮玉米',
    'வேகவைத்த சோளம்',
  ], 170, 5, 32, 2,
      price: 4,
      slots: {'tea', 'supper'},
      cuisines: {'street_food'}),
  ..._moreDishes,
];

/// Minuman biasa untuk log pantas. Minuman tidak dikira sebagai hidangan.
const List<({Dish drink, bool sugary})> kDrinks = [
  (
    drink: Dish('kopi_kosong', [
      'Kopi atau teh O kosong',
      'Black coffee or tea, no sugar',
      '黑咖啡或茶，无糖',
      'சர்க்கரை இல்லாத கருப்பு காபி அல்லது தேநீர்',
    ], 5, 0, 1, 0, price: 2, slots: {}),
    sugary: false,
  ),
  (
    drink: Dish('teh_tarik', [
      'Teh tarik atau teh ais',
      'Teh tarik or iced milk tea',
      '拉茶或冰奶茶',
      'தே தாரிக் அல்லது ஐஸ் பால் தேநீர்',
    ], 180, 4, 32, 4, price: 3, slots: {}),
    sugary: true,
  ),
  (
    drink: Dish('milo_ais', [
      'Minuman coklat malt ais',
      'Iced chocolate malt drink',
      '冰巧克力麦芽饮料',
      'ஐஸ் சாக்லேட் மால்ட் பானம்',
    ], 230, 5, 40, 6, price: 4, slots: {}),
    sugary: true,
  ),
  (
    drink: Dish('sirap', [
      'Air sirap atau jus manis',
      'Syrup drink or sweetened juice',
      '糖浆水或加糖果汁',
      'சிரப் பானம் அல்லது இனிப்பு ஜூஸ்',
    ], 140, 0, 35, 0, price: 3, slots: {}),
    sugary: true,
  ),
];

Dish? dishById(String? id) => _dishById[id];

/// Hidangan atau minuman daripada nama Melayu yang disimpan dalam rekod.
Dish? dishByName(String? name) => _dishByName[name];

final Map<String, Dish> _dishById = {for (final d in kAllDishes) d.id: d};
final Map<String, Dish> _dishByName = {
  for (final d in kDrinks) d.drink.canonicalName: d.drink,
  for (final d in kAllDishes) d.canonicalName: d,
};

/// Semua hidangan yang boleh dicadangkan: yang ditulis satu-satu ([kDishes])
/// dan yang disusun daripada bahagian pinggan ([kMadeDishes]).
final List<Dish> kAllDishes = [...kDishes, ...kMadeDishes];

/// Hidangan yang disusun daripada bahagian yang memang dimakan bersama. ID
/// ialah ID bahagiannya, jadi rekod lama sentiasa boleh dikenali semula.
final List<Dish> kMadeDishes = [for (final line in _pairings) ..._make(line)];

const _slotLetters = {
  'b': 'breakfast',
  'l': 'lunch',
  't': 'tea',
  'd': 'dinner',
  's': 'supper',
};

Set<String> _words(String text) => {
      for (final w in text.split(' '))
        if (w.isNotEmpty) w
    };

Iterable<Dish> _make(String line) sync* {
  final [letters, rest] = line.split(': ');
  final slots = {for (final c in letters.split('')) _slotLetters[c]!};
  var plates = <List<String>>[[]];
  for (final group in rest.split(' + ')) {
    plates = [
      for (final plate in plates)
        for (final id in group.split(' ')) [...plate, id]
    ];
  }
  for (final plate in plates) {
    final parts = [for (final id in plate) _parts[id]!];
    int sum(int Function(_Part p) of) => parts.fold(0, (s, p) => s + of(p));
    final kcal = (sum((p) => p.kcal) / 10).round() * 10;
    final protein = sum((p) => p.protein), fat = sum((p) => p.fat);
    var main = 0;
    for (var i = 1; i < parts.length; i++) {
      if (parts[i].protein > parts[main].protein) main = i;
    }
    yield Dish(
      plate.join('-'),
      [
        for (var i = 0; i < 4; i++)
          _capital(parts.map((p) => p.names[i]).join(' + '))
      ],
      kcal,
      protein,
      sum((p) => p.carbs),
      fat,
      price: sum((p) => p.price),
      slots: slots,
      cuisines: {for (final p in parts) ..._words(p.cuisines)},
      has: {for (final p in parts) ..._words(p.has)},
      // Sama seperti looksBalanced; buah dan ubi sahaja juga dikira ya.
      balanced: (kcal <= 750 &&
              protein * 4 >= kcal * 0.12 &&
              fat * 9 <= kcal * 0.38) ||
          (fat <= 1 && protein < 5),
      main: plate[main],
    );
  }
}

String _capital(String s) => s[0].toUpperCase() + s.substring(1);

/// Satu bahagian pinggan: nasi, lauk, sayur, buah dan sebagainya.
class _Part {
  const _Part(this.names, this.kcal, this.protein, this.carbs, this.fat,
      this.price, this.has, this.cuisines);

  final List<String> names;
  final int kcal, protein, carbs, fat, price;
  final String has, cuisines;
}
