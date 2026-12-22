#!/usr/bin/env node
/**
 * Step13.1 — READ-ONLY audit of outlets withdrawn in Control Center (own-data public read off) that may still be
 * "published" in Firestore (withdrawn before the app withdrawal existed).
 *
 *   node scripts/legacyWithdrawalAudit.js --candidates <rows.json> --emulator
 *   node scripts/legacyWithdrawalAudit.js --candidates <rows.json> --project <projectId>
 *
 * rows.json is the read-only Control Center export (control-center/scripts/own-data-withdrawn-app-candidates.sql):
 *   [{"registry_id": "...", "canonical_place_id": "CCM-..." | null, "head_active": false, "display_name": "..."}]
 *
 * Firestore is only READ (getAll with a field mask: owner ids and statuses, never coordinates or payloads).
 * Nothing is written and no command is enqueued. Eligible rows are a proposal for an operator to review and act on
 * through the Control Center retry action, one outlet at a time. Requires a compiled lib/ (npm run build).
 */
"use strict";
const {readFileSync} = require("node:fs");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {classifyLegacyWithdrawal, summarizeLegacyWithdrawals} = require("../lib/domain/places/publication/legacyWithdrawalAudit");

const args = process.argv.slice(2);
const opt = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : undefined; };
const candidatesPath = opt("--candidates");
const emulator = args.includes("--emulator");
const project = opt("--project");
if (!candidatesPath || emulator === Boolean(project)) {
  console.error("usage: --candidates <rows.json> (--emulator | --project <id>)");
  process.exit(2);
}
if (emulator) {
  if (!process.env.FIRESTORE_EMULATOR_HOST || !/^(127\.0\.0\.1|localhost):\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST)) {
    console.error("refusing: --emulator needs FIRESTORE_EMULATOR_HOST on loopback"); process.exit(2);
  }
} else if (process.env.FIRESTORE_EMULATOR_HOST) {
  console.error("refusing: FIRESTORE_EMULATOR_HOST is set; use --emulator or unset it"); process.exit(2);
}
const projectId = emulator ? (process.env.GCLOUD_PROJECT || "demo-makanmana-qa") : project;
if (emulator && !projectId.startsWith("demo-")) { console.error("refusing: emulator project must be demo-*"); process.exit(2); }

const rows = JSON.parse(readFileSync(candidatesPath, "utf8")).map((r) => ({
  registryId: String(r.registry_id), canonicalPlaceId: r.canonical_place_id || null,
  headActive: r.head_active === true, displayName: r.display_name || null,
}));

(async () => {
  const db = getFirestore(initializeApp({projectId}, "legacy-withdrawal-audit"));
  const mask = (...fieldMask) => ({fieldMask});
  const withId = rows.filter((r) => r.canonicalPlaceId);
  const states = new Map();
  for (let i = 0; i < withId.length; i += 100) {
    const chunk = withId.slice(i, i + 100);
    const registries = await db.getAll(...chunk.map((r) => db.collection("place_registry").doc(r.canonicalPlaceId)),
      mask("controlCenterMasterRegistryId", "provenanceSource"));
    const heads = await db.getAll(...chunk.map((r) => db.collection("place_publication_heads").doc(r.canonicalPlaceId)),
      mask("activePublicationId"));
    const pubIds = heads.map((h) => (h.exists && typeof h.get("activePublicationId") === "string" ? h.get("activePublicationId") : null));
    const pubRefs = pubIds.filter(Boolean).map((id) => db.collection("place_publications").doc(id));
    const pubs = pubRefs.length ? await db.getAll(...pubRefs, mask("publicationStatus", "controlCenterMasterRegistryId")) : [];
    const byId = new Map(pubs.map((p) => [p.id, p]));
    chunk.forEach((r, j) => {
      const reg = registries[j]; const pub = pubIds[j] ? byId.get(pubIds[j]) : null;
      states.set(r.registryId, {
        registryExists: reg.exists, registryOwnerId: reg.exists ? (reg.get("controlCenterMasterRegistryId") ?? null) : null,
        provenanceSource: reg.exists ? (reg.get("provenanceSource") ?? null) : null,
        activePublicationId: pubIds[j], publicationExists: !!pub?.exists,
        publicationStatus: pub?.exists ? (pub.get("publicationStatus") ?? null) : null,
        publicationOwnerId: pub?.exists ? (pub.get("controlCenterMasterRegistryId") ?? null) : null,
      });
    });
  }
  const audited = rows.map((r) => classifyLegacyWithdrawal(r, states.get(r.registryId) ?? null));
  console.log(JSON.stringify({mode: emulator ? "emulator" : "project", projectId, readOnly: true, writes: 0,
    rows: audited.length, summary: summarizeLegacyWithdrawals(audited), audited}, null, 1));
  process.exit(0);
})().catch((e) => { console.error("audit failed:", String(e && e.message || e).slice(0, 300)); process.exit(1); });
