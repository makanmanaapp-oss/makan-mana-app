/**
 * Syor kedai (vouch) — logik TULEN.
 *
 * Satu akaun, satu undi bagi setiap kedai: syor atau tidak syor, dengan label
 * pilihan. Kiraan ialah agregat pelayan yang tidak boleh menjadi negatif.
 * Bilangan mentah disimpan; klien memutuskan bila peratus wajar dipaparkan.
 */

export const VOUCH_TAGS = ["tasty", "worth_price", "fast", "friendly", "clean"] as const;
export type VouchTag = typeof VOUCH_TAGS[number];

export interface Vouch {
  recommend: boolean;
  tags: VouchTag[];
}

export interface VouchStats {
  up: number;
  down: number;
  tags: Record<VouchTag, number>;
}

export type VouchInput = {kind: "set"; vouch: Vouch} | {kind: "remove"};

/** `recommend: null` membuang undi. Apa-apa bentuk lain yang tidak sah = null. */
export function parseVouchInput(data: unknown): VouchInput | null {
  const raw = (data ?? {}) as Record<string, unknown>;
  if (raw.recommend === null) return {kind: "remove"};
  if (typeof raw.recommend !== "boolean") return null;
  const list = raw.tags === undefined ? [] : raw.tags;
  if (!Array.isArray(list) || list.length > VOUCH_TAGS.length) return null;
  if (!list.every((t): t is VouchTag => (VOUCH_TAGS as readonly unknown[]).includes(t))) return null;
  // Label ialah pujian: "tidak syor" tidak membawanya.
  return {kind: "set", vouch: {recommend: raw.recommend, tags: raw.recommend ? [...new Set(list)] : []}};
}

/** Baca undi tersimpan; rekod rosak dilayan sebagai tiada undi. */
export function storedVouch(data: unknown): Vouch | null {
  const parsed = parseVouchInput(data);
  return parsed?.kind === "set" ? parsed.vouch : null;
}

const count = (value: unknown): number =>
  typeof value === "number" && Number.isFinite(value) && value > 0 ? Math.floor(value) : 0;

export function readVouchStats(data: unknown): VouchStats {
  const raw = (data ?? {}) as Record<string, unknown>;
  const tags = (raw.tags ?? {}) as Record<string, unknown>;
  return {
    up: count(raw.up),
    down: count(raw.down),
    tags: Object.fromEntries(VOUCH_TAGS.map((t) => [t, count(tags[t])])) as Record<VouchTag, number>,
  };
}

/** Tolak undi lama, tambah undi baharu. Undi sama dua kali tidak mengubah apa-apa. */
export function applyVouch(stats: VouchStats, previous: Vouch | null, next: Vouch | null): VouchStats {
  const out: VouchStats = {up: stats.up, down: stats.down, tags: {...stats.tags}};
  const add = (vouch: Vouch | null, delta: 1 | -1) => {
    if (!vouch) return;
    const key = vouch.recommend ? "up" : "down";
    out[key] = Math.max(0, out[key] + delta);
    for (const tag of vouch.tags) out.tags[tag] = Math.max(0, out.tags[tag] + delta);
  };
  add(previous, -1);
  add(next, 1);
  return out;
}
