import 'dishes.dart';

part 'food_table.dart';

/// Kumpulan makanan, ikut susunan paparan.
enum FoodGroup {
  meal,
  rice,
  noodle,
  bread,
  main,
  veg,
  fast,
  snack,
  sweet,
  fruit,
  drink
}

/// Sukatan rumah. Labelnya diterjemah: `foodUnit_<nama>`.
enum FoodUnit {
  plate,
  bowl,
  pack,
  set,
  unit,
  pc,
  slice,
  chunk,
  scoop,
  stick,
  tbsp,
  cup,
  glass,
  can,
  bottle,
  serving
}

/// Satu makanan atau minuman biasa di Malaysia untuk kiraan kalori.
///
/// Nilai ialah anggaran kami untuk satu hidangan biasa, disemak dengan
/// "Senarai Kalori Bagi Makanan dan Minuman", Bahagian Pemakanan KKM (lihat
/// test/foods_test.dart). Ia bukan nilai resipi mana-mana kedai.
class Food {
  const Food(this.id, this.group, this.names, this.count, this.unit, this.grams,
      this.calories, this.protein, this.carbs, this.fat,
      {this.swap, this.dish});

  final String id;
  final FoodGroup group;

  /// ms, en, zh, ta.
  final List<String> names;

  /// Banyaknya [unit] dalam satu hidangan, contohnya 5 cucuk.
  final int count;
  final FoodUnit unit;

  /// Anggaran berat (g) atau isi padu (ml); 0 = tidak ditetapkan.
  final int grams;
  final int calories, protein, carbs, fat;

  /// ID makanan serupa yang lebih ringan.
  final String? swap;

  /// Hidangan lengkap asal, jika makanan ini ialah hidangan.
  final Dish? dish;

  bool get isDrink => group == FoodGroup.drink;

  /// Minuman dengan kira-kira 4 sudu teh gula atau lebih.
  bool get sugary => isDrink && carbs >= 20;

  /// Nama Melayu ialah nilai tetap yang disimpan dalam rekod.
  String get canonicalName => names.first;

  String nameFor(String languageCode) =>
      names[const ['ms', 'en', 'zh', 'ta'].indexOf(languageCode).clamp(0, 3)];
}

/// Pilihan lebih ringan untuk hidangan lengkap dalam [kDishes].
const _dishSwaps = {
  'nasi_kandar': 'nasi_ayam',
  'nasi_lemak': 'telur_roti',
  'mee_goreng': 'mee_sup',
  'nasi_goreng': 'sup_ayam',
  'roti_telur': 'tosai_satu',
  'burger_ayam': 'sandwic_tuna',
};

Food _fromDish(Dish d) => Food(d.id, FoodGroup.meal, d.names, 1,
    FoodUnit.serving, 0, d.calories, d.protein, d.carbs, d.fat,
    swap: _dishSwaps[d.id], dish: d);

Food _fromDrink(Dish d, [String? swap]) => Food(d.id, FoodGroup.drink, d.names,
    1, FoodUnit.glass, 250, d.calories, d.protein, d.carbs, d.fat,
    swap: swap);

/// Semua makanan yang boleh dicari dan direkod.
final List<Food> kFoods = [
  for (final d in kDishes) _fromDish(d),
  ..._kFoodTable,
  for (final d in kDrinks)
    if (!d.sugary) _fromDrink(d.drink),
];

/// Minuman gabungan daripada versi lama: tidak ditawarkan lagi, tetapi rekod
/// lama masih perlu nama dan pilihan ringannya.
final List<Food> _oldDrinks = [
  for (final d in kDrinks)
    if (d.sugary)
      _fromDrink(
          d.drink,
          const {
            'teh_tarik': 'teh_tarik_kurang_manis',
            'milo_ais': 'milo_kosong',
            'sirap': 'air_kelapa',
          }[d.drink.id]),
];

final Map<String, Food> _byId = {
  for (final f in [..._oldDrinks, ...kFoods]) f.id: f
};
final Map<String, Food> _byName = {
  for (final f in [..._oldDrinks, ...kFoods]) f.canonicalName.toLowerCase(): f
};

/// Hidangan dalam [kMadeDishes] tidak disenaraikan dalam carian (pengguna boleh
/// menyusun pinggannya sendiri), tetapi rekodnya mesti boleh dikenali.
Food? foodById(String? id) => _byId[id] ?? _made(dishById(id));

/// Makanan daripada nama Melayu yang disimpan dalam rekod. Huruf besar kecil
/// diabaikan: imbasan dan taipan sendiri menulisnya berbeza-beza.
Food? foodByName(String? name) {
  final key = name?.trim().toLowerCase();
  return _byName[key] ?? _madeByName[key];
}

final Map<String, Food> _madeFoods = {};
Food? _made(Dish? d) =>
    d == null ? null : _madeFoods.putIfAbsent(d.id, () => _fromDish(d));
final Map<String, Food> _madeByName = {
  for (final d in kMadeDishes) d.canonicalName.toLowerCase(): _made(d)!
};

/// Ejaan lain yang biasa ditaip orang.
const _spellings = [
  ('kway teow', 'kuetiau'),
  ('kuey teow', 'kuetiau'),
  ('koay teow', 'kuetiau'),
  ('kuew teow', 'kuetiau'),
  ('kuih teow', 'kuetiau'),
  ('kwetiau', 'kuetiau'),
  ('kwetiaw', 'kuetiau'),
  ('kuetiaw', 'kuetiau'),
  ('mee hoon', 'bihun'),
  ('meehoon', 'bihun'),
  ('mihun', 'bihun'),
  ('beehoon', 'bihun'),
  ('bee hoon', 'bihun'),
  ('biryani', 'briyani'),
  ('beriani', 'briyani'),
  ('chapati', 'capati'),
  ('chappati', 'capati'),
  ('thosai', 'tosai'),
  ('dosai', 'tosai'),
  ('dosa', 'tosai'),
  ('prata', 'roti canai'),
  ('tom yam', 'tomyam'),
  ('tomyum', 'tomyam'),
  ('fried chicken', 'ayam goreng'),
  ('nescafe', 'kopi'),
  ('coffee', 'kopi'),
  ('mee', 'mi'),
];

/// Kata carian tambahan untuk makanan yang orang panggil dengan nama lain.
const _aliases = {
  'burger_ramly': 'ramly burger tepi jalan',
  'burger_ramly_special': 'ramly burger tepi jalan',
  'minuman_bergas': 'coke cola pepsi sprite soda carbonated',
  'bergas_tanpa_gula': 'coke zero diet cola pepsi soda',
  'minuman_isotonik': '100plus sport',
  'minuman_tenaga': 'red bull',
  'minuman_kultur': 'yakult vitagen',
  'teh_boba': 'bubble tea tealive milk tea',
  'latte': 'zus kopi susu',
  'latte_gula': 'gula aren palm sugar kopi',
  'ice_blended': 'frappe frappuccino mocha',
  'kopi_kosong': 'americano long black espresso teh cina hijau green tea',
  'ayam_goreng_segera': 'kfc mcd',
  'burger_ayam_segera': 'mcd kfc zinger mcchicken',
  'burger_keju': 'mcd cheese',
  'burger_double': 'mcd cheese',
  'kentang_goreng': 'french fries mcd kfc',
  'nugget_ayam': 'mcd',
  'abc': 'ais kacang batu campur',
  'dada_ayam': 'chicken breast rebus kukus',
  'mi_segera': 'maggi instant',
  'nasi_putih': 'white rice',
  'sup_ayam_kosong': 'sup',
  'sup_tulang': 'gearbox',
  'milo_ais_satu': 'dinosaur coklat malt',
  'oat_kosong': 'quaker oats bubur gandum',
  'onde_onde': 'buah melaka',
  'jus_oren': 'orange juice fresh',
};

/// Teks dalam bentuk yang mudah dipadankan: huruf kecil dan satu ejaan.
String foodSearchKey(String text) {
  var s =
      ' ${text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')} ';
  for (final (from, to) in _spellings) {
    s = s.replaceAll(' $from ', ' $to ');
  }
  return s.trim();
}

final Map<String, String> _searchText = {
  for (final f in kFoods)
    f.id: ' ${[
      for (final n in f.names) foodSearchKey(n),
      foodSearchKey(_aliases[f.id] ?? ''),
    ].join(' ')}'
};

/// Cari makanan: setiap perkataan mesti ada, dan nama yang BERMULA dengan
/// carian didahulukan.
List<Food> searchFoods(String query, {Iterable<Food>? within}) {
  final key = foodSearchKey(query);
  final all = within ?? kFoods;
  if (key.isEmpty) return all.toList();
  final words = key.split(' ');
  final hits = <(int, int, Food)>[];
  var i = 0;
  for (final f in all) {
    i++;
    final text = _searchText[f.id] ?? '';
    if (!words.every(text.contains)) continue;
    final starts = f.names.any((n) => foodSearchKey(n).startsWith(key));
    final whole = words.every((w) => text.contains(' $w'));
    hits.add((starts ? 0 : (whole ? 1 : 2), i, f));
  }
  hits.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final h in hits) h.$3];
}

/// Satu makanan dalam pinggan: makanan yang sama dengan bahagian tertentu.
class Portion {
  const Portion(this.food, [this.amount = 1]);

  final Food food;

  /// 1 = satu hidangan biasa.
  final double amount;

  int _of(int v) => (v * amount).round();
  int get calories => _of(food.calories);
  int get protein => _of(food.protein);
  int get carbs => _of(food.carbs);
  int get fat => _of(food.fat);

  Map<String, dynamic> toMap() => {
        'id': food.id,
        'name': food.canonicalName,
        'n': amount,
        'kcal': calories,
        'p': protein,
        'c': carbs,
        'f': fat,
      };
}

/// Jumlah satu pinggan.
({int calories, int protein, int carbs, int fat}) plateTotals(
    Iterable<Portion> items) {
  var cal = 0, p = 0, c = 0, f = 0;
  for (final i in items) {
    cal += i.calories;
    p += i.protein;
    c += i.carbs;
    f += i.fat;
  }
  return (calories: cal, protein: p, carbs: c, fat: f);
}

/// Pinggan ini seimbang atau tidak. Buah dan sayur sahaja sentiasa ya.
bool plateBalanced(List<Portion> items) {
  if (items.isEmpty) return false;
  if (items.every((i) =>
      i.food.group == FoodGroup.fruit || i.food.group == FoodGroup.veg)) {
    return true;
  }
  final only = items.length == 1 && items.first.amount <= 1.25
      ? items.first.food.dish
      : null;
  if (only != null) return only.balanced;
  final t = plateTotals(items);
  return looksBalanced(calories: t.calories, protein: t.protein, fat: t.fat) ??
      false;
}

/// Hidangan nampak seimbang berdasarkan nombor yang diisi; null jika nombor
/// tidak cukup untuk menilai.
bool? looksBalanced({required int calories, int protein = 0, int fat = 0}) {
  if (calories <= 0 || (protein == 0 && fat == 0)) return null;
  return calories <= 750 &&
      protein * 4 >= calories * 0.12 &&
      fat * 9 <= calories * 0.38;
}
