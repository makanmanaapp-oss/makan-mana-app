import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/utils/shop_picture.dart';
import '../../core/widgets/food_avatar.dart';

/// Bentuk spin. Semuanya hiasan: kedai dipilih oleh enjin selera, dan bentuk
/// yang berlainan tidak pernah mengubah pilihan itu.
enum SpinShape {
  saji,
  roda,
  menu,
  kad,
  radar,
  kotak,
  tehTarik;

  String get labelKey => 'spinShape_$name';

  static SpinShape? byName(String name) {
    for (final shape in values) {
      if (shape.name == name) return shape;
    }
    return null;
  }

  /// Bentuk kejutan, tidak pernah sama dua kali berturut-turut.
  static SpinShape surprise(math.Random random, {SpinShape? not}) {
    final from = [
      for (final shape in values)
        if (shape != not) shape,
    ];
    return from[random.nextInt(from.length)];
  }
}

/// Bentuk pilihan pengguna; null bermaksud kejutan setiap kali.
class SpinShapeChoice extends Notifier<SpinShape?> {
  @override
  SpinShape? build() => SpinShape.byName(ref.watch(appPrefsProvider).spinShape);

  SpinShape? _last;

  /// Bentuk untuk spin seterusnya.
  SpinShape next(math.Random random) =>
      _last = state ?? SpinShape.surprise(random, not: _last);

  void choose(SpinShape? shape) {
    state = shape;
    ref
        .read(appPrefsProvider)
        .setSpinShape(shape?.name ?? '')
        .catchError((Object e) => debugPrint('MakanMana: bentuk spin: $e'));
  }
}

final spinShapeProvider =
    NotifierProvider<SpinShapeChoice, SpinShape?>(SpinShapeChoice.new);

/// Warna spin ikut tema pilihan pengguna.
typedef SpinColors = ({Color main, Color deep, Color ring});

SpinColors spinColorsOf(String theme) => switch (theme) {
      'rodaMisteri' => (
          main: const Color(0xFF7C3AED),
          deep: const Color(0xFFDB2777),
          ring: const Color(0xFFF0ABFC),
        ),
      'shuffleCard' => (
          main: const Color(0xFF334155),
          deep: const Color(0xFF0F172A),
          ring: const Color(0xFFCBD5E1),
        ),
      'nearbyRadar' => (
          main: const Color(0xFF059669),
          deep: const Color(0xFF0EA5E9),
          ring: const Color(0xFF6EE7B7),
        ),
      _ => (
          main: const Color(0xFFE53935),
          deep: const Color(0xFFB71C1C),
          ring: const Color(0xFFFFD166),
        ),
    };

/// Watak yang mewakili jenis kedai.
AvatarFood spinFoodOf(String name, String category) =>
    switch (ShopPicture.of(name, category)) {
      ShopPicture.mamak || ShopPicture.india => AvatarFood.rotiCanai,
      ShopPicture.kopi || ShopPicture.kafe => AvatarFood.kopiIkat,
      ShopPicture.thai || ShopPicture.laut => AvatarFood.cili,
      ShopPicture.mi || ShopPicture.cina || ShopPicture.jepun => AvatarFood.mi,
      ShopPicture.segera || ShopPicture.barat => AvatarFood.burger,
      ShopPicture.sarapan => AvatarFood.telur,
      ShopPicture.bakeri => AvatarFood.karipap,
      ShopPicture.gerai || ShopPicture.arab => AvatarFood.satay,
      ShopPicture.manis => AvatarFood.aisKacang,
      ShopPicture.minuman => AvatarFood.tehTarik,
      ShopPicture.melayu ||
      ShopPicture.restoran ||
      ShopPicture.ayam =>
        AvatarFood.nasiLemak,
    };
