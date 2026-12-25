import {HttpsError, onCall} from "firebase-functions/v2/https";

import {isUnverifiedShopId} from "../domain/places/ownShop";
import {fetchOwnShops} from "../services/ownShopService";
import {searchOwnPlaces} from "../services/ownPlaceSearchService";
import {requireActiveAuth} from "../utils/requireActiveAuth";

const MAX_RESULTS = 8;

/**
 * Carian tempat untuk check-in: kedai MakanMana yang diterbitkan sahaja. Tiada
 * padanan bermakna senarai kosong; composer menawarkan tempat manual sendiri.
 */
export const searchCheckinPlaces = onCall(async (request) => {
  await requireActiveAuth(request);
  const raw = (request.data as Record<string, unknown> | undefined)?.query;
  const query = typeof raw === "string" ? raw.trim() : "";
  if (query.length < 2) return {places: []};
  if (query.length > 120) throw new HttpsError("invalid-argument", "Carian terlalu panjang.");
  const matches = await searchOwnPlaces({query, now: Date.now()});
  return {places: matches.slice(0, MAX_RESULTS).map((p) => ({
    placeId: p.canonicalPlaceId,
    providerPlaceId: null,
    provider: "makanmana",
    name: p.name,
    areaLabel: p.address,
    address: p.address,
    lat: p.lat ?? null,
    lng: p.lng ?? null,
    source: "makanmana_shared",
    verified: true,
    isManual: false,
  }))};
});

/** Carian yang sama, terus daripada Supabase. Kedai yang belum disemak ditanda
 * jelas dan tidak dipautkan sebagai kedai yang disahkan. */
export const searchCheckinPlacesOwn = onCall(async (request) => {
  await requireActiveAuth(request);
  const raw = (request.data as Record<string, unknown> | undefined)?.query;
  const query = typeof raw === "string" ? raw.trim() : "";
  if (query.length < 2) return {places: []};
  if (query.length > 80) throw new HttpsError("invalid-argument", "Carian terlalu panjang.");
  let matches;
  try {
    matches = await fetchOwnShops({term: query, limit: MAX_RESULTS});
  } catch {
    throw new HttpsError("unavailable", "Carian kedai tidak tersedia. Cuba lagi.");
  }
  return {places: matches.map((p) => ({
    placeId: p.placeId,
    providerPlaceId: null,
    provider: "makanmana",
    name: p.name,
    areaLabel: p.address,
    address: p.address,
    lat: p.lat ?? null,
    lng: p.lng ?? null,
    source: "makanmana_shared",
    verified: !isUnverifiedShopId(p.placeId),
    isManual: false,
  }))};
});
