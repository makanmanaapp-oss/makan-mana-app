/**
 * Kedai daripada pangkalan data MakanMana sendiri (TULEN, tiada I/O).
 *
 * Kedai yang belum disemak mempunyai ID `src-…`. Ia tidak pernah diberi ID
 * kanonikal, status halal atau harga: aplikasi melabelkannya "Belum disahkan".
 */
import {PlaceCandidate} from "../../types/place";
import {buildMasterRegistryCandidate} from "./canonical/masterRegistryCandidate";

export const OWN_SHOP_SOURCE = "own_supabase";
const UNVERIFIED_PREFIX = "src-";

export function isUnverifiedShopId(id: string): boolean {
  return id.startsWith(UNVERIFIED_PREFIX);
}

/** Label kategori kita -> perkataan yang digunakan oleh pilihan selera, mood dan
 * penapis alahan. Untuk padanan sahaja; tidak pernah dipaparkan. */
const CATEGORY_WORDS: Record<string, string> = {
  "Kafe": "cafe", "Kopi": "cafe", "Masakan Malaysia": "melayu", "Mi": "noodle", "Sup": "soup",
  "Barat": "western", "Itali": "western pasta", "Burger": "western", "Pizza": "western cheese", "Stik": "western steak",
  "Sandwic": "western bread", "Makanan laut": "seafood", "Aiskrim": "dessert dairy", "Pencuci mulut": "dessert",
  "Teh susu": "milk", "Jus": "juice", "Bakar-bakar": "bbq grill", "Donat": "bakery", "Ayam": "chicken",
  "Makanan segera": "fast food", "Bufet": "buffet",
};

const text = (v: unknown): string => typeof v === "string" ? v.trim() : "";

/** Baris `own_data_nearby_v1` -> calon. Baris yang tidak lengkap dibuang. */
export function ownShopCandidate(value: unknown): PlaceCandidate | null {
  if (!value || typeof value !== "object") return null;
  const row = value as Record<string, unknown>;
  const id = text(row.canonical_place_id), name = text(row.display_name), branch = text(row.branch_name);
  const {latitude, longitude, distance_m: metres} = row;
  if (!/^[A-Za-z0-9_-]{1,200}$/.test(id) || !name || typeof latitude !== "number" || typeof longitude !== "number") return null;
  const category = text(row.primary_category);
  const candidate = buildMasterRegistryCandidate({
    canonicalPlaceId: id, name: branch && !name.includes(branch) ? `${name} (${branch})` : name,
    address: text(row.address), latitude, longitude, primaryCategory: category,
    priceRange: row.price_range, businessStatus: row.business_status,
  });
  candidate.distanceKm = typeof metres === "number" ? Math.round(metres / 100) / 10 : 0;
  candidate.halalStatus = text(row.halal_status) || "unknown";
  candidate.searchTerms = [text(row.search_terms), CATEGORY_WORDS[category]].filter(Boolean).join(" ");
  if (row.review_state !== "reviewed" || isUnverifiedShopId(id)) {
    delete candidate.canonicalPlaceId;
    delete candidate.dataSource;
    candidate.halalStatus = "unknown";
    candidate.priceLevel = 0;
  }
  return candidate;
}

/** Kedai yang telah disemak dahulu; susunan lain dikekalkan. */
export function reviewedFirst(places: readonly PlaceCandidate[]): PlaceCandidate[] {
  return [...places.filter((p) => !isUnverifiedShopId(p.placeId)), ...places.filter((p) => isUnverifiedShopId(p.placeId))];
}

/** Diet vegan/vegetarian ialah syarat keras, jadi cari kedai itu terus dan bukan
 * berharap ia ada antara kedai terdekat. */
export function dietSearchTerm(profile: Record<string, unknown>): string {
  const diets = (Array.isArray(profile.dietTypes) && profile.dietTypes.length > 0 ? profile.dietTypes : [profile.dietType])
    .map((d) => text(d).toLowerCase());
  return diets.includes("vegan") ? "vegan" : diets.includes("vegetarian") ? "vegetarian" : "";
}
