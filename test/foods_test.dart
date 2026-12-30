import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/features/coach/dishes.dart';
import 'package:makan_mana/features/coach/foods.dart';

/// (gram atau ml, kcal) daripada "Senarai Kalori Bagi Makanan dan Minuman",
/// Bahagian Pemakanan, Kementerian Kesihatan Malaysia:
/// https://hq.moh.gov.my/nutrition/wp-content/uploads/2023/12/BeSS_Bank-Calorie-Bahagian-Pemakanan-1.pdf
///
/// Saiz hidangan kami berbeza daripada saiz mereka, jadi yang dibandingkan
/// ialah kalori bagi setiap 100 g.
const kkm = <String, (int, int)>{
  'nasi_putih': (76, 100),
  'nasi_lemak_bungkus': (230, 389),
  'nasi_ayam_kulit': (325, 549),
  'nasi_goreng_biasa': (200, 386),
  'nasi_goreng_kampung': (160, 210),
  'nasi_goreng_pattaya': (320, 580),
  'nasi_goreng_usa': (414, 663),
  'nasi_goreng_ikan_masin': (180, 291),
  'nasi_goreng_ayam_goreng': (320, 926),
  'nasi_dagang': (250, 510),
  'nasi_briyani': (245, 450),
  'nasi_tomato': (200, 320),
  'nasi_minyak': (245, 435),
  'nasi_claypot': (500, 734),
  'sushi_gulung': (35, 55),
  'lemang': (30, 100),
  'pulut_kuning': (50, 120),
  'bubur_nasi': (500, 190),
  'bubur_lambuk': (332, 202),
  'mi_goreng': (170, 280),
  'bihun_goreng': (170, 295),
  'kuetiau_goreng': (170, 320),
  'maggi_goreng': (170, 383),
  'mi_segera': (552, 398),
  'mi_kari': (410, 530),
  'mi_rebus': (400, 600),
  'mi_bandung': (450, 490),
  'soto': (541, 435),
  'bihun_sup': (450, 290),
  'bihun_tomyam': (375, 401),
  'laksa_penang': (332, 215),
  'laksa_johor': (250, 235),
  'laksa_sarawak': (470, 617),
  'laksam': (331, 345),
  'laksa_lemak': (585, 765),
  'mi_wantan': (330, 440),
  'mi_wantan_sup': (408, 300),
  'pan_mee': (528, 475),
  'kuetiau_kungfu': (370, 378),
  'mi_hailam': (250, 282),
  'mi_kolok': (342, 489),
  'spageti_bolognese': (230, 395),
  'roti_canai': (95, 300),
  'roti_telur_satu': (135, 355),
  'naan': (113, 345),
  'capati_satu': (100, 300),
  'tosai_satu': (80, 150),
  'murtabak': (174, 358),
  'roti_bakar_kaya': (35, 120),
  'roti_putih': (20, 50),
  'roti_penuh': (28, 75),
  'lempeng_kelapa': (30, 85),
  'sandwic_telur': (30, 70),
  'sandwic_tuna': (138, 240),
  'oat_kosong': (150, 144),
  'ban_kopi': (90, 250),
  'pau_ayam': (85, 205),
  'pau_kacang': (80, 225),
  'croissant': (30, 129),
  'sup_ayam_kosong': (150, 85),
  'sup_daging': (180, 135),
  'sup_tulang': (150, 104),
  'tomyam_campur': (120, 95),
  'ayam_goreng': (127, 305),
  'ayam_goreng_segera': (131, 353),
  'ayam_panggang': (100, 150),
  'dada_ayam': (10, 15),
  'ayam_masak_merah': (118, 255),
  'ayam_masak_lemak': (155, 245),
  'kari_ayam': (125, 195),
  'rendang_ayam': (116, 252),
  'ayam_percik': (244, 440),
  'ayam_kicap': (95, 215),
  'ayam_kurma': (125, 180),
  'ayam_tandoori': (100, 114),
  'ayam_paprik': (70, 80),
  'sate_daging': (150, 360),
  'kuah_kacang': (86, 130),
  'rendang_daging': (50, 125),
  'daging_merah': (85, 130),
  'daging_kunyit': (106, 255),
  'kari_kambing': (80, 140),
  'ikan_goreng': (47, 85),
  'ikan_panggang': (120, 152),
  'ikan_pari_bakar': (244, 345),
  'asam_pedas': (100, 94),
  'gulai_ikan': (130, 255),
  'kari_ikan': (100, 130),
  'ikan_masam_manis': (80, 135),
  'sardin_sos': (155, 182),
  'sambal_bilis': (40, 125),
  'sambal_udang': (40, 70),
  'sambal_sotong': (50, 70),
  'sotong_goreng': (30, 81),
  'telur_rebus': (63, 70),
  'telur_dadar_dua': (64, 192),
  'sambal_telur': (70, 130),
  'tauhu_goreng': (92, 202),
  'tauhu_kukus': (50, 34),
  'sambal_tempe': (40, 100),
  'dal': (80, 50),
  'bebola_ikan': (27, 35),
  'otak_otak': (29, 30),
  'sosej_ayam': (33, 107),
  'yakitori': (47, 110),
  'stik_daging': (100, 290),
  'lamb_chop': (100, 231),
  'kangkung': (60, 41),
  'sawi_tiram': (60, 66),
  'kobis_goreng': (40, 37),
  'kacang_panjang': (60, 40),
  'taugeh': (40, 38),
  'sayur_campur': (40, 33),
  'brokoli': (50, 45),
  'bayam_sup': (156, 60),
  'sup_sayur': (165, 63),
  'sayur_lemak': (234, 153),
  'acar': (15, 10),
  'salad_sos': (73, 85),
  'karipap': (40, 130),
  'pisang_goreng': (65, 130),
  'cekodok': (71, 180),
  'cucur_udang': (54, 145),
  'cucur_badak': (29, 75),
  'keledek_goreng': (70, 196),
  'keropok_lekor': (15, 43),
  'keropok_ikan': (33, 165),
  'popia_goreng': (34, 90),
  'popia_basah': (40, 56),
  'samosa': (40, 92),
  'vadai': (30, 78),
  'kuih_lapis': (87, 130),
  'seri_muka': (99, 190),
  'onde_onde': (15, 30),
  'ketayap': (65, 140),
  'kuih_talam': (93, 150),
  'bingka_ubi': (100, 220),
  'apam_balik': (115, 280),
  'putu_piring': (32, 75),
  'kuih_keria': (38, 90),
  'pulut_panggang': (83, 185),
  'pulut_inti': (50, 126),
  'lepat_pisang': (92, 190),
  'bahulu': (9, 35),
  'rojak_buah': (315, 515),
  'rojak_pasembur': (330, 750),
  'kerepek': (10, 51),
  'kacang_goreng': (40, 222),
  'biskut_kraker': (47, 200),
  'biskut_coklat': (21, 95),
  'siu_mai': (16, 30),
  'har_gow': (18, 30),
  'chee_cheong_fun': (101, 135),
  'burger_ramly': (180, 430),
  'burger_ayam_segera': (156, 395),
  'burger_keju': (124, 340),
  'burger_double': (164, 455),
  'kentang_goreng': (116, 352),
  'kentang_putar': (94, 88),
  'nugget_ayam': (20, 58),
  'fish_chips': (180, 499),
  'chicken_chop_goreng': (330, 679),
  'piza': (79, 190),
  'lasagna': (234, 502),
  'hotdog': (100, 246),
  'kebab_biasa': (120, 198),
  'roti_bawang': (70, 218),
  'sup_cendawan': (150, 101),
  'cendol': (200, 278),
  'bubur_kacang': (230, 245),
  'pulut_hitam': (367, 415),
  'pengat_pisang': (150, 250),
  'ais_krim': (145, 266),
  'ais_krim_kon': (110, 220),
  'ais_krim_potong': (60, 101),
  'kek_coklat': (40, 147),
  'kek_keju': (70, 239),
  'kek_batik': (30, 110),
  'brownies': (40, 178),
  'donat': (60, 250),
  'puding_roti': (70, 124),
  'coklat': (57, 273),
  'yogurt': (140, 129),
  'epal': (128, 65),
  'oren': (122, 45),
  'limau_mandarin': (116, 37),
  'betik': (159, 55),
  'nanas': (130, 60),
  'jambu_batu': (59, 25),
  'anggur': (93, 60),
  'buah_naga': (160, 78),
  'kurma': (60, 155),
  'teh_tarik_satu': (363, 229),
  'teh_o_ais_limau': (364, 159),
  'kopi_ais': (100, 63),
  'ice_blended': (360, 229),
  'milo_ais_satu': (364, 273),
  'milo_panas': (260, 205),
  'sirap_satu': (250, 120),
  'sirap_bandung': (250, 125),
  'air_tebu': (250, 184),
  'air_kelapa': (250, 55),
  'air_barli': (250, 193),
  'soya': (300, 168),
  'minuman_bergas': (364, 153),
  'jus_oren': (250, 109),
  'jus_epal': (250, 100),
  'susu_segar': (256, 165),
  'susu_rendah_lemak': (257, 130),
  'susu_coklat': (250, 153),
  'minuman_kultur': (100, 83),
  'lassi': (250, 114),
};

void main() {
  test('janji "lebih 300 makanan" pada halaman langganan memang benar', () {
    expect({for (final f in kFoods) f.id}.length, greaterThan(300));
  });

  test('nama dikenali walaupun huruf besarnya berbeza', () {
    expect(foodByName('Teh Tarik'), isNotNull);
    expect(foodByName(' nasi LEMAK ')?.id, foodByName('Nasi lemak')?.id);
    expect(foodByName(null), isNull);
    expect(foodByName(''), isNull);
  });

  test('senarai luas: nama unik dan lengkap dalam empat bahasa', () {
    expect(kFoods.length, greaterThan(300));
    expect({for (final f in kFoods) f.id}, hasLength(kFoods.length));
    for (var i = 0; i < 4; i++) {
      final names = [for (final f in kFoods) f.names[i]];
      expect(names.where((n) => n.trim().isEmpty), isEmpty);
      final seen = <String>{};
      expect([
        for (final n in names)
          if (!seen.add(n)) n
      ], isEmpty, reason: 'bahasa $i');
    }
    for (final g in FoodGroup.values) {
      expect(kFoods.where((f) => f.group == g).length, greaterThanOrEqualTo(12),
          reason: g.name);
    }
  });

  test('kalori sepadan dengan protein, karbohidrat dan lemak', () {
    for (final f in kFoods) {
      final sum = f.protein * 4 + f.carbs * 4 + f.fat * 9;
      final gap = (sum - f.calories).abs();
      expect(
          gap, lessThanOrEqualTo(f.calories * 0.05 > 8 ? f.calories * 0.05 : 8),
          reason: '${f.id}: $sum lawan ${f.calories}');
      if (f.grams > 0) {
        expect(f.protein + f.carbs + f.fat, lessThanOrEqualTo(f.grams),
            reason: f.id);
      }
    }
  });

  test('kalori dekat dengan senarai rasmi KKM', () {
    expect(kkm.length, greaterThan(200));
    for (final e in kkm.entries) {
      final f = foodById(e.key)!;
      final ours = f.calories / f.grams, theirs = e.value.$2 / e.value.$1;
      expect((ours - theirs).abs() / theirs, lessThanOrEqualTo(0.36),
          reason: '${e.key}: $ours lawan $theirs kcal/g');
    }
    // Secara purata pun tidak condong: tidak menipu ke atas atau ke bawah.
    final ratio = [
      for (final e in kkm.entries)
        foodById(e.key)!.calories /
            foodById(e.key)!.grams /
            (e.value.$2 / e.value.$1)
    ];
    expect(ratio.fold(0.0, (a, b) => a + b) / ratio.length, closeTo(1.0, 0.03));
  });

  test('pertukaran wujud, lebih ringan dan tidak berpusing', () {
    for (final f in kFoods) {
      if (f.swap == null) continue;
      final to = foodById(f.swap);
      expect(to, isNotNull, reason: '${f.id} -> ${f.swap}');
      expect(to!.calories, lessThanOrEqualTo(f.calories * 0.9), reason: f.id);
      expect(
          to.isDrink || f.isDrink ? f.group == FoodGroup.drink : true, isTrue,
          reason: f.id);
    }
    expect(foodById('teh_tarik')!.swap, 'teh_tarik_kurang_manis');
  });

  test('nama lama dalam rekod masih dikenali', () {
    for (final d in kDishes) {
      expect(foodByName(d.canonicalName)!.dish, same(d));
    }
    for (final d in kDrinks) {
      expect(foodByName(d.drink.canonicalName)!.id, d.drink.id);
    }
    // Tetapi minuman gabungan lama tidak ditawarkan bersama yang baharu.
    expect(kFoods.any((f) => f.id == 'teh_tarik'), isFalse);
    expect(kFoods.any((f) => f.id == 'kopi_kosong'), isTrue);
  });

  test('carian: ejaan lain, bahasa lain dan nama popular', () {
    String first(String q) => searchFoods(q).first.id;
    expect(first('mee goreng'), anyOf('mi_goreng', 'mee_goreng'));
    expect(first('mi goreng'), first('mee goreng'));
    expect(searchFoods('char kway teow').map((f) => f.id),
        contains('char_kuetiau'));
    expect(searchFoods('meehoon sup').map((f) => f.id), contains('bihun_sup'));
    expect(first('chapati'), anyOf('capati', 'capati_satu'));
    expect(first('thosai'), anyOf('tosai', 'tosai_satu'));
    expect(first('fried chicken'), 'ayam_goreng');
    expect(first('拉茶'), 'teh_tarik_satu');
    expect(searchFoods('ramly').map((f) => f.id), contains('burger_ramly'));
    expect(searchFoods('coke').map((f) => f.id), contains('minuman_bergas'));
    expect(first('Teh Tarik'), 'teh_tarik_satu');
    expect(searchFoods('zzz'), isEmpty);
    expect(searchFoods('  '), hasLength(kFoods.length));
  });

  test('pinggan: jumlah, bahagian dan seimbang', () {
    Portion p(String id, [double n = 1]) => Portion(foodById(id)!, n);
    final plate = [
      p('nasi_putih', 0.5),
      p('ayam_panggang'),
      p('kangkung', 1.5)
    ];
    expect(plateTotals(plate).calories, 130 + 200 + 120);
    expect(plateTotals(plate).protein, 3 + 27 + 5);
    expect(plateBalanced(plate), isTrue);
    expect(plateBalanced([p('nasi_goreng_ayam_goreng')]), isFalse);
    expect(plateBalanced([p('epal')]), isTrue);
    expect(plateBalanced([p('nasi_ayam')]), isTrue);
    expect(plateBalanced([p('nasi_lemak')]), isFalse);
    expect(plateBalanced([p('nasi_ayam', 2)]), isFalse);
    expect(p('ayam_goreng', 0.5).toMap(), {
      'id': 'ayam_goreng',
      'name': 'Ayam goreng',
      'n': 0.5,
      'kcal': 150,
      'p': 13,
      'c': 5,
      'f': 9,
    });
  });

  test('minuman manis ditanda; kosong dan kurang manis tidak', () {
    bool sweet(String id) => foodById(id)!.sugary;
    expect(sweet('teh_tarik_satu'), isTrue);
    expect(sweet('teh_boba'), isTrue);
    expect(sweet('teh_tarik_kurang_manis'), isFalse);
    expect(sweet('kopi_kosong'), isFalse);
    expect(sweet('susu_segar'), isFalse);
    expect(sweet('kek_coklat'), isFalse);
  });
}
