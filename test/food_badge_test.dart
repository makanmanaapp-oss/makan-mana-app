import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/widgets/food_badge.dart';

void main() {
  testWidgets('every badge draws at every level and size', (tester) async {
    for (final size in [40.0, 96.0, 190.0]) {
      await tester.pumpWidget(MaterialApp(
        home: SingleChildScrollView(
          child: Wrap(children: [
            for (final art in BadgeArt.values)
              for (final tier in BadgeTier.values)
                FoodBadge(art: art, tier: tier, size: size),
          ]),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.byType(FoodBadge),
          findsNWidgets(BadgeArt.values.length * BadgeTier.values.length));
      expect(tester.getSize(find.byType(FoodBadge).first), Size.square(size));
    }
  });

  testWidgets('only a locked badge is grey', (tester) async {
    for (final tier in BadgeTier.values) {
      await tester.pumpWidget(MaterialApp(
          home: Center(child: FoodBadge(art: BadgeArt.kakiMakan, tier: tier))));
      expect(
          find.descendant(
              of: find.byType(FoodBadge), matching: find.byType(ColorFiltered)),
          tier == BadgeTier.locked ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('screen readers hear the badge name', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
        home: Center(
            child: FoodBadge(
                art: BadgeArt.kelawarMakan,
                tier: BadgeTier.pertengahan,
                semanticLabel: 'Kelawar Makan, Pertengahan'))));
    expect(find.bySemanticsLabel('Kelawar Makan, Pertengahan'), findsOneWidget);
    handle.dispose();
  });
}
