import 'package:flutter/material.dart';

import '../../../app/localization/app_localizations.dart';

typedef OwnDataArea = (String name, double latitude, double longitude);

/// Pekan yang ada sekurang-kurangnya 60 kedai. Titiknya ialah titik tengah
/// kedai di pekan itu (own-data/sources/kawasan.py).
const ownDataAreasByState = <String, List<OwnDataArea>>{
  'Selangor': [
    ('Petaling Jaya', 3.120, 101.615),
    ('Shah Alam', 3.071, 101.533),
    ('Klang', 3.028, 101.443),
    ('Puchong', 3.023, 101.618),
    ('Subang Jaya', 3.065, 101.588),
    ('Ampang', 3.147, 101.754),
    ('Kajang', 2.985, 101.790),
    ('Seri Kembangan', 3.017, 101.700),
    ('Batu Caves', 3.240, 101.685),
    ('Cheras (Selangor)', 3.050, 101.766),
    ('Rawang', 3.318, 101.557),
    ('Sepang', 2.789, 101.704),
    ('Setia Alam', 3.109, 101.463),
    ('Bangi', 2.959, 101.763),
    ('Semenyih', 2.945, 101.844),
    ('Sungai Buloh', 3.210, 101.554),
    ('Cyberjaya', 2.922, 101.651),
    ('Banting', 2.812, 101.501),
    ('Kuala Selangor', 3.321, 101.271),
    ('Telok Panglima Garang', 2.933, 101.474),
    ('Puncak Alam', 3.234, 101.446),
    ('Kapar', 3.139, 101.415),
    ('Dengkil', 2.871, 101.679),
    ('Jenjarom', 2.889, 101.503),
    ('Sekinchan', 3.507, 101.103),
    ('Sungai Besar', 3.673, 100.989),
    ('Batang Kali', 3.458, 101.658),
    ('Hulu Langat', 3.112, 101.815),
    ('Tanjong Karang', 3.424, 101.177),
    ('Kuala Kubu Bharu', 3.564, 101.643),
    ('Tanjong Sepat', 2.660, 101.560),
    ('Beranang', 2.902, 101.864),
    ('Sabak Bernam', 3.768, 100.977),
    ('Serendah', 3.367, 101.612),
    ('Bestari Jaya', 3.331, 101.410),
  ],
  'Negeri Sembilan': [
    ('Seremban', 2.708, 101.938),
    ('Nilai', 2.814, 101.790),
    ('Port Dickson', 2.523, 101.828),
    ('Bahau', 2.811, 102.400),
    ('Labu', 2.686, 101.847),
    ('Rembau', 2.587, 102.093),
    ('Kuala Pilah', 2.739, 102.248),
    ('Tampin', 2.475, 102.232),
    ('Jelebu', 2.975, 102.070),
    ('Mantin', 2.824, 101.892),
    ('Gemas', 2.581, 102.610),
    ('Lenggeng', 2.930, 101.919),
    ('Gemencheh', 2.530, 102.399),
  ],
  'Terengganu': [
    ('Kuala Terengganu', 5.331, 103.124),
    ('Kemaman', 4.229, 103.421),
    ('Dungun', 4.752, 103.418),
    ('Besut', 5.808, 102.564),
    ('Jerteh', 5.736, 102.496),
    ('Paka', 4.626, 103.438),
    ('Kuala Berang', 5.073, 103.011),
    ('Marang', 5.184, 103.224),
    ('Kerteh', 4.507, 103.443),
    ('Bukit Payong', 5.232, 103.100),
  ],
  'Kelantan': [
    ('Kota Bharu', 6.120, 102.249),
    ('Bachok', 6.058, 102.358),
    ('Tanah Merah', 5.813, 102.146),
    ('Pasir Mas', 6.044, 102.143),
    ('Pasir Puteh', 5.838, 102.404),
    ('Tumpat', 6.175, 102.169),
    ('Machang', 5.765, 102.217),
    ('Ketereh', 5.947, 102.246),
    ('Gua Musang', 4.875, 101.963),
    ('Kuala Krai', 5.538, 102.202),
    ('Wakaf Bharu', 6.120, 102.210),
    ('Jeli', 5.714, 101.860),
    ('Rantau Panjang', 6.011, 101.982),
  ],
};

/// Pilih pekan mengikut negeri. Null jika ditutup tanpa memilih.
Future<OwnDataArea?> pickOwnDataArea(BuildContext context) =>
    showModalBottomSheet<OwnDataArea>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .8),
        child: ListView(
          key: const Key('own-area-sheet'),
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              AppLocalizations.of(sheet).t('nightPickArea'),
              style: Theme.of(sheet).textTheme.titleLarge,
            ),
            for (final MapEntry(key: state, value: areas)
                in ownDataAreasByState.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 8),
                child: Text(
                  state,
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final area in areas)
                    ActionChip(
                      key: ValueKey('own-area-pick-${area.$1}'),
                      label: Text(area.$1),
                      onPressed: () => Navigator.of(sheet).pop(area),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
