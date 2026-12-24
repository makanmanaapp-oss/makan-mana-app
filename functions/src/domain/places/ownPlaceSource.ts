/**
 * Sempadan data milik MakanMana (TULEN, tiada I/O).
 *
 * MakanMana hanya menyajikan kedai daripada rangkaian data sendiri: rekod
 * Master Registry yang mempunyai ID kanonikal. Dokumen cache lama masih boleh
 * mengandungi calon pembekal luar dan URL foto pembekal; kedua-duanya ditapis
 * di sini supaya data lama tidak bocor semula ke dalam aplikasi.
 */
import {PlaceCandidate} from "../../types/place";

/** Hos media pembekal luar. Firebase Storage TIDAK termasuk: itu fail kita. */
const EXTERNAL_MEDIA_HOSTS = [
  "googleusercontent.com",
  "places.googleapis.com",
  "maps.googleapis.com",
  "maps.gstatic.com",
];

export function isExternalProviderMedia(url: unknown): boolean {
  if (typeof url !== "string" || !url.trim()) return false;
  try {
    const host = new URL(url).hostname.toLowerCase();
    return EXTERNAL_MEDIA_HOSTS.some((h) => host === h || host.endsWith(`.${h}`));
  } catch {
    return false;
  }
}

/** true hanya untuk rekod dengan identiti kanonikal MakanMana. */
export function isOwnPlace(candidate: PlaceCandidate): boolean {
  return typeof candidate.canonicalPlaceId === "string" &&
    candidate.canonicalPlaceId.trim().length > 0;
}

/** Kekalkan rekod sendiri sahaja; buang foto milik pembekal luar. */
export function ownPlacesOnly(candidates: readonly PlaceCandidate[]): PlaceCandidate[] {
  return candidates.filter(isOwnPlace).map((candidate) =>
    isExternalProviderMedia(candidate.photoUrl) ? {...candidate, photoUrl: null} : candidate);
}
