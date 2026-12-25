import assert from "node:assert/strict";
import {test} from "node:test";
import {dietSearchTerm, isUnverifiedShopId, ownShopCandidate, reviewedFirst} from "../ownShop";
import {hasAllergyConflict, hasExplicitNonHalal} from "../../algorithm2/safetyFilter";
import {rankUnified} from "../../algorithm2/unifiedRanking";
import {buildRecommendationContext} from "../../algorithm2/recommendationContext";
import type {PlaceCandidate} from "../../../types/place";

const ID = "src-00000000-0000-4000-8000-000000000001";
const row = (extra: Record<string, unknown> = {}) => ({
  canonical_place_id: ID, display_name: "Kedai Satu", branch_name: null, address: "No 1, Shah Alam",
  latitude: 3.1, longitude: 101.6, primary_category: "Kafe", search_terms: "cafe", price_range: null,
  halal_status: "unknown", business_status: "active", review_state: "source", distance_m: 1249, ...extra,
});
const shop = (extra: Record<string, unknown> = {}) => ownShopCandidate(row(extra)) as PlaceCandidate;

test("an unverified shop never gains an identity, halal status or price", () => {
  const p = shop({halal_status: "verified_halal", price_range: "budget"});
  assert.equal(p.canonicalPlaceId, undefined);
  assert.equal(p.dataSource, undefined);
  assert.equal(p.halalStatus, "unknown");
  assert.equal(p.priceLevel, 0);
  assert.equal(p.rating, 0);
  assert.equal(p.openingPeriods, null);
  assert.equal(p.distanceKm, 1.2);
  assert.equal(p.cuisine, "Kafe");
  assert.ok(isUnverifiedShopId(p.placeId));
});

test("a reviewed shop keeps its published facts", () => {
  const p = shop({canonical_place_id: "CCM-1", review_state: "reviewed", halal_status: "muslim_owned", price_range: "mid", branch_name: "Seksyen 7"});
  assert.equal(p.canonicalPlaceId, "CCM-1");
  assert.equal(p.halalStatus, "muslim_owned");
  assert.equal(p.priceLevel, 2);
  assert.equal(p.name, "Kedai Satu (Seksyen 7)");
  assert.equal(shop({canonical_place_id: "CCM-1", review_state: "reviewed", business_status: "temporarily_closed"}).isOpen, false);
});

test("incomplete rows are dropped", () => {
  for (const bad of [null, "x", row({display_name: " "}), row({latitude: null}), row({canonical_place_id: "a/b"})]) {
    assert.equal(ownShopCandidate(bad), null);
  }
});

test("reviewed shops come first and the rest keep their order", () => {
  const ids = ["src-a", "CCM-1", "src-b", "CCM-2"].map((id) => ({placeId: id}) as PlaceCandidate);
  assert.deepEqual(reviewedFirst(ids).map((p) => p.placeId), ["CCM-1", "CCM-2", "src-a", "src-b"]);
});

test("a hard diet becomes the search, other diets do not", () => {
  assert.equal(dietSearchTerm({dietTypes: ["vegan", "vegetarian"]}), "vegan");
  assert.equal(dietSearchTerm({dietType: "Vegetarian"}), "vegetarian");
  assert.equal(dietSearchTerm({dietTypes: ["keto"]}), "");
  assert.equal(dietSearchTerm({}), "");
});

test("clearly non-halal names are caught without punishing ordinary names", () => {
  for (const name of ["Yap Chuan Bah Kut Teh", "Restoran Keong Kee Bakuteh", "Old Town 猪杂粥", "聚华肉骨茶", "Porkville",
    "KL仔烧腊店", "Cheers Pub & Bistro", "Siew Yoke Rice", "Kedai Non Halal", "Ham & Cheese"]) {
    assert.ok(hasExplicitNonHalal(shop({display_name: name})), name);
  }
  for (const name of ["Ilham Nasi Kukus", "Al-Sham Arabian Cuisine", "Nasi Ayam Hisham", "AeonBig Bkt Rimau",
    "Warung Pak Din (No Pork No Lard)", "Pork-Free Ramen", "Public Bank Cafe", "Kopitiam Babilon"]) {
    assert.ok(!hasExplicitNonHalal(shop({display_name: name})), name);
  }
  assert.ok(hasExplicitNonHalal(shop({canonical_place_id: "CCM-1", review_state: "reviewed", halal_status: "not_halal"})));
});

test("category words feed allergy, taste and mood matching only", () => {
  const seafood = shop({primary_category: "Makanan laut", search_terms: ""});
  assert.ok(hasAllergyConflict(seafood, ["seafood"]));
  assert.equal(seafood.cuisine, "Makanan laut");
  const ctx = buildRecommendationContext({uid: "u", plan: "free", language: "ms", latitude: 3.1, longitude: 101.6,
    radiusMeters: 3000, timeSegment: "lunch", selectedMood: null, favouriteCuisines: ["cafe"], halalPreference: true} as never);
  const {ranked} = rankUnified([shop({primary_category: "Cina", search_terms: "chinese restaurant", canonical_place_id: "src-2"}),
    shop({display_name: "Restoran Melayu Nasi Muslim"})], ctx);
  assert.equal(ranked[0].placeId, ID);
  assert.ok(ranked[0].matchReasonKeys.includes("matchesFavourite"));
  for (const p of ranked) {
    assert.ok(!p.matchReasonKeys.includes("halalFriendly"), "never a halal claim for an unverified shop");
    assert.ok(p.negativeSignals?.includes("halal_status_unknown"));
  }
});
