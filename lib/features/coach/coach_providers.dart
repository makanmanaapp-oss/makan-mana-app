import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../suggestions/taste_engine.dart';
import '../taste/taste_compat.dart';
import 'dish_advisor.dart';

/// Alahan, diet dan makanan yang tidak disukai daripada Profil Makanan.
final foodLimitsProvider = Provider<FoodLimits>((ref) {
  final saved = ref.watch(loadedUserProfileProvider).valueOrNull;
  final (allergies, diet, dislikes, avoided) =
      ref.watch(makanManaUserContextProvider.select((c) => (
            c.allergies.join('\n'),
            c.dietType,
            c.dislikedFoods.join('\n'),
            c.avoidedCuisines.join('\n'),
          )));
  return FoodLimits(
    allergies: FoodLimits.clean([
      ...allergies.split('\n'),
      ...?saved?.allergies,
      for (final e in saved?.allergyEntries ?? const <Map<String, dynamic>>[])
        '${e['id'] ?? ''}',
    ]),
    diets: FoodLimits.clean([
      canonicalDietId(saved?.dietType ?? diet),
      ...?saved?.dietaryPatternIds,
    ]),
    dislikes: FoodLimits.clean(dislikes.split('\n')),
    avoidedCuisines: FoodLimits.clean([
      ...avoided.split('\n'),
      ...?saved?.avoidedCuisineIds,
    ]),
  );
});

/// Kedai sendiri yang dekat dan sesuai, bersama jenis makanannya. Gagal atau
/// tiada lokasi: senarai kosong, kerana kedai hanya tambahan kepada nasihat.
final coachShopsProvider = FutureProvider.autoDispose<List<CoachShop>>(
    (ref) async {
  if (ref.watch(ownTasteProvider)) {
    // Dibaca semula bersama Home apabila lokasi atau selera berubah.
    ref.watch(nearbyPlacesProvider);
    try {
      return await ref.read(tasteEngineProvider).nearbyWithTags(limit: 80);
    } catch (_) {
      return const [];
    }
  }
  final places = ref.watch(nearbyPlacesProvider).valueOrNull?.places ?? const [];
  return [
    for (final p in places)
      (
        place: p,
        tags: p.cuisine.toLowerCase().split(RegExp('[^a-z_]+')).toSet(),
      )
  ];
});
