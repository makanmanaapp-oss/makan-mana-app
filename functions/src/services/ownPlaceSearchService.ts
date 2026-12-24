/**
 * Carian teks merentas SEMUA kedai MakanMana yang diterbitkan (I/O baca sahaja).
 *
 * Digunakan apabila kawasan pengguna tiada padanan, atau apabila lokasi tidak
 * diketahui (cth. menaip "Puncak Alam"). Sumbernya sama dengan cadangan:
 * penerbitan Master Registry yang sah pada saat ini.
 */
import {searchCanonicalCandidates} from "../domain/places/canonical/canonicalCandidatePool";
import {ownPlacesOnly} from "../domain/places/ownPlaceSource";
import {PlaceCandidate} from "../types/place";
import {prepareRecommendationSource} from "./recommendationSourceService";

/** Separuh lilitan bumi: tiada penapis jarak. */
const EVERYWHERE_METERS = 20_100_000;
const MAX_REGISTRY = 4000;
const MAX_RESULTS = 60;

export async function searchOwnPlaces(
  input: {query: string; lat?: number; lng?: number; now: number},
): Promise<PlaceCandidate[]> {
  if (!input.query.trim()) return [];
  const hasOrigin = Number.isFinite(input.lat) && Number.isFinite(input.lng);
  const source = await prepareRecommendationSource(
    [],
    {lat: hasOrigin ? input.lat! : 0, lng: hasOrigin ? input.lng! : 0, radiusMeters: EVERYWHERE_METERS},
    input.now, true, MAX_REGISTRY,
  );
  return searchCanonicalCandidates(ownPlacesOnly(source.candidates), input.query)
    .slice(0, MAX_RESULTS)
    // Tanpa lokasi pengguna jangan reka jarak; UI menyembunyikan jarak 0.
    .map((p) => hasOrigin ? {...p, distanceKm: Math.round(p.distanceKm * 10) / 10} : {...p, distanceKm: 0});
}
