/**
 * Phase 1C-A1.2 — DETERMINISTIC suspension-policy coverage gate (pure unit; no
 * emulator). Runs under `npm test`.
 *
 * Guarantees, so a future developer cannot add a mutation endpoint and forget
 * suspension enforcement:
 *   1. Every function exported from src/index.ts has exactly one SUSPENSION_POLICY
 *      entry — no UNKNOWN (missing) and no stale (classified-but-unexported).
 *   2. Every policy value is BLOCK | ALLOW | NOT_APPLICABLE.
 *   3. Every BLOCK callable's own function body calls requireActiveAuth(...).
 *   4. Every admin bridge does NOT call requireActiveAuth (Part 12 — bridges must
 *      keep working against a suspended target).
 *   5. Named representative BLOCK callables across all domains are guarded.
 */
import {test} from "node:test";
import assert from "node:assert/strict";
import {readFileSync, existsSync} from "node:fs";
import {resolve} from "node:path";
import {SUSPENSION_POLICY, ADMIN_BRIDGE_NAMES} from "../suspensionPolicy";

const SRC = resolve(process.cwd(), "src");

/** Extract every symbol exported via `export { ... } from "..."` in index.ts. */
function exportedFunctionNames(): Set<string> {
  const idx = readFileSync(resolve(SRC, "index.ts"), "utf8");
  const names = new Set<string>();
  const re = /export\s*\{([\s\S]*?)\}\s*from/g;
  let m: RegExpExecArray | null;
  while ((m = re.exec(idx)) !== null) {
    for (const raw of m[1].split(",")) {
      const name = raw.trim().split(/\s+as\s+/)[0].trim();
      if (name) names.add(name);
    }
  }
  return names;
}

/** Slice a single `export const <name> = ...` body up to the next export/EOF. */
function functionBody(fileText: string, name: string): string | null {
  const start = fileText.indexOf(`export const ${name} `);
  if (start < 0) return null;
  const rest = fileText.slice(start + 1);
  const nextIdx = rest.indexOf("\nexport const ");
  return nextIdx < 0 ? fileText.slice(start) : fileText.slice(start, start + 1 + nextIdx);
}

test("every exported function is classified (no UNKNOWN, no stale)", () => {
  const exported = exportedFunctionNames();
  const classified = new Set(Object.keys(SUSPENSION_POLICY));

  const missing = [...exported].filter((n) => !classified.has(n)).sort();
  const stale = [...classified].filter((n) => !exported.has(n)).sort();

  assert.deepEqual(
    missing, [],
    `Unclassified exported functions (add a SUSPENSION_POLICY entry): ${missing.join(", ")}`
  );
  assert.deepEqual(
    stale, [],
    `Stale SUSPENSION_POLICY entries (not exported from index.ts): ${stale.join(", ")}`
  );
  assert.ok(exported.size >= 60, `expected the full backend surface, got ${exported.size}`);
});

test("every policy value is valid", () => {
  for (const [name, entry] of Object.entries(SUSPENSION_POLICY)) {
    assert.ok(
      ["BLOCK", "ALLOW", "NOT_APPLICABLE"].includes(entry.policy),
      `${name} has invalid policy ${entry.policy}`
    );
    assert.ok(entry.file && existsSync(resolve(SRC, entry.file)), `${name}: missing file ${entry.file}`);
  }
});

test("every BLOCK callable body calls requireActiveAuth", () => {
  const offenders: string[] = [];
  for (const [name, entry] of Object.entries(SUSPENSION_POLICY)) {
    if (entry.policy !== "BLOCK" || entry.type !== "callable") continue;
    const text = readFileSync(resolve(SRC, entry.file), "utf8");
    const body = functionBody(text, name);
    assert.ok(body, `${name}: could not locate export const in ${entry.file}`);
    if (!/requireActiveAuth\s*\(/.test(body as string)) offenders.push(name);
  }
  assert.deepEqual(offenders, [], `BLOCK callables missing requireActiveAuth guard: ${offenders.join(", ")}`);
});

test("admin bridges never call requireActiveAuth (Part 12)", () => {
  for (const name of ADMIN_BRIDGE_NAMES) {
    const entry = SUSPENSION_POLICY[name];
    assert.ok(entry, `${name} not in policy`);
    const text = readFileSync(resolve(SRC, entry.file), "utf8");
    assert.ok(
      !/requireActiveAuth/.test(text),
      `${name} (${entry.file}) must NOT reference requireActiveAuth — bridges act on suspended targets`
    );
  }
});

test("named representative BLOCK callables across domains are guarded", () => {
  // One real function per domain — a human-readable backstop to the generic scan.
  const representatives = [
    "getSuggestions", // recommendation/cost
    "createFeedPost", // social post
    "editUserComment", // comment/reply
    "followUser", // follow
    "createGroupV2", // group
    "inviteToGroup", // group invite / messaging-style
    "updateProfile", // profile
    "saveScanMeal", // meal/wallet
    "scanCalories", // Fit/AI
    "voteFeedPoll", // poll
    "submitReview", // review
  ];
  for (const name of representatives) {
    const entry = SUSPENSION_POLICY[name];
    assert.equal(entry?.policy, "BLOCK", `${name} should be BLOCK`);
    const body = functionBody(readFileSync(resolve(SRC, entry.file), "utf8"), name);
    assert.ok(/requireActiveAuth\s*\(/.test(body ?? ""), `${name} must call requireActiveAuth`);
  }
});
