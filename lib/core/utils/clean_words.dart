import 'package:flutter/material.dart';

import '../../app/localization/app_localizations.dart';

// Hanya kata lucah dan cercaan yang jelas. Kata yang juga nama makanan, tempat
// atau orang (babi, cock, dick, keling, pantat kuali) sengaja tidak disenaraikan
// supaya ulasan yang betul tidak tertolak. Selebihnya melalui butang Lapor.
const _words = {
  // Melayu / Indonesia / Hokkien
  'puki', 'pukimak', 'pukima', 'kimak', 'butoh', 'lancau', 'lanjiao', 'lanciao',
  'cibai', 'cipap', 'jubur', 'kontol', 'memek', 'ngentot', 'pelacur',
  // English
  'fuck', 'fucker', 'fucking', 'fucked', 'motherfucker', 'cunt', 'bitch',
  'bitches', 'asshole', 'whore', 'slut', 'nigger', 'nigga', 'faggot', 'porn',
  // Tamil (huruf Rumi)
  'punda', 'pundai', 'pundamavane', 'thevdiya', 'thevidiya', 'thevidya',
};

// Cina dan Tamil: dicari di mana-mana dalam ayat.
const _parts = [
  '操你', '肏', '屌你', '傻逼', '妈逼', '妈的逼', '干你娘', '婊子', //
  'புண்ட', 'தேவடியா', 'ஓத்தா',
];

const _look = {'0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's'};
final _split = RegExp(r'[^a-z0-9@$!]+');
final _letter = RegExp('[a-z]');
final _stretch = RegExp(r'(.)\1+');

String _squeeze(String s) => s.replaceAllMapped(_stretch, (m) => m[1]!);
final _squeezed = {for (final w in _words) _squeeze(w)};

/// Ada kata lucah atau cercaan yang jelas dalam [text]?
bool hasFoulWord(String text) {
  final low = text.toLowerCase();
  if (_parts.any(low.contains)) return true;
  for (final raw in low.split(_split)) {
    if (!raw.contains(_letter)) continue; // Harga dan nombor telefon.
    final word = raw
        .replaceAll('@', 'a')
        .replaceAll(r'$', 's')
        .replaceAll(RegExp(r'!+$'), '')
        .replaceAll('!', 'i')
        .replaceAllMapped(RegExp('[01345]'), (m) => _look[m[0]]!);
    if (_words.contains(word)) return true;
    // "fuuuuck": huruf yang diulang tiga kali atau lebih.
    if (RegExp(r'(.)\1\1').hasMatch(word) &&
        _squeezed.contains(_squeeze(word))) {
      return true;
    }
  }
  return false;
}

/// Memberitahu penulis dan memulangkan true jika teks tidak boleh disiarkan.
/// Dialog, bukan snackbar: helaian bawah menutup snackbar.
bool stopFoulWords(BuildContext context, Iterable<String> texts) {
  if (!texts.any(hasFoulWord)) return false;
  final l = AppLocalizations.of(context);
  showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(l.t('foulTitle')),
      content: Text(l.t('foulBody')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(l.t('foulOk')),
        ),
      ],
    ),
  );
  return true;
}
