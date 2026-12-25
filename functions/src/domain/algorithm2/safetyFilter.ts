/**
 * Algorithm 2 / Phase 2.3 — Penapis KESELAMATAN KERAS (dijalankan SEBELUM markah).
 *
 * PRINSIP: keselamatan tidak boleh dilemahkan oleh markah positif. Konflik alahan
 * yang jelas & bukti bukan-halal yang jelas MENGELUARKAN calon terus (bukan penalti
 * lembut). Data TIDAK DIKETAHUI kekal amaran lembut (tidak dikeluarkan, tidak
 * didakwa selamat).
 *
 * Modul TULEN (tiada I/O). Boleh diuji sepenuhnya.
 */
import { PlaceCandidate } from "../../types/place";
import { RecommendationUserContext } from "./recommendationContext";

/**
 * Token konflik alahan (best-effort ikut nama/cuisine). Padanan = BUKTI CUKUP
 * untuk mengeluarkan (kami pilih selamat: lebih baik keluarkan daripada berisiko).
 */
export const ALLERGY_CONFLICT_TOKENS: Record<string, string[]> = {
  seafood: ["seafood", "shellfish", "prawn", "udang", "ketam", "crab",
    "fish", "ikan", "tomyam", "tom yam", "sushi", "sashimi", "oyster", "tiram"],
  shellfish: ["shellfish", "prawn", "udang", "ketam", "crab", "oyster", "tiram", "lobster"],
  kacang: ["satay", "sate", "rojak", "kacang", "peanut", "gado", "pecal"],
  peanut: ["satay", "sate", "peanut", "kacang", "gado", "pecal"],
  telur: ["telur", "egg"],
  egg: ["telur", "egg"],
  susu: ["dairy", "cheese", "keju", "milk", "susu", "ice cream",
    "ais krim", "gelato", "creamery"],
  dairy: ["dairy", "cheese", "keju", "milk", "susu", "ice cream", "gelato", "creamery"],
  gluten: ["bakery", "bread", "roti", "noodle", "mee", "pasta",
    "ramen", "wheat", "bakeri"],
};

/** Bukti bukan-halal yang JELAS (mengeluarkan bila pengguna perlu halal).
 * Sempadan perkataan menghalang "Ilham" dan "Al-Sham" dianggap "ham". */
const NON_HALAL = new RegExp(
  "\\b(?:non|not)[ -]?halal\\b|\\bpork|\\bba[hk]? ?kut|" +
  "\\b(?:babi|bacon|ham|lard|pig|hog|char ?sie?w|char ?siu|sie?w ?yoke?|siu ?yuk|sio ?bak|lap ?cheong|" +
  "beer|wine|winery|brewery|brewing|taproom|liquor|pub)\\b|" +
  "[猪豬]|肉骨|叉[烧燒]|[烧燒][肉腊臘味]|[腊臘]味|啤酒|酒吧|五花|扣肉");
/** "No Pork No Lard" menafikan bukti itu, bukan membuktikannya. */
const PORK_FREE = /\b(?:no|non|tiada|tanpa|without)[ -]?(?:pork|lard|babi)\b|\bpork[ -]?free\b/g;

export type SafetyFilterReason =
  | "invalid"
  | "closed"
  | "allergy_conflict"
  | "diet_unverified"
  | "non_halal"
  | "suppressed_session"
  | "reject_memory"
  | "duplicate";

export interface FilteredPlace {
  placeId: string;
  reason: SafetyFilterReason;
}

export interface HardSafetyResult {
  eligible: PlaceCandidate[];
  filtered: FilteredPlace[];
  counts: Record<SafetyFilterReason, number>;
}

export interface HardSafetyOptions {
  /** ID ditindas (sesi shown/rejected + reject-memory) — dari perkhidmatan sesi. */
  suppressedIds?: Set<string>;
  rejectMemoryIds?: Set<string>;
  /** Anggap calon dengan isOpen===false sebagai TUTUP (keluarkan). */
  excludeClosed?: boolean;
}

function textOf(p: PlaceCandidate): string {
  return `${p.cuisine} ${p.searchTerms ?? ""} ${p.name}`.toLowerCase();
}

/** Adakah calon ini bercanggah dengan mana-mana alahan pengguna (bukti jelas)? */
export function hasAllergyConflict(
  p: PlaceCandidate,
  allergies: string[],
): boolean {
  if (allergies.length === 0) return false;
  const text = textOf(p);
  const canonicalAllergen = (value: string): string => {
    const normalized = value.trim().toLowerCase();
    return ({kacang: "peanut", susu: "dairy", telur: "egg", udang: "shellfish"} as Record<string, string>)[normalized] ?? normalized;
  };
  const reported = (p.allergenReported ?? []).map(canonicalAllergen);
  if (allergies.some((allergy) => reported.includes(canonicalAllergen(allergy)))) return true;
  return allergies.some((a) =>
    (ALLERGY_CONFLICT_TOKENS[a] ?? []).some((t) => text.includes(t)));
}

/** Adakah bukti bukan-halal yang JELAS? */
export function hasExplicitNonHalal(p: PlaceCandidate): boolean {
  if (["non_halal", "not_halal", "non-halal"].includes(p.halalStatus ?? "")) return true;
  return NON_HALAL.test(textOf(p).replace(PORK_FREE, " "));
}

/**
 * Penapis keras: keluarkan calon TIDAK LAYAK sebelum pemarkahan.
 * Susunan pemeriksaan: id-tak-sah → pendua → ditindas → reject-memory →
 * tutup → konflik-alahan → bukan-halal. Keselamatan (alahan/halal) sentiasa
 * mengeluarkan tanpa mengira markah positif.
 */
export function applyHardSafety(
  candidates: PlaceCandidate[],
  ctx: RecommendationUserContext,
  opts: HardSafetyOptions = {},
): HardSafetyResult {
  const suppressed = opts.suppressedIds ?? new Set<string>();
  const rejectMem = opts.rejectMemoryIds ?? new Set<string>();
  const excludeClosed = opts.excludeClosed !== false; // default true
  const eligible: PlaceCandidate[] = [];
  const filtered: FilteredPlace[] = [];
  const counts: Record<SafetyFilterReason, number> = {
    invalid: 0, closed: 0, allergy_conflict: 0, diet_unverified: 0, non_halal: 0,
    suppressed_session: 0, reject_memory: 0, duplicate: 0,
  };
  const seen = new Set<string>();

  const drop = (p: PlaceCandidate, reason: SafetyFilterReason) => {
    filtered.push({ placeId: p.placeId, reason });
    counts[reason] += 1;
  };

  for (const p of candidates) {
    // 1. ID tak sah.
    if (!p || typeof p.placeId !== "string" || p.placeId.length === 0) {
      if (p) drop(p, "invalid");
      continue;
    }
    // 7. Pendua / alias-setara (placeId ATAU canonicalPlaceId).
    const dupKey = p.canonicalPlaceId ?? p.placeId;
    if (seen.has(p.placeId) || seen.has(dupKey)) { drop(p, "duplicate"); continue; }

    // 8+9. Penindasan sesi + reject-memory 24 jam.
    if (suppressed.has(p.placeId) || (p.canonicalPlaceId && suppressed.has(p.canonicalPlaceId))) {
      drop(p, "suppressed_session"); continue;
    }
    if (rejectMem.has(p.placeId) || (p.canonicalPlaceId && rejectMem.has(p.canonicalPlaceId))) {
      drop(p, "reject_memory"); continue;
    }

    // 2/4. Tutup (tidak boleh tersenarai sebagai "tersedia"). openingPeriods===null
    // bermakna JADUAL TIDAK DIKETAHUI → dianggap buka (isOpen=true di hulu) dan
    // dikendali oleh penalti ketersediaan-tidak-diketahui dalam pemarkahan.
    if (excludeClosed && p.isOpen === false) { drop(p, "closed"); continue; }

    // 3. Konflik alahan JELAS → KELUARKAN (keselamatan tidak boleh dilemahkan).
    if (hasAllergyConflict(p, ctx.allergies)) { drop(p, "allergy_conflict"); continue; }

    // An explicit vegetarian/vegan diet is a requirement, not a positive score
    // that meat/unknown restaurants can overcome. Positive evidence comes from
    // an approved dietary tag or an explicit cuisine category, never "healthy".
    const diet = ctx.dietTypes.map((value) => value.toLowerCase());
    const evidence = [...(p.dietaryReported ?? []), p.cuisine, p.searchTerms ?? ""].join(" ").toLowerCase();
    if ((diet.includes("vegan") && !/\bvegan\b/.test(evidence)) ||
        (diet.includes("vegetarian") && !/\b(vegetarian|vegan)\b/.test(evidence))) {
      drop(p, "diet_unverified"); continue;
    }

    // 5. Bukti bukan-halal JELAS bila pengguna perlu halal → KELUARKAN.
    if (ctx.halalPreference && hasExplicitNonHalal(p)) { drop(p, "non_halal"); continue; }

    seen.add(p.placeId);
    seen.add(dupKey);
    eligible.push(p);
  }

  return { eligible, filtered, counts };
}
