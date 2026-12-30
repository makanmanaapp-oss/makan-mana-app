import 'package:flutter/material.dart';

import '../../../app/localization/app_localizations.dart';

typedef OwnDataArea = (String name, double latitude, double longitude);

/// Pekan yang cukup kedai untuk dipilih. Titiknya ialah titik tengah kedai di
/// pekan itu: Selangor, Negeri Sembilan, Terengganu dan Kelantan mengikut
/// poskod (own-data/sources/kawasan.py, sekurang-kurangnya 60 kedai); negeri
/// lain mengikut nama dalam alamat (own-data/sources/titik_pekan.sql,
/// sekurang-kurangnya 30 kedai dalam 5 km).
const ownDataAreasByState = <String, List<OwnDataArea>>{
  'Kuala Lumpur': [
    ('Sentul', 3.189, 101.692),
    ('Setapak', 3.199, 101.717),
    ('Bukit Bintang', 3.146, 101.711),
    ('Cheras (KL)', 3.102, 101.734),
    ('Sri Hartamas', 3.162, 101.650),
    ('Pantai Dalam', 3.095, 101.669),
    ('Segambut', 3.185, 101.659),
    ('Wangsa Maju', 3.201, 101.734),
    ('Jalan Ipoh', 3.200, 101.678),
    ('Kepong', 3.212, 101.645),
    ('Kampung Baru', 3.164, 101.705),
    ('Bangsar', 3.128, 101.678),
    ('Pudu', 3.135, 101.713),
    ('Jalan Klang Lama', 3.095, 101.675),
    ('Taman Desa', 3.099, 101.693),
    ('Sungai Besi', 3.078, 101.708),
    ('Chow Kit', 3.166, 101.697),
    ('Bukit Jalil', 3.051, 101.670),
    ('Jinjang', 3.213, 101.659),
    ('KLCC', 3.158, 101.714),
    ('OUG', 3.069, 101.657),
    ('Kuchai Lama', 3.087, 101.690),
    ('Mid Valley', 3.118, 101.677),
    ('Bandar Tun Razak', 3.091, 101.714),
    ('Brickfields', 3.133, 101.690),
    ('Sri Petaling', 3.070, 101.691),
    ('Damansara Heights', 3.150, 101.663),
    ('Mont Kiara', 3.166, 101.653),
    ('TTDI', 3.140, 101.629),
  ],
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
  'Putrajaya': [
    ('Putrajaya', 2.933, 101.682),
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
  'Melaka': [
    ('Ayer Keroh', 2.268, 102.291),
    ('Batu Berendam', 2.253, 102.245),
    ('Bukit Baru', 2.237, 102.275),
    ('Klebang', 2.212, 102.223),
    ('Bandar Melaka', 2.188, 102.254),
    ('Jasin', 2.298, 102.423),
    ('Merlimau', 2.148, 102.428),
    ('Bukit Katil', 2.229, 102.296),
    ('Sungai Udang', 2.286, 102.133),
    ('Cheng', 2.271, 102.216),
    ('Alor Gajah', 2.384, 102.215),
    ('Masjid Tanah', 2.353, 102.109),
    ('Tanjung Kling', 2.224, 102.160),
    ('Durian Tunggal', 2.312, 102.282),
    ('Krubong', 2.298, 102.247),
  ],
  'Johor': [
    ('Johor Bahru', 1.494, 103.760),
    ('Batu Pahat', 1.856, 102.936),
    ('Skudai', 1.531, 103.634),
    ('Muar', 2.049, 102.572),
    ('Kluang', 2.034, 103.321),
    ('Tebrau', 1.555, 103.765),
    ('Pasir Gudang', 1.484, 103.916),
    ('Iskandar Puteri', 1.459, 103.618),
    ('Kulai', 1.652, 103.610),
    ('Segamat', 2.504, 102.823),
    ('Masai', 1.494, 103.868),
    ('Ulu Tiram', 1.577, 103.805),
    ('Parit Raja', 1.857, 103.105),
    ('Pontian', 1.491, 103.392),
    ('Kota Tinggi', 1.729, 103.900),
    ('Tangkak', 2.270, 102.541),
    ('Mersing', 2.431, 103.836),
    ('Gelang Patah', 1.455, 103.585),
    ('Senai', 1.612, 103.647),
    ('Mount Austin', 1.560, 103.778),
    ('Larkin', 1.496, 103.743),
    ('Bukit Indah', 1.482, 103.656),
    ('Johor Jaya', 1.541, 103.802),
    ('Permas Jaya', 1.486, 103.815),
  ],
  'Pahang': [
    ('Kuantan', 3.815, 103.328),
    ('Temerloh', 3.449, 102.416),
    ('Bentong', 3.522, 101.908),
    ('Cameron Highlands', 4.474, 101.378),
    ('Jerantut', 3.938, 102.363),
    ('Mentakab', 3.483, 102.349),
    ('Balok', 3.934, 103.368),
    ('Raub', 3.797, 101.857),
    ('Genting Highlands', 3.424, 101.794),
    ('Indera Mahkota', 3.826, 103.301),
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
  'Perak': [
    ('Ipoh', 4.598, 101.085),
    ('Sitiawan / Seri Manjung', 4.202, 100.671),
    ('Kuala Kangsar', 4.772, 100.940),
    ('Teluk Intan', 4.017, 101.023),
    ('Lumut', 4.210, 100.639),
    ('Taiping', 4.852, 100.738),
    ('Kampar', 4.326, 101.146),
    ('Kamunting', 4.892, 100.730),
    ('Seri Iskandar / Bota', 4.360, 100.968),
    ('Chemor', 4.687, 101.121),
    ('Tanjung Malim', 3.691, 101.521),
    ('Parit Buntar', 5.119, 100.486),
    ('Batu Gajah', 4.474, 101.043),
    ('Gopeng', 4.491, 101.154),
    ('Menglembu', 4.577, 101.050),
    ('Tambun', 4.621, 101.141),
  ],
  'Pulau Pinang': [
    ('George Town', 5.417, 100.330),
    ('Bukit Mertajam', 5.351, 100.456),
    ('Bayan Baru / Bayan Lepas', 5.326, 100.285),
    ('Butterworth', 5.431, 100.383),
    ('Gelugor', 5.358, 100.304),
    ('Kepala Batas', 5.516, 100.434),
    ('Perai', 5.386, 100.393),
    ('Simpang Ampat', 5.276, 100.474),
    ('Jelutong', 5.395, 100.314),
    ('Air Itam', 5.399, 100.284),
    ('Permatang Pauh', 5.394, 100.418),
    ('Seberang Jaya', 5.396, 100.401),
    ('Nibong Tebal', 5.165, 100.486),
    ('Balik Pulau', 5.352, 100.223),
    ('Tanjung Tokong', 5.453, 100.306),
    ('Tanjung Bungah', 5.465, 100.284),
    ('Tasek Gelugor', 5.485, 100.494),
    ('Penaga', 5.533, 100.380),
    ('Teluk Kumbar', 5.291, 100.232),
    ('Batu Ferringhi', 5.473, 100.248),
  ],
  'Kedah': [
    ('Alor Setar', 6.124, 100.366),
    ('Sungai Petani', 5.650, 100.503),
    ('Kulim', 5.371, 100.555),
    ('Jitra', 6.264, 100.419),
    ('Kuah (Langkawi)', 6.322, 99.850),
    ('Lunas', 5.422, 100.538),
    ('Padang Serai', 5.506, 100.546),
    ('Gurun', 5.818, 100.479),
    ('Pantai Cenang (Langkawi)', 6.291, 99.728),
    ('Kuala Kedah', 6.101, 100.298),
    ('Pendang', 5.992, 100.475),
    ('Changlun', 6.435, 100.430),
    ('Guar Chempedak', 5.857, 100.457),
  ],
  'Perlis': [
    ('Kangar', 6.437, 100.192),
    ('Arau', 6.432, 100.273),
    ('Kuala Perlis', 6.399, 100.134),
    ('Beseri', 6.516, 100.230),
  ],
  'Sabah': [
    ('Kota Kinabalu', 5.975, 116.076),
    ('Sandakan', 5.864, 118.057),
    ('Tawau', 4.251, 117.896),
    ('Penampang', 5.927, 116.090),
    ('Putatan', 5.894, 116.050),
    ('Inanam', 5.991, 116.132),
  ],
  'Sarawak': [
    ('Miri', 4.399, 113.991),
    ('Kuching', 1.553, 110.353),
    ('Bintulu', 3.185, 113.052),
    ('Sibu', 2.292, 111.830),
  ],
};

/// Nama pendek yang biasa ditaip orang.
const _nicknames = {
  'kl': 'kuala lumpur',
  'pj': 'petaling jaya',
  'jb': 'johor bahru',
  'kb': 'kota bharu',
  'kt': 'kuala terengganu',
  'kk': 'kota kinabalu',
  'pd': 'port dickson',
  'sp': 'sungai petani',
  'bm': 'bukit mertajam',
  'penang': 'pulau pinang',
  'malacca': 'melaka',
  'n9': 'negeri sembilan',
  'alor star': 'alor setar',
  'nusajaya': 'iskandar puteri',
  'taman tun': 'ttdi',
  'prai': 'perai',
  'tanah rata': 'cameron',
  'brinchang': 'cameron',
};

String _plain(String text) => text
    .toLowerCase()
    .replaceAll('tanjong', 'tanjung')
    .replaceAll('telok', 'teluk')
    .replaceAll('ayer', 'air')
    .replaceAll(RegExp(r'\bsg\b'), 'sungai')
    .replaceAll(RegExp('[^a-z0-9]+'), ' ')
    .trim();

/// Pekan yang sepadan dengan apa yang ditaip, bersama negerinya. Pekan yang
/// bermula dengan perkataan itu didahulukan.
List<(String state, OwnDataArea area)> searchOwnDataAreas(String typed) {
  final plain = _plain(typed), text = _nicknames[plain] ?? plain;
  if (text.isEmpty) return const [];
  final first = <(String, OwnDataArea)>[], rest = <(String, OwnDataArea)>[];
  for (final MapEntry(key: state, value: areas)
      in ownDataAreasByState.entries) {
    final inState = ' ${_plain(state)}'.contains(' $text');
    for (final area in areas) {
      final name = _plain(area.$1);
      if (name.startsWith(text) ||
          name.replaceAll(' ', '').startsWith(text.replaceAll(' ', ''))) {
        first.add((state, area));
      } else if (inState || ' $name'.contains(' $text')) {
        rest.add((state, area));
      }
    }
  }
  return [...first, ...rest];
}

/// Negeri bagi pekan yang paling hampir dengan titik itu.
String ownDataStateNear(double latitude, double longitude) {
  var best = double.infinity, found = 'Selangor';
  for (final MapEntry(key: state, value: areas)
      in ownDataAreasByState.entries) {
    for (final (_, lat, lng) in areas) {
      final dy = lat - latitude, dx = lng - longitude;
      final far = dy * dy + dx * dx;
      if (far < best) (best, found) = (far, state);
    }
  }
  return found;
}

/// Nama pekan bagi titik itu, atau null jika tiada pekan dalam kira-kira 8 km.
String? ownDataAreaNear(double latitude, double longitude) {
  const reach = 8 / 111;
  var best = reach * reach;
  String? found;
  for (final areas in ownDataAreasByState.values) {
    for (final (name, lat, lng) in areas) {
      final dy = lat - latitude, dx = lng - longitude;
      final far = dy * dy + dx * dx;
      if (far < best) (best, found) = (far, name);
    }
  }
  return found;
}

/// Pilih pekan: taip namanya, atau buka negerinya. Negeri di sekitar [near]
/// di atas sekali dan sudah terbuka. Null jika ditutup tanpa memilih.
Future<OwnDataArea?> pickOwnDataArea(
  BuildContext context, {
  (double latitude, double longitude)? near,
}) =>
    showModalBottomSheet<OwnDataArea>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AreaSheet(
        open: near == null ? 'Selangor' : ownDataStateNear(near.$1, near.$2),
      ),
    );

class _AreaSheet extends StatefulWidget {
  const _AreaSheet({required this.open});
  final String open;

  @override
  State<_AreaSheet> createState() => _AreaSheetState();
}

class _AreaSheetState extends State<_AreaSheet> {
  String _typed = '';

  void _pick(OwnDataArea area) => Navigator.of(context).pop(area);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), text = Theme.of(context).textTheme;
    final found = searchOwnDataAreas(_typed);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.t('mealPickArea'), style: text.titleLarge),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('own-area-search'),
                    onChanged: (value) => setState(() => _typed = value),
                    onSubmitted: (_) {
                      if (found.length == 1) _pick(found.single.$2);
                    },
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: l.t('areaSearch'),
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _typed.trim().isEmpty
                  ? ListView(
                      key: const Key('own-area-sheet'),
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [
                        for (final (state, areas) in [
                          (widget.open, ownDataAreasByState[widget.open]!),
                          for (final e in ownDataAreasByState.entries)
                            if (e.key != widget.open) (e.key, e.value),
                        ])
                          ExpansionTile(
                            key: ValueKey('own-area-state-$state'),
                            initiallyExpanded: state == widget.open,
                            shape: const Border(),
                            collapsedShape: const Border(),
                            expandedAlignment: Alignment.centerLeft,
                            expandedCrossAxisAlignment:
                                CrossAxisAlignment.start,
                            childrenPadding:
                                const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            title: Text(
                              '$state (${areas.length})',
                              style: text.titleMedium,
                            ),
                            children: [
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final area in areas)
                                    ActionChip(
                                      key: ValueKey('own-area-pick-${area.$1}'),
                                      label: Text(area.$1),
                                      onPressed: () => _pick(area),
                                    ),
                                ],
                              ),
                            ],
                          ),
                      ],
                    )
                  : found.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            l.t('areaNone'),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.builder(
                          key: const Key('own-area-found'),
                          padding: const EdgeInsets.only(bottom: 24),
                          itemCount: found.length,
                          itemBuilder: (context, i) => ListTile(
                            key: ValueKey('own-area-found-${found[i].$2.$1}'),
                            leading: const Icon(Icons.place_outlined),
                            title: Text(found[i].$2.$1),
                            subtitle: Text(found[i].$1),
                            onTap: () => _pick(found[i].$2),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
