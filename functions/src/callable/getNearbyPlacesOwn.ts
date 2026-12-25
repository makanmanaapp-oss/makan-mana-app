import {onCall} from "firebase-functions/v2/https";
import {logger} from "firebase-functions/v2";

import {db} from "../config/firebase";
import {applyCuisineDiversity, paginateRanked} from "../domain/algorithm2/sessionEngine";
import {rankUnified} from "../domain/algorithm2/unifiedRanking";
import {dietSearchTerm, OWN_SHOP_SOURCE, reviewedFirst} from "../domain/places/ownShop";
import {buildRecCtxFromHydration} from "../services/recommendationContextBuilder";
import {fetchOwnShops} from "../services/ownShopService";
import {PlaceCandidate} from "../types/place";
import {requireActiveAuth} from "../utils/requireActiveAuth";

/** Had pertanyaan pangkalan data; peta menunjukkan selebihnya. */
const POOL = 300;
const PAGE = 12;

/**
 * Senarai Home, Explore dan carian, terus daripada Supabase MakanMana.
 *
 * Kontrak jawapan sama seperti `getNearbyPlaces`. Kedai yang telah disemak
 * didahulukan; carian mengikut padanan nama dan jarak, bukan pemarkahan.
 */
export const getNearbyPlacesOwn = onCall(async (request) => {
  const uid = await requireActiveAuth(request);
  const input = (request.data ?? {}) as Record<string, unknown>;
  const {lat, lng} = input;
  const query = typeof input.query === "string" ? input.query.trim().slice(0, 80) : "";
  const none = {source: OWN_SHOP_SOURCE, places: [], nextCursor: null, endOfResults: true, poolSize: 0};
  const located = typeof lat === "number" && Math.abs(lat) <= 89 && typeof lng === "number" && Math.abs(lng) <= 180;
  if (!located && query.length < 2) {
    return {...none, status: "PLACES_UNAVAILABLE", reason: "location_unavailable", retryable: true};
  }
  const radius = typeof input.radius === "number" && Number.isFinite(input.radius) ? input.radius : 3000;
  const radiusMeters = Math.min(50000, Math.max(100, radius));
  const origin = located ? {lat, lng} : {};

  const [profile, brain, fitness, meals] = await Promise.all([
    db.collection("user_profiles").doc(uid).get(),
    db.collection("user_brain_profiles").doc(uid).get(),
    db.collection("fitness_profiles").doc(uid).get(),
    db.collection("users").doc(uid).collection("meals").orderBy("mealTime", "desc").limit(5).get(),
  ]);
  let candidates: PlaceCandidate[];
  try {
    const term = query || dietSearchTerm(profile.data() ?? {});
    candidates = located ? await fetchOwnShops({...origin, radiusMeters, limit: POOL, term}) : [];
    // Tiada di sekitar sini: cari di semua kawasan, cth. "Puncak Alam".
    if (candidates.length === 0 && query.length >= 2) {
      candidates = await fetchOwnShops({...origin, limit: POOL, term: query});
    }
  } catch (error) {
    // Gangguan pangkalan data BUKAN "tiada hasil".
    logger.error("getNearbyPlacesOwn.unavailable", {error: error instanceof Error ? error.message : "unknown"});
    return {...none, status: "PLACES_UNAVAILABLE", reason: "provider_error", retryable: true};
  }

  const context = buildRecCtxFromHydration({
    uid, plan: "free", language: typeof input.languageCode === "string" ? input.languageCode : "ms",
    lat: located ? lat : null, lng: located ? lng : null, radiusMeters, mood: null,
    localHour: (new Date().getUTCHours() + 8) % 24,
    profile: profile.data() ?? {}, brain: brain.data() ?? {}, fitness: fitness.data() ?? {},
    meals: meals.docs.map((d) => d.data()),
  });
  // Semakan halal, alahan dan diet pengguna berlaku di sini.
  let ranked = rankUnified(candidates, context, {excludeClosed: false}).ranked;
  if (query) {
    const order = new Map(candidates.map((p, i) => [p.placeId, i]));
    ranked.sort((a, b) => order.get(a.placeId)! - order.get(b.placeId)!);
  } else {
    ranked = reviewedFirst(applyCuisineDiversity(ranked, {cuisineCap: 2, window: 24}));
  }
  if (ranked.length === 0) return {...none, status: "OK_EMPTY", retryable: false};
  const cursor = typeof input.cursor === "number" && Number.isFinite(input.cursor) ? Math.max(0, Math.floor(input.cursor)) : 0;
  const page = paginateRanked(ranked, cursor, PAGE);
  return {
    status: "OK", source: OWN_SHOP_SOURCE, places: page.pageItems,
    nextCursor: page.nextCursor, endOfResults: page.endOfResults, poolSize: ranked.length,
  };
});
