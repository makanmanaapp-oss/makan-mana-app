import {decideEgress} from "../domain/security/egressGuard";
import {ownShopCandidate} from "../domain/places/ownShop";
import {PlaceCandidate} from "../types/place";

const TIMEOUT_MS = 8000;

export interface OwnShopQuery {
  lat?: number;
  lng?: number;
  /** Tiada = tiada had jarak; memerlukan `term`. */
  radiusMeters?: number;
  limit: number;
  term?: string;
  /** Separuh kedai terdekat, separuh lagi dipilih mengikut benih ini. */
  seed?: string;
}

/**
 * Baca kedai terus daripada Supabase MakanMana (baca sahaja, kunci awam yang
 * sama seperti peta). Gangguan melontar ralat; ia tidak pernah menjadi "tiada kedai".
 */
export async function fetchOwnShops(query: OwnShopQuery): Promise<PlaceCandidate[]> {
  const origin = process.env.OWN_DATA_URL ?? "";
  const key = process.env.OWN_DATA_PUBLISHABLE_KEY ?? "";
  if (!origin || !/^sb_publishable_[\w-]+$/.test(key)) throw new Error("own_shops_not_configured");
  const url = new URL("/rest/v1/rpc/own_data_nearby_v1", origin).toString();
  const egress = decideEgress({kind: "control_center_api", destination: url});
  if (!egress.allowed) throw new Error(egress.reason);
  const response = await fetch(url, {
    method: "POST",
    redirect: "error",
    headers: {"apikey": key, "content-type": "application/json"},
    body: JSON.stringify({
      p_lat: query.lat ?? null, p_lng: query.lng ?? null, p_radius_m: query.radiusMeters ?? null,
      p_limit: query.limit, p_term: (query.term ?? "").slice(0, 80), p_seed: query.seed ?? null,
    }),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (!response.ok) throw new Error(`own_shops_unavailable_${response.status}`);
  const rows: unknown = await response.json();
  if (!Array.isArray(rows)) throw new Error("own_shops_invalid_response");
  return rows.map(ownShopCandidate).filter((p): p is PlaceCandidate => p !== null);
}
