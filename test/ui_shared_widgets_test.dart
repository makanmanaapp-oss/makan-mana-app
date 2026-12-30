// Bahagian yang dikongsi oleh semua skrin: kumpulan menu, keadaan kosong/ralat
// dan ikon di depan ayat.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/widgets/app_states.dart';
import 'package:makan_mana/core/widgets/icon_text.dart';
import 'package:makan_mana/core/widgets/menu_group.dart';

Widget _app(Widget child, {bool dark = false, double scale = 1}) => MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: page!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void _phone(WidgetTester t, Size size) {
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

double _contrast(Color text, Color on) {
  final a = Color.alphaBlend(text, on).computeLuminance(),
      b = on.computeLuminance();
  return (max(a, b) + .05) / (min(a, b) + .05);
}

void main() {
  testWidgets('a row is one button with its value and arrow lined up',
      (t) async {
    _phone(t, const Size(390, 800));
    final handle = t.ensureSemantics();
    var taps = 0;
    await t.pumpWidget(_app(MenuGroup(label: 'Akaun', children: [
      MenuRow(
          icon: Icons.language,
          label: 'Bahasa',
          value: 'Bahasa Melayu',
          onTap: () => taps++),
      MenuRow(icon: Icons.star, label: 'Pelan', value: 'Free', onTap: () {}),
      MenuRow(label: 'Terkunci', enabled: false, onTap: () => taps += 100),
      const MenuRow(label: 'Versi', value: '1'),
    ])));
    await t.tap(find.text('Bahasa'));
    await t.tap(find.text('Terkunci'));
    expect(taps, 1);

    final rows = find.byType(MenuRow);
    for (var i = 0; i < 4; i++) {
      expect(t.getSize(rows.at(i)).height, greaterThanOrEqualTo(48));
    }
    expect(t.getTopRight(find.text('Bahasa Melayu')).dx,
        t.getTopRight(find.text('Free')).dx);
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(3));
    expect(find.byType(Divider), findsNWidgets(3));
    // Garis pemisah bermula tepat di bawah teks.
    expect(t.widget<Divider>(find.byType(Divider).first).indent,
        t.getTopLeft(find.text('Bahasa')).dx);
    expect(
        t.getSemantics(find.text('Akaun')), isSemantics(isHeader: true));
    expect(
        t.getSemantics(find.text('Bahasa')),
        isSemantics(
            isButton: true, isEnabled: true, label: 'Bahasa\nBahasa Melayu'));
    handle.dispose();
  });

  testWidgets('an empty group draws nothing', (t) async {
    await t.pumpWidget(_app(const MenuGroup(label: 'Kosong', children: [])));
    expect(find.text('Kosong'), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('fits a small phone with large text, dark: $dark', (t) async {
      _phone(t, const Size(320, 640));
      var again = 0, start = 0;
      await t.pumpWidget(_app(
        Column(children: [
          MenuGroup(label: 'விருப்பங்கள்', children: [
            MenuRow(
                icon: Icons.language,
                label: 'வழக்கமான உணவு நேரம்',
                subtitle: 'சரிபார்க்கப்படவில்லை',
                value: 'சைவம், ஹலால் மட்டும்',
                onTap: () {}),
          ]),
          AppEmptyState(
              title: 'Belum ada kedai kegemaran di sini',
              message: 'Tekan hati pada mana-mana kedai.',
              ctaLabel: 'Cari kedai',
              onCta: () => start++),
          AppErrorState(
              message: 'Maklumat kedai tidak dapat dimuatkan.',
              retryLabel: 'Cuba lagi',
              retryKey: const Key('lagi'),
              onRetry: () => again++),
          const IconText(Icons.star, 'சரிபார்க்கப்படவில்லை கடை',
              count: 5, style: TextStyle(fontSize: 14)),
        ]),
        dark: dark,
        scale: 2,
      ));
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Cari kedai'));
      await t.tap(find.text('Cari kedai'));
      await t.ensureVisible(find.byKey(const Key('lagi')));
      await t.tap(find.byKey(const Key('lagi')));
      expect((start, again), (1, 1));
    });

    testWidgets('text stays readable on its background, dark: $dark',
        (t) async {
      late MMColors mm;
      await t.pumpWidget(_app(
          Builder(builder: (context) {
            mm = context.mm;
            return const SizedBox();
          }),
          dark: dark));
      for (final (text, on) in [
        (mm.onCard, mm.card),
        (mm.onCardMuted, mm.card),
        (mm.onCardMuted, mm.appBackground),
      ]) {
        expect(_contrast(text, on), greaterThanOrEqualTo(4.5));
      }
    });
  }

  testWidgets('stars are read once as a score', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_app(const IconText(Icons.star, '4/5 sedap',
        count: 4, style: TextStyle(fontSize: 14))));
    expect(find.byIcon(Icons.star), findsNWidgets(4));
    expect(find.bySemanticsLabel(RegExp(r'^4/5[^/]*4/5 sedap$', dotAll: true)),
        findsOneWidget);
    handle.dispose();
  });
}
