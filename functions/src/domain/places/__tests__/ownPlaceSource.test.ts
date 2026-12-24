import {strict as assert} from "node:assert";
import {readdirSync, readFileSync} from "node:fs";
import {join, resolve} from "node:path";
import {test} from "node:test";

import {buildMasterRegistryCandidate} from "../canonical/masterRegistryCandidate";
import {isExternalProviderMedia, ownPlacesOnly} from "../ownPlaceSource";
import type {PlaceCandidate} from "../../../types/place";

const row = (over: Partial<PlaceCandidate>): PlaceCandidate => ({
  placeId: "PLC-1", canonicalPlaceId: "PLC-1", name: "Kedai", cuisine: "Melayu", emoji: "🍛",
  rating: 0, userRatingCount: 0, priceLevel: 0, distanceKm: 0, isOpen: true, address: "",
  matchScore: 0, matchReasonKeys: [], priceEstimate: "", ...over,
});

test("calon pembekal luar tanpa ID kanonikal tidak pernah disajikan", () => {
  const out = ownPlacesOnly([
    row({}), row({placeId: "ChIJ_x", canonicalPlaceId: undefined}), row({placeId: "ChIJ_y", canonicalPlaceId: "  "}),
  ]);
  assert.deepEqual(out.map((p) => p.placeId), ["PLC-1"]);
});

test("foto pembekal luar dibuang, foto sendiri dikekalkan", () => {
  const own = "https://firebasestorage.googleapis.com/v0/b/makanmana/o/a.jpg";
  assert.equal(ownPlacesOnly([row({photoUrl: "https://lh3.googleusercontent.com/places/a"})])[0].photoUrl, null);
  assert.equal(ownPlacesOnly([row({photoUrl: own})])[0].photoUrl, own);
  assert.equal(isExternalProviderMedia("https://evilgoogleusercontent.com/a"), false);
  assert.equal(isExternalProviderMedia("bukan url"), false);
  assert.equal(isExternalProviderMedia(null), false);
  assert.equal(buildMasterRegistryCandidate({
    canonicalPlaceId: "PLC-1", name: "Kedai", latitude: 3, longitude: 101,
    coverImageUrl: "https://lh3.googleusercontent.com/p/x",
  }).photoUrl, null);
});

test("tiada kod pelayan memanggil Google Places atau memegang kunci Maps", () => {
  const files = (dir: string): string[] => readdirSync(dir, {withFileTypes: true}).flatMap((e) =>
    e.isDirectory() ? (e.name === "__tests__" ? [] : files(join(dir, e.name))) :
      e.name.endsWith(".ts") ? [join(dir, e.name)] : []);
  const roots = ["src", "scripts"].map((d) => resolve(process.cwd(), d));
  const all = roots.flatMap(files);
  assert.ok(all.length > 100, "sapuan tidak menemui sumber");
  const offenders = all.filter((f) => !f.endsWith("ownPlaceSource.ts") &&
    /places\.googleapis\.com|maps\.googleapis\.com|GOOGLE_MAPS_API_KEY/.test(readFileSync(f, "utf8")));
  assert.deepEqual(offenders, []);
});
