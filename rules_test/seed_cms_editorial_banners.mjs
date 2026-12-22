/**
 * USER-FIRST RELEASE — ordinary MakanMana banners, as real documents.
 *
 * DISPOSABLE QA FIXTURES. Refuses any project that is not `demo-`, refuses a
 * non-loopback host, and asks for no credential, so it cannot fall back to the
 * owner's own ADC token and reach a real project. Every row is labelled
 * [UJIAN QA] and is fixture text, never production copy.
 *
 * WHAT THIS PROVES: the four kinds of ordinary content the owner approved for
 * release are already expressible with the EXISTING CMS structure. No new
 * field, no new placement, no new content type was added for them.
 *
 *   1. app announcement       home_top     CTA -> /settings
 *   2. community update       home_mid     CTA -> /social
 *   3. food discovery         explore_top  CTA -> /explore
 *   4. general information    explore_top  no CTA at all
 *
 * Every row is EXPLICITLY `editorial`. Nothing here declares a sponsorship on
 * behalf of a real placement, and nothing here is paid, sponsored or a merchant
 * promotion.
 *
 * Priorities are chosen so all of these fit inside PLACEMENT_RENDER_LIMIT (3)
 * alongside the other QA seeds: a case that is merely CROWDED OUT would look
 * exactly like a case that was withheld.
 *
 * Run (emulators up):
 *   node rules_test/seed_cms_editorial_banners.mjs demo-makanmana-qa
 */

import {initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";

const projectId = process.argv[2] ?? process.env.GCLOUD_PROJECT ?? "";
const emulator = process.env.FIRESTORE_EMULATOR_HOST ?? "";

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

function row(overrides) {
  return {
    schemaVersion: 1,
    subtitle: "",
    body: "",
    ctaLabel: "",
    ctaDestination: "",
    media: null,
    targeting: {kind: "all", values: []},
    startsAtMs: now - HOUR,
    endsAtMs: now + 30 * 24 * HOUR,
    status: "active",
    canonicalPlaceId: null,
    // Ordinary MakanMana content. DECLARED editorial, never inferred.
    sponsorship: "editorial",
    ...overrides,
  };
}

const CONTENT = {
  "qa-user-announcement": row({
    placement: "home_top",
    priority: 0,
    title: "[UJIAN QA] Pengumuman aplikasi",
    subtitle: "Versi baharu MakanMana kini tersedia.",
    body: "Pembetulan prestasi dan penambahbaikan cadangan.",
    ctaLabel: "Lihat tetapan",
    ctaDestination: "/settings",
  }),
  "qa-user-community": row({
    placement: "home_mid",
    priority: 0,
    title: "[UJIAN QA] Kemas kini komuniti",
    subtitle: "Kongsi tempat makan kegemaran anda minggu ini.",
    ctaLabel: "Buka komuniti",
    ctaDestination: "/social",
  }),
  "qa-user-discovery": row({
    placement: "explore_top",
    priority: 0,
    title: "[UJIAN QA] Kempen jelajah makanan",
    subtitle: "Cuba sesuatu yang baharu di sekitar anda.",
    body: "Kempen jelajah MakanMana, bukan tajaan.",
    ctaLabel: "Mula jelajah",
    ctaDestination: "/explore",
  }),
  // No CTA at all: an information card must render as a clean text card, with
  // no dead button and no reserved empty space.
  "qa-user-info": row({
    placement: "explore_top",
    priority: 1,
    title: "[UJIAN QA] Maklumat MakanMana",
    subtitle: "Cadangan kami datang daripada pilihan anda sendiri.",
    body: "Tiada bayaran diterima untuk kandungan ini.",
  }),
};

const batch = db.batch();
for (const [id, data] of Object.entries(CONTENT)) {
  batch.set(db.collection("cms_content").doc(id), data);
}
await batch.commit();

console.log(`Seeded ordinary editorial banners into ${projectId} via ${emulator}`);
console.log(`  cms_content : ${Object.keys(CONTENT).length} (all editorial)`);
console.log("");
console.log("EXPECTED on device:");
console.log("  Home top    : announcement card, CTA 'Lihat tetapan', NO label");
console.log("  Home mid    : community card, CTA 'Buka komuniti', NO label");
console.log("  Explore top : discovery card + information card (no CTA)");
console.log("  Nowhere     : the word 'Tajaan'");
process.exit(0);
