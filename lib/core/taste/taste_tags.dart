/// Tag kedai yang dikira oleh pangkalan data (`own_data_taste_tags_v1`).
library;

import '../../features/taste/taste_taxonomy.dart';

/// Jenis masakan: ID yang sama dengan pilihan dalam Profil Citarasa.
final Set<String> kKindTags = {
  for (final c in kAllCuisines) c.id,
  'vegetarian',
  'vegan',
};

/// Sifat makanan dan kedai yang boleh dipelajari daripada leretan.
const kTraitTags = {
  'spicy', 'soupy', 'noodles', 'rice', 'grilled', 'fried', 'sweet', 'sour', //
  'creamy', 'light', 'heavy', 'coffee', 'drinks', 'snacks', 'cheap', 'pricey',
};

bool isTasteTag(String tag) =>
    kKindTags.contains(tag) || kTraitTags.contains(tag);

/// Jenis yang hampir sama. Suka satu bermakna sebahagian suka yang lain.
const Map<String, Set<String>> kRelatedKinds = {
  'malaysian_chinese': {'chinese', 'hainanese', 'cantonese'},
  'chinese': {'malaysian_chinese', 'cantonese', 'sichuan', 'hong_kong'},
  'cantonese': {'chinese', 'hong_kong'},
  'hong_kong': {'cantonese', 'chinese'},
  'sichuan': {'chinese'},
  'hainanese': {'malaysian_chinese'},
  'taiwanese': {'chinese'},
  'mamak': {'indian_muslim'},
  'indian_muslim': {'mamak'},
  'indian': {'mamak'},
  'indonesian': {'ayam_gepuk', 'padang'},
  'ayam_gepuk': {'indonesian'},
  'padang': {'minang', 'indonesian'},
  'minang': {'padang', 'malay'},
  'kelantan': {'malay'},
  'terengganu': {'malay'},
  'johor': {'malay'},
  'penang': {'mamak'},
  'arab': {'middle_eastern'},
  'middle_eastern': {'arab', 'turkish', 'lebanese', 'persian'},
  'turkish': {'middle_eastern'},
  'western': {'american', 'italian'},
  'american': {'western', 'fast_food'},
  'fast_food': {'american'},
  'cafe': {'bakery', 'dessert'},
  'bakery': {'pastry', 'dessert'},
  'pastry': {'bakery'},
  'dessert': {'bakery', 'pastry'},
  'healthy_food': {'vegetarian'},
  'street_food': {'malay'},
};

/// Alahan dalam profil -> tag kedai yang mesti dielakkan. ID lama juga ada.
/// Alahan yang tiada di sini tidak dapat dinilai daripada nama kedai.
const Map<String, Set<String>> kAllergyTags = {
  'peanuts': {'has_nuts'},
  'peanut': {'has_nuts'},
  'kacang': {'has_nuts'},
  'tree_nuts': {'has_nuts'},
  'dairy': {'has_dairy'},
  'lactose': {'has_dairy'},
  'susu': {'has_dairy'},
  'eggs': {'has_egg'},
  'egg': {'has_egg'},
  'telur': {'has_egg'},
  'fish': {'has_fish'},
  'fish_sauce': {'has_fish', 'thai', 'vietnamese'},
  'seafood': {'has_fish', 'has_shellfish', 'seafood'},
  'shrimp': {'has_shellfish'},
  'udang': {'has_shellfish'},
  'crab': {'has_shellfish'},
  'squid': {'has_shellfish'},
  'shellfish': {'has_shellfish'},
  'belacan': {'has_shellfish'},
  'wheat': {'has_gluten'},
  'gluten': {'has_gluten'},
  'coconut_milk': {'has_coconut'},
  'chilli': {'spicy'},
  'spicy_food': {'spicy'},
  'oily_food': {'fried'},
};
