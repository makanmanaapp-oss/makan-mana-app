import assert from "node:assert/strict";
import {test} from "node:test";
import {place} from "./fixtures";
import {buildRecommendationContext} from "../recommendationContext";
import {scoreCandidateV2} from "../scoringModel";
import {rankUnified} from "../unifiedRanking";

test("a cheap drink cannot make a merchant's expensive meal fit the budget", () => {
  const ctx = buildRecommendationContext({uid: "budget", budgetMax: 10});
  const expensive = place({menuItems: [
    {name: "Drink", price: 1, available: true, section: "minuman"},
    {name: "Meal", price: 30, available: true, section: "makanan"},
  ]});
  const affordable = place({menuItems: [{name: "Meal", price: 8, available: true, section: "makanan"}]});
  assert.ok(scoreCandidateV2(expensive, ctx).components.budget < scoreCandidateV2(affordable, ctx).components.budget);
});

test("merchant halal confidence requires explicit evidence even with a Malay restaurant name", () => {
  const ctx = buildRecommendationContext({uid: "halal", halalPreference: true});
  const unknown = scoreCandidateV2(place({name: "Restoran Muslim Nasi Melayu", cuisine: "malay"}), ctx);
  const verified = scoreCandidateV2(place({halalStatus: "halal_certified"}), ctx);
  assert.ok(unknown.negativeSignals.includes("halal_status_unknown"));
  assert.ok(verified.components.halalConfidence > unknown.components.halalConfidence);
  assert.ok(!verified.negativeSignals.includes("halal_status_unknown"));
});

test("published allergen evidence excludes an otherwise high-scoring merchant", () => {
  const ctx = buildRecommendationContext({uid: "allergen", allergies: ["kacang"]});
  const result = rankUnified([
    place({placeId: "conflict", name: "Generic restaurant", rating: 5, allergenReported: ["peanut"]}),
    place({placeId: "other", rating: 2}),
  ], ctx);
  assert.deepEqual(result.ranked.map((p) => p.placeId), ["other"]);
});

test("a vegan requirement excludes unknown diet evidence while admitting a reported vegan outlet", () => {
  const ctx = buildRecommendationContext({uid: "vegan", dietTypes: ["vegan"]});
  const result = rankUnified([
    place({placeId: "unknown", cuisine: "healthy", rating: 5}),
    place({placeId: "vegan", dietaryReported: ["vegan"], rating: 2}),
  ], ctx);
  assert.deepEqual(result.ranked.map((p) => p.placeId), ["vegan"]);
});
