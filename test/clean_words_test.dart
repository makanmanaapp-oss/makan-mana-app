import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/core/utils/clean_words.dart';

void main() {
  test('kata lucah dan cercaan ditahan, juga yang disamarkan', () {
    for (final t in [
      'Fuck this place',
      'pukimak punya kedai',
      'b1tch!',
      'fuuuuuck',
      'PUKIMAKKKK',
      '这家店傻逼',
      'c1b@i',
    ]) {
      expect(hasFoulWord(t), isTrue, reason: t);
    }
  });

  test('ayat makan biasa, nama tempat dan harga tidak tertolak', () {
    for (final t in [
      'Nasi babi panggang di Penang, bukan halal',
      'Spotted dick and cocktails',
      'Pantat kuali hangus, tapi mee sedap!!!',
      'Kampung Keling Mosque',
      'Scunthorpe grass-fed beef, Essex',
      'Sambal kick padu, RM5.50 untuk 13 cucuk',
      'Assam laksa, sashimi, shiitake',
      'Telefon 013-4501543',
      'Sedaaaap sangat',
      '五花肉很好吃',
      'இந்த உணவு மிகவும் சுவையாக இருந்தது',
      '',
    ]) {
      expect(hasFoulWord(t), isFalse, reason: t);
    }
  });

  testWidgets('penulis diberitahu dalam bahasanya dan teksnya kekal',
      (t) async {
    late bool stopped;
    for (final code in ['ms', 'en', 'zh', 'ta']) {
      await t.pumpWidget(MaterialApp(
        key: ValueKey(code),
        locale: Locale(code),
        supportedLocales: const [
          Locale('ms'),
          Locale('en'),
          Locale('zh'),
          Locale('ta'),
        ],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => stopped = stopFoulWords(context, ['ok', 'fuck']),
            child: const Text('hantar'),
          ),
        ),
      ));
      await t.pumpAndSettle();
      await t.tap(find.text('hantar'));
      await t.pumpAndSettle();
      expect(stopped, isTrue);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('foul'), findsNothing);
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(TextButton)));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    }
  });
}
