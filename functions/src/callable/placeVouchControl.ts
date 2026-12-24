import {HttpsError, onCall} from "firebase-functions/v2/https";

import {db, FieldValue} from "../config/firebase";
import {normalizeCanonicalPlaceId} from "../domain/restaurantEngagement/identity";
import {applyVouch, parseVouchInput, readVouchStats, storedVouch} from "../domain/restaurantEngagement/placeVouch";
import {restaurantFollowDocId} from "../domain/restaurantEngagement/restaurantFollow";
import {resolveCanonicalRestaurantPlaceId, resolveProvenCanonicalRestaurantPlaceId} from "../services/restaurantProfileV2ReadService";
import {requireActiveAuth} from "../utils/requireActiveAuth";

/**
 * Syor / tidak syor satu kedai MakanMana.
 *
 * Undi individu (`place_vouches`) peribadi kepada pengundi; hanya jumlah
 * (`place_vouch_stats`) boleh dibaca orang lain. Undi dan jumlah berubah dalam
 * transaksi yang sama, jadi ketukan berganda tidak boleh mengira dua kali.
 */
export const setPlaceVouch = onCall(async (request) => {
  const uid = await requireActiveAuth(request);
  const requested = normalizeCanonicalPlaceId((request.data as Record<string, unknown>)?.canonicalPlaceId);
  if (!requested) throw new HttpsError("invalid-argument", "canonical_place_id_required");
  const input = parseVouchInput(request.data);
  if (!input) throw new HttpsError("invalid-argument", "invalid_vouch");

  // Undi baharu memerlukan kedai yang sah; membuang undi sendiri sentiasa boleh.
  const canonicalPlaceId = input.kind === "set"
    ? await resolveProvenCanonicalRestaurantPlaceId(requested)
    : await resolveCanonicalRestaurantPlaceId(requested);
  if (!canonicalPlaceId) throw new HttpsError("not-found", "place_not_found");

  const vouchRef = db.collection("place_vouches").doc(restaurantFollowDocId(uid, canonicalPlaceId));
  const statsRef = db.collection("place_vouch_stats").doc(canonicalPlaceId);
  const next = input.kind === "set" ? input.vouch : null;
  const stats = await db.runTransaction(async (tx) => {
    const [vouchSnap, statsSnap] = await Promise.all([tx.get(vouchRef), tx.get(statsRef)]);
    const previous = storedVouch(vouchSnap.data());
    const updated = applyVouch(readVouchStats(statsSnap.data()), previous, next);
    if (next) {
      tx.set(vouchRef, {uid, canonicalPlaceId, ...next, updatedAt: FieldValue.serverTimestamp()});
    } else if (vouchSnap.exists) {
      tx.delete(vouchRef);
    }
    if (next || previous) {
      tx.set(statsRef, {canonicalPlaceId, ...updated, updatedAt: FieldValue.serverTimestamp()});
    }
    return updated;
  });
  return {status: "OK", canonicalPlaceId, vouch: next, stats};
});
