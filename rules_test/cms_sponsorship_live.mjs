/**
 * PUBLICATION CLOSURE — the disclosure rule, exercised through the real
 * callable against the emulator.
 *
 * The unit tests prove the rule in isolation; this proves the PATH. A row can
 * be perfectly classified in the domain and still be published by a read
 * boundary that never asks, which is exactly the defect being closed: the
 * deployed `getCmsContent` has no sponsorship concept at all, so every
 * production row — all of which predate the field — reached the app as
 * "editorial" with no disclosure.
 *
 * Run (emulators up, both seeds applied):
 *   node rules_test/seed_featured_shops.mjs demo-makanmana-qa
 *   node rules_test/seed_cms_sponsorship_matrix.mjs demo-makanmana-qa
 *   node rules_test/cms_sponsorship_live.mjs demo-makanmana-qa
 */

import {initializeApp} from "firebase/app";
import {
  connectAuthEmulator,
  getAuth,
  signInAnonymously,
} from "firebase/auth";
import {
  connectFunctionsEmulator,
  getFunctions,
  httpsCallable,
} from "firebase/functions";

const projectId = process.argv[2] ?? "demo-makanmana-qa";
if (!projectId.startsWith("demo-")) {
  console.error(`REFUSING: "${projectId}" is not a demo- project.`);
  process.exit(1);
}

const app = initializeApp({projectId, apiKey: "fake-api-key", appId: "1:1:web:1"});
const auth = getAuth(app);
connectAuthEmulator(auth, "http://127.0.0.1:9099", {disableWarnings: true});
const functions = getFunctions(app, "asia-southeast1");
connectFunctionsEmulator(functions, "127.0.0.1", 5001);

let failures = 0;
function check(label, condition, detail = "") {
  if (condition) {
    console.log(`PASS  ${label}`);
  } else {
    failures += 1;
    console.log(`FAIL  ${label}${detail ? ` — ${detail}` : ""}`);
  }
}

async function main() {
  await signInAnonymously(auth);
  const call = httpsCallable(functions, "getCmsContent");

  // ── home_top: A, B declared; C, D, D2 undeclared ────────────────────────
  const top = (await call({placement: "home_top", language: "ms"})).data;
  const ids = (top.content ?? []).map((c) => c.contentId);
  const byId = new Map((top.content ?? []).map((c) => [c.contentId, c]));

  console.log("\n── home_top ──");
  for (const c of top.content ?? []) {
    console.log(`  ${c.contentId}  sponsorship=${c.sponsorship}`);
  }

  // USER-FIRST RELEASE: ordinary MakanMana banners ship; PAID placements are
  // on HOLD. A correctly declared paid row is therefore withheld too - a
  // scope decision, not a safety one. See RELEASE_PAID_PLACEMENTS.
  check("A: a PAID placement is WITHHELD while paid is on hold",
    !ids.includes("qa-spons-a-paid"), ids.join(","));
  check("B: an EDITORIAL placement is published, declared as editorial",
    byId.get("qa-spons-b-editorial")?.sponsorship === "editorial",
    String(byId.get("qa-spons-b-editorial")?.sponsorship));
  check("C: a row with NO sponsorship field is withheld",
    !ids.includes("qa-spons-c-missing"));
  check("D: an invalid sponsorship STRING is withheld",
    !ids.includes("qa-spons-d-invalid"));
  check("D2: an invalid sponsorship TYPE is withheld",
    !ids.includes("qa-spons-d-invalid-type"));
  check("every published row is EXPLICITLY editorial",
    (top.content ?? []).every((c) => c.sponsorship === "editorial"),
    JSON.stringify((top.content ?? []).map((c) => c.sponsorship)));

  // ── home_mid: the mixed set ─────────────────────────────────────────────
  const mid = (await call({placement: "home_mid", language: "ms"})).data;
  const midIds = (mid.content ?? []).map((c) => c.contentId);
  console.log("\n── home_mid ──");
  for (const c of mid.content ?? []) {
    console.log(`  ${c.contentId}  sponsorship=${c.sponsorship}`);
  }
  check("F: the EDITORIAL neighbour survives",
    midIds.includes("qa-spons-f-declared"), midIds.join(","));
  check("F: the undeclared neighbour does NOT",
    !midIds.includes("qa-spons-f-undeclared"));
  check("F: the PAID neighbour does NOT either",
    !midIds.includes("qa-spons-f-paid"), midIds.join(","));
  check("F: an undeclared row does not take the declared one down with it",
    midIds.length >= 1);

  // ── explore_top: collections ────────────────────────────────────────────
  const explore = (await call({
    placement: "explore_top", language: "ms", includeCollections: true,
  })).data;
  const cols = explore.collections ?? [];
  const colIds = cols.map((c) => c.collectionId);
  console.log("\n── explore_top collections ──");
  for (const c of cols) {
    console.log(`  ${c.collectionId}  sponsorship=${c.sponsorship}  ` +
      `shops=${(c.shops ?? []).map((s) => s.canonicalPlaceId).join(",")}`);
  }

  check("E: a PAID curated row is WITHHELD while paid is on hold",
    !colIds.includes("qa-spons-e-col-paid"), colIds.join(","));
  check("G: an UNDECLARED curated row is withheld",
    !colIds.includes("qa-spons-g-col-undeclared"));

  // The point of G: the row is withheld WHOLE, so nothing of it survives —
  // not the row, not its title, not a decomposed version of it.
  //
  // Deliberately NOT asserted: that PLC-QA-3 / PLC-QA-4 are absent from the
  // whole response. The featured-shop seed publishes those same shops through
  // its own DECLARED row, so their absence would be the wrong claim; the claim
  // is that no card reaches a customer VIA an undeclared row.
  check("G: nothing of the withheld row survives",
    !cols.some((c) => (c.title ?? "").includes("G ·")),
    JSON.stringify(cols.map((c) => c.title)));
  check("only EDITORIAL rows are published",
    colIds.every((id) => id === "qa-explore-row" || id === "qa-spons-e-col-editorial"),
    colIds.join(","));
  check("every published collection is EXPLICITLY editorial",
    cols.every((c) => c.sponsorship === "editorial"),
    JSON.stringify(cols.map((c) => c.sponsorship)));

  console.log(`\n${failures === 0 ? "ALL PASS" : `${failures} FAILED`}`);
  process.exit(failures === 0 ? 0 : 1);
}

main().catch((error) => {
  console.error("live check failed:", error);
  process.exit(1);
});
