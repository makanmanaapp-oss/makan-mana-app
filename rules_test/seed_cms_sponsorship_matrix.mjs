/**
 * PUBLICATION CLOSURE — the sponsorship disclosure matrix, as real documents.
 *
 * DISPOSABLE QA FIXTURES. Refuses any project that is not `demo-`, so this can
 * never reach production CMS data. Nothing here declares a sponsorship on
 * behalf of a real placement: every row is visibly labelled [UJIAN QA].
 *
 * The cases, exactly as the owner listed them:
 *
 *   A  explicit PAID placement          -> shown WITH the disclosure
 *   B  explicit EDITORIAL placement     -> shown WITHOUT a disclosure
 *   C  sponsorship field MISSING        -> not shown at all
 *   D  sponsorship value INVALID        -> not shown at all
 *   E  PAID collection                  -> row shown WITH the disclosure
 *   F  mixed set, some rows undeclared  -> only the declared rows survive
 *   G  collection entirely UNDECLARED   -> withheld WHOLE, member by member
 *   H  legacy deployed backend          -> not a fixture; see the report. The
 *                                          deployed getCmsContent has no
 *                                          sponsorship concept, so it is
 *                                          reproduced by running the app
 *                                          against the legacy fixture
 *                                          emulator, not by seeding a row.
 *
 * Run (emulators up):
 *   node rules_test/seed_cms_sponsorship_matrix.mjs demo-makanmana-qa
 */

import {initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";

const projectId = process.argv[2] ?? process.env.GCLOUD_PROJECT ?? "";
const emulator = process.env.FIRESTORE_EMULATOR_HOST ?? "";

// Same two gates as seed_featured_shops.mjs. No credential is requested, so
// this cannot fall back to the owner's own ADC token and reach a real project.
if (!emulator) {
  console.error("REFUSING: FIRESTORE_EMULATOR_HOST is not set.");
  process.exit(1);
}
if (!/^(127\.0\.0\.1|localhost):\d+$/.test(emulator)) {
  console.error(`REFUSING: ${emulator} is not a loopback emulator.`);
  process.exit(1);
}
if (!projectId.startsWith("demo-")) {
  console.error(`REFUSING: project "${projectId}" is not a demo- project.`);
  process.exit(1);
}

initializeApp({projectId});
const db = getFirestore();

const HOUR = 3600_000;
const now = Date.now();

/** Every fixture is live NOW, targets everyone, and names no restaurant. */
function row(overrides) {
  return {
    schemaVersion: 1,
    subtitle: "Dokumen lekapan QA — bukan kandungan produksi.",
    body: "",
    ctaLabel: "",
    ctaDestination: "",
    media: null,
    targeting: {kind: "all", values: []},
    startsAtMs: now - HOUR,
    endsAtMs: now + 30 * 24 * HOUR,
    status: "active",
    canonicalPlaceId: null,
    ...overrides,
  };
}

const CONTENT = {
  // A — correctly declared as paid, and withheld anyway: paid placements
  // are on HOLD for this user-first release.
  "qa-spons-a-paid": row({
    placement: "home_top",
    title: "[UJIAN QA] A · BERBAYAR — TIDAK BOLEH MUNCUL (TAHAN)",
    // Priority 0 for A and B so both sit above the featured-shop seed's own
    // home_top rows: the placement renders at most PLACEMENT_RENDER_LIMIT (3),
    // and a case that is merely CROWDED OUT would look exactly like a case
    // that was withheld.
    priority: 0,
    sponsorship: "paid",
  }),
  // B — an editorial placement somebody actually classified.
  "qa-spons-b-editorial": row({
    placement: "home_top",
    title: "[UJIAN QA] B · EDITORIAL",
    priority: 0,
    sponsorship: "editorial",
  }),
  // C — the shape of EVERY row in production today: the field is absent.
  "qa-spons-c-missing": row({
    placement: "home_top",
    title: "[UJIAN QA] C · MEDAN HILANG — TIDAK BOLEH MUNCUL",
    priority: 3,
  }),
  // D — a typo, a legacy vocabulary, a wrong type. None of them is a
  // declaration, and none may be rounded to the nearest one.
  "qa-spons-d-invalid": row({
    placement: "home_top",
    title: "[UJIAN QA] D · NILAI TIDAK SAH — TIDAK BOLEH MUNCUL",
    priority: 4,
    sponsorship: "Sponsored",
  }),
  "qa-spons-d-invalid-type": row({
    placement: "home_top",
    title: "[UJIAN QA] D2 · JENIS SALAH — TIDAK BOLEH MUNCUL",
    priority: 5,
    sponsorship: 1,
  }),
  // F — the mixed set. On home_mid so the surface itself is also covered: an
  // editorial row renders there while its undeclared and paid neighbours do
  // not, and neither absence takes the good row down with it.
  "qa-spons-f-declared": row({
    placement: "home_mid",
    title: "[UJIAN QA] F · JIRAN EDITORIAL",
    priority: 1,
    sponsorship: "editorial",
  }),
  "qa-spons-f-paid": row({
    placement: "home_mid",
    title: "[UJIAN QA] F · JIRAN BERBAYAR — TIDAK BOLEH MUNCUL (TAHAN)",
    priority: 3,
    sponsorship: "paid",
  }),
  "qa-spons-f-undeclared": row({
    placement: "home_mid",
    title: "[UJIAN QA] F · JIRAN TIDAK DIISYTIHAR — TIDAK BOLEH MUNCUL",
    priority: 2,
  }),
};

/**
 * Collections.
 *
 * Members are `PLC-QA-*`, seeded by seed_featured_shops.mjs — run that first
 * or the rows resolve to nothing for an unrelated reason and prove nothing.
 */
const COLLECTIONS = {
  // E — a declared PAID row, withheld WHOLE while paid is on hold.
  "qa-spons-e-col-paid": row({
    placement: "explore_top",
    title: "[UJIAN QA] E · BARIS BERBAYAR — TIDAK BOLEH MUNCUL (TAHAN)",
    description: "Barisan kurasi QA.",
    imagePath: null,
    canonicalPlaceIds: ["PLC-QA-1", "PLC-QA-2"],
    priority: 1,
    sponsorship: "paid",
  }),
  // E' — the ordinary MakanMana curated row that DOES ship.
  "qa-spons-e-col-editorial": row({
    placement: "explore_top",
    title: "[UJIAN QA] E · BARIS EDITORIAL",
    description: "Barisan kurasi QA.",
    imagePath: null,
    canonicalPlaceIds: ["PLC-QA-1", "PLC-QA-2"],
    priority: 3,
    sponsorship: "editorial",
  }),
  // G — undeclared, so the row is withheld WHOLE. The point of the case is
  // that PLC-QA-3 must not appear anywhere as a loose card: a collection
  // carries one declaration for all of its members.
  "qa-spons-g-col-undeclared": row({
    placement: "explore_top",
    title: "[UJIAN QA] G · BARIS TIDAK DIISYTIHAR — TIDAK BOLEH MUNCUL",
    description: "Barisan kurasi QA.",
    imagePath: null,
    canonicalPlaceIds: ["PLC-QA-3", "PLC-QA-4"],
    priority: 2,
  }),
};

const batch = db.batch();
for (const [id, data] of Object.entries(CONTENT)) {
  batch.set(db.collection("cms_content").doc(id), data);
}
for (const [id, data] of Object.entries(COLLECTIONS)) {
  batch.set(db.collection("cms_collections").doc(id), data);
}
await batch.commit();

console.log(`Seeded the sponsorship matrix into ${projectId} via ${emulator}`);
console.log(`  cms_content     : ${Object.keys(CONTENT).length}`);
console.log(`  cms_collections : ${Object.keys(COLLECTIONS).length}`);
console.log("");
console.log("EXPECTED on device:");
console.log("  Home top : B only (no label). A, C, D, D2 ABSENT.");
console.log("  Home mid : F editorial only. F paid and F undeclared ABSENT.");
console.log("  Explore  : editorial rows only, no 'Tajaan' anywhere.");
console.log("             Rows E-paid and G ABSENT, no empty carousel frame.");
process.exit(0);
