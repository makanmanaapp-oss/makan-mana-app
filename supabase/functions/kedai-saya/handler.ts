// "Kedai saya": saved shops, shops been to, kept links, recommendations, badges,
// reviews, answers about a shop (halal, hours), Threads, groups and coupons of
// the person who is signed in. Postgres holds every rule; this file only proves who
// is asking, and keeps the photos.
import { bring } from "./bring.ts";

export const PROJECT = "makanmana-c59f3";
export const TOKEN_RULES = {
  issuer: `https://securetoken.google.com/${PROJECT}`,
  audience: PROJECT,
  algorithms: ["RS256"],
};
const MAX_BODY = 16000;
/** As the photo store itself allows. */
export const MAX_PHOTO = 3_145_728;

type Claims = { sub?: unknown; email?: unknown; email_verified?: unknown; firebase?: { sign_in_provider?: unknown } };
export type Deps = {
  /** Throws unless the token is signed, unexpired and meets TOKEN_RULES. */
  verify: (token: string) => Promise<Claims>;
  rpc: (name: string, args: Record<string, unknown>) => Promise<Response>;
  store: (path: string, bytes: Uint8Array, type: string) => Promise<Response>;
  remove: (paths: string[]) => Promise<Response>;
  /** Reads older records, only ever from the addresses in bring.ts. */
  fetch: (url: string, init?: RequestInit) => Promise<Response>;
};

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });

const RULES = new Map([["shops", "own_data_mine_v1"], ["badges", "own_data_badges_v1"], ["reviews", "own_data_reviews_v1"], ["facts", "own_data_facts_v1"],
  ["threads", "own_data_threads_v1"], ["groups", "own_data_groups_v1"], ["coupons", "own_data_coupons_v1"]]);
// An admin of the Control Center decides about reviews and reported posts, makes
// the coupons, and their facts count at once.
const NEEDS_EMAIL = new Set(["reviews", "facts", "threads", "coupons"]);

const PROBLEMS: [string, number, string][] = [
  ["own_data_mine_invalid", 400, "invalid"],
  ["own_data_mine_blocked", 403, "blocked"],
  ["own_data_mine_not_admin", 403, "not_admin"],
  ["own_data_mine_unavailable", 404, "unavailable"],
  ["own_data_mine_far", 409, "far"],
  ["own_data_mine_taken", 409, "taken"],
  ["own_data_mine_early", 425, "early"],
  ["own_data_mine_limit", 429, "limit"],
  ["own_data_hours_invalid", 400, "invalid"],
  ["own_data_hours_unavailable", 404, "unavailable"],
  ["own_data_hours_limit", 429, "limit"],
];

/** What the bytes say they are, whatever the phone called them. */
export function photoType(b: Uint8Array): string | null {
  const text = (from: number, to: number) => String.fromCharCode(...b.subarray(from, to));
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return "image/jpeg";
  if (b[0] === 0x89 && text(1, 8) === "PNG\r\n\x1a\n") return "image/png";
  return text(0, 4) === "RIFF" && text(8, 12) === "WEBP" ? "image/webp" : null;
}

/** At most [max] bytes, or null: never more than that in memory. */
async function read(req: Request, max: number): Promise<Uint8Array | null> {
  if (Number(req.headers.get("content-length") ?? 0) > max) return null;
  const parts: Uint8Array[] = [];
  let size = 0;
  for await (const part of req.body ?? []) {
    size += part.length;
    if (size > max) return null;
    parts.push(part);
  }
  const all = new Uint8Array(size);
  let at = 0;
  for (const part of parts) { all.set(part, at); at += part.length; }
  return all;
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  if (req.method !== "POST") return reply(405, { error: "invalid" });

  const token = /^Bearer (\S{1,4096})$/.exec(req.headers.get("authorization") ?? "")?.[1];
  let uid = "", email = "";
  try {
    const claims = token ? await deps.verify(token) : {};
    if (typeof claims.sub === "string" && claims.firebase?.sign_in_provider !== "anonymous") uid = claims.sub;
    // Anyone can register somebody else's address; only a verified one counts.
    if (typeof claims.email === "string" && claims.email_verified === true) email = claims.email;
  } catch { /* Answered below: whatever is wrong with the token, sign in again. */ }
  if (!uid || uid.length > 128) return reply(401, { error: "sign_in" });

  // A photo comes as it is; everything else as JSON.
  const photo = /^image\//.test(req.headers.get("content-type") ?? "");
  const bytes = await read(req, photo ? MAX_PHOTO : MAX_BODY).catch(() => null);
  if (!bytes) return reply(400, { error: "invalid" });

  // deno-lint-ignore no-explicit-any
  const ask = async (name: string, args: Record<string, unknown>): Promise<any> => {
    const res = await deps.rpc(name, args);
    const text = await res.text();
    if (!res.ok) throw new Error(text || String(res.status));
    return JSON.parse(text);
  };
  const stored = async (path: string, data: Uint8Array, type: string) => {
    const res = await deps.store(path, data, type);
    const answer = await res.text();
    if (!res.ok) throw new Error(`photo store ${res.status} ${answer}`);
  };
  const failed = (error: unknown) => {
    const text = String(error);
    const known = PROBLEMS.find(([code]) => text.includes(code));
    if (known) return reply(known[1], { error: known[2] });
    console.error("my shops failed", text.slice(0, 300));
    return reply(503, { error: "try_again" });
  };
  // Photos nobody needs any more. One that stays behind harms nobody.
  const clean = async (answer: Record<string, unknown>) => {
    const paths = answer?._remove;
    if (answer) delete answer._remove;
    if (!Array.isArray(paths) || !paths.length) return answer;
    try {
      for (let at = 0; at < paths.length; at += 500) {
        const res = await deps.remove(paths.slice(at, at + 500));
        if (!res.ok) console.error("photos not removed", res.status);
        await res.body?.cancel();
      }
    } catch (error) { console.error("photos not removed", String(error).slice(0, 200)); }
    return answer;
  };

  if (photo) {
    const type = photoType(bytes);
    if (!type) return reply(400, { error: "invalid" });
    try {
      const place = await clean(await ask("own_data_threads_v1", { p_uid: uid, p_email: email, p_action: "photo", p_item: { type } }));
      await stored(String(place.path), bytes, type);
      return reply(200, place);
    } catch (error) { return failed(error); }
  }

  let body: { about?: unknown; action?: unknown; item?: unknown };
  try { body = JSON.parse(new TextDecoder().decode(bytes)); } catch { return reply(400, { error: "invalid" }); }
  const item = body?.item ?? {}, about = body?.about ?? "shops";
  const rules = typeof about === "string" && RULES.get(about);
  if (!rules) return reply(400, { error: "invalid" });
  if (typeof body?.action !== "string" || typeof item !== "object" || Array.isArray(item)) return reply(400, { error: "invalid" });

  try {
    if (about === "threads" && body.action === "bring") {
      const check = (item as { check?: unknown }).check;
      await bring(uid, token!, typeof check === "string" && /^[\w.~+/=-]{1,4096}$/.test(check) ? check : "", {
        fetch: deps.fetch,
        rpc: (part, rows = []) => ask("own_data_threads_bring_v1", { p_uid: uid, p_part: part, p_rows: rows }),
        groups: (part, rows = []) => ask("own_data_groups_bring_v1", { p_uid: uid, p_part: part, p_rows: rows }),
        keep: async (data) => {
          const type = photoType(data);
          if (!type || data.length > MAX_PHOTO) return null;
          const path = `old/${crypto.randomUUID()}.${type === "image/jpeg" ? "jpg" : type.slice(6)}`;
          await stored(path, data, type);
          return path;
        },
      });
      return reply(200, { brought: true });
    }
    return reply(200, await clean(await ask(rules, {
      p_uid: uid,
      ...(NEEDS_EMAIL.has(about as string) ? { p_email: email } : {}),
      p_action: body.action,
      p_item: item,
    })));
  } catch (error) { return failed(error); }
}
