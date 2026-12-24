/**
 * AreaCandidatePool (I/O) — DATA MAKANMANA SAHAJA.
 *
 * Membaca `area_place_cache/{cellId}`, yang diisi oleh penerbitan Control
 * Center (masterPlaceAdminBridge). Tiada pembekal luar dipanggil dan modul ini
 * tidak menulis apa-apa. Calon pembekal yang tertinggal dalam sel lama ditapis
 * oleh `ownPlacesOnly`.
 *
 * Ralat bacaan DILONTAR, bukan ditukar kepada senarai kosong: pemanggil mesti
 * boleh membezakan "tiada kedai di sini" daripada "pangkalan data gagal".
 */
import {db} from "../config/firebase";
import {PlaceCandidate} from "../types/place";
import {dedupeCanonicalCandidates} from "../domain/places/canonical/canonicalCandidatePool";
import {isOpenAtMalaysia} from "../domain/places/canonical/masterRegistryCandidate";
import {ownPlacesOnly} from "../domain/places/ownPlaceSource";
import {
  AreaCandidatePool,
  AreaPlace,
  buildAreaCandidatePool,
  enumerateCellsForRadius,
} from "../domain/places/coverage/areaCandidatePool";

const C_AREA = "area_place_cache";

export interface AreaPoolRequest {
  lat: number;
  lng: number;
  radiusMeters: number;
  now: number;
}

function toAreaPlace(candidate: PlaceCandidate, now: number): AreaPlace | null {
  const {lat, lng} = candidate;
  if (typeof lat !== "number" || typeof lng !== "number" ||
      !Number.isFinite(lat) || !Number.isFinite(lng)) return null;
  // Status buka dikira semula setiap permintaan; nilai tersimpan boleh basi.
  const fresh = candidate.openingPeriods != null
    ? {...candidate, isOpen: isOpenAtMalaysia(candidate.openingPeriods, now)}
    : candidate;
  return {
    canonicalPlaceId: fresh.canonicalPlaceId ?? null,
    placeId: fresh.placeId,
    lat,
    lng,
    status: fresh.isOpen === false ? "temporarily_closed" : "active",
    origin: "registry",
    candidate: fresh,
  };
}

export async function getAreaCandidatePool(req: AreaPoolRequest): Promise<AreaCandidatePool> {
  const cellIds = enumerateCellsForRadius(req.lat, req.lng, req.radiusMeters);
  const snapshots = await db.getAll(...cellIds.map((id) => db.collection(C_AREA).doc(id)));
  const known = new Map<string, AreaPlace>();
  let found = 0;
  for (const snapshot of snapshots) {
    if (!snapshot.exists) continue;
    found++;
    const rows = snapshot.data()?.candidates;
    if (!Array.isArray(rows)) continue;
    for (const candidate of ownPlacesOnly(rows as PlaceCandidate[])) {
      const place = toAreaPlace(candidate, req.now);
      if (place) known.set(place.canonicalPlaceId!, place);
    }
  }
  const pool = buildAreaCandidatePool({
    centerLat: req.lat, centerLng: req.lng, radiusMeters: req.radiusMeters,
    coverageCellIds: cellIds, merged: [...known.values()], knownCanonicalCount: known.size,
    freshnessStatus: found === 0 ? "UNKNOWN" : found < cellIds.length ? "PARTIAL" : "HEALTHY",
    discoveryPerformed: false, discoveryReason: "own_data_only", newlyDiscoveredCount: 0, now: req.now,
  });
  const candidates = dedupeCanonicalCandidates(pool.candidates);
  return {
    ...pool,
    candidates,
    canonicalPlaceIds: candidates.map((p) => p.canonicalPlaceId?.trim() || p.placeId),
    exactRadiusCount: candidates.length,
    activePlaceCount: candidates.filter((p) => p.isOpen).length,
  };
}
