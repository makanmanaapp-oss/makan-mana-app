// Avatar makanan: tetap ikut nama, boleh dirawak, dan boleh disimpan.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/widgets/food_avatar.dart';
import 'package:makan_mana/core/widgets/makan_avatar.dart';
import 'package:makan_mana/features/profile/avatar_picker.dart';

Widget _app(Widget home, [Locale locale = const Locale('ms')]) => MaterialApp(
      theme: AppTheme.light(),
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: home),
    );

/// Bahasa dimuat satu bingkai selepas app dibina.
Future<void> _show(WidgetTester t, Widget app) async {
  await t.pumpWidget(app);
  await t.pump();
}

void main() {
  test('nama yang sama memberi avatar yang sama pada setiap telefon', () {
    // Nilai ini dikunci: menukarnya akan menukar wajah semua orang.
    expect(
      FoodAvatarSpec.of('Ali Hakim'),
      const FoodAvatarSpec(
          food: AvatarFood.kuihLapis,
          eyes: AvatarEyes.kenyit,
          mouth: AvatarMouth.senyum,
          hat: AvatarHat.topi,
          backdrop: 8),
    );
    expect(
      FoodAvatarSpec.of('陈美丽'),
      const FoodAvatarSpec(
          food: AvatarFood.tehTarik,
          eyes: AvatarEyes.kenyit,
          mouth: AvatarMouth.kucing,
          hat: AvatarHat.bunga,
          backdrop: 1),
    );
    expect(FoodAvatarSpec.of('Ali Hakim'), FoodAvatarSpec.of(' ali hakim '));
    final faces = {
      for (var i = 0; i < 400; i++) FoodAvatarSpec.of('Orang $i'),
    };
    expect(faces.length, greaterThan(390), reason: 'hampir semuanya berlainan');
    expect(
        {for (final f in faces) f.food}, hasLength(AvatarFood.values.length));
  });

  test('rawak meliputi setiap watak dan setiap warna', () {
    final random = math.Random(7);
    final many = [for (var i = 0; i < 600; i++) FoodAvatarSpec.random(random)];
    expect({for (final s in many) s.food}, hasLength(AvatarFood.values.length));
    expect({for (final s in many) s.eyes}, hasLength(AvatarEyes.values.length));
    expect({for (final s in many) s.hat}, hasLength(AvatarHat.values.length));
    expect({for (final s in many) s.backdrop},
        hasLength(FoodAvatarSpec.backdrops.length));
  });

  testWidgets('setiap gabungan boleh dilukis', (t) async {
    for (final food in AvatarFood.values) {
      for (final hat in AvatarHat.values) {
        final recorder = ui.PictureRecorder();
        FoodAvatarPainter(FoodAvatarSpec(
          food: food,
          hat: hat,
          eyes: AvatarEyes.values[hat.index % AvatarEyes.values.length],
          mouth: AvatarMouth.values[food.index % AvatarMouth.values.length],
        )).paint(Canvas(recorder), const Size.square(64));
        recorder.endRecording().dispose();
      }
    }
  });

  testWidgets('disimpan sebagai gambar PNG yang kecil', (t) async {
    await t.runAsync(() async {
      final png = await const FoodAvatarSpec(food: AvatarFood.durian).toPng();
      expect(png.sublist(1, 4), 'PNG'.codeUnits);
      // storage.rules menerima gambar profil di bawah 5 MB.
      expect(png.length, inInclusiveRange(2000, 300000));
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (512, 512));
    });
  });

  testWidgets('orang tanpa gambar mendapat watak; tanpa nama kekal emoji',
      (t) async {
    await _show(
        t,
        _app(const Row(children: [
          MakanAvatar(displayName: 'Siti Aminah'),
          MakanAvatar(displayName: 'Foodie'),
          MakanAvatar(displayName: 'Ali', presetId: 'magicPlate'),
        ])));
    final faces = t.widgetList<FoodAvatar>(find.byType(FoodAvatar));
    expect(faces.single.spec, FoodAvatarSpec.of('Siti Aminah'));
  });

  for (final lang in const ['ms', 'en', 'zh', 'ta']) {
    testWidgets('pemilih: rawak, tukar topi, guna ($lang)', (t) async {
      t.view.physicalSize = const Size(320, 560);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      FoodAvatarSpec? chosen;
      final l = AppLocalizations(Locale(lang));
      await _show(
          t,
          _app(
              Builder(
                  builder: (context) => TextButton(
                      onPressed: () async => chosen = await showAvatarPicker(
                          context,
                          random: math.Random(3)),
                      child: const Text('pilih'))),
              Locale(lang)));
      await t.tap(find.text('pilih'));
      await t.pumpAndSettle();
      FoodAvatarSpec shown() => t
          .widgetList<FoodAvatar>(find.byType(FoodAvatar))
          .firstWhere((a) => a.radius == 66)
          .spec;
      final before = shown();
      await t.tap(find.byKey(const Key('avatar-rawak')));
      await t.pumpAndSettle();
      final after = shown();
      expect(after.food, isNot(before.food));
      expect(t.takeException(), isNull);
      await t.tap(find.text(l.t('avatarUse')));
      await t.pumpAndSettle();
      expect(chosen, after);
      expect(find.byType(AvatarPicker), findsNothing);
    });
  }
}
