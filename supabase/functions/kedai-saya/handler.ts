// "Kedai saya": saved shops, shops been to, kept links, recommendations, badges,
// reviews, and answers about a shop (halal, hours) of the person who is signed in. Postgres holds every rule; this
// file only proves who is asking.

export const PROJECT = "makanmana-c59f3";
export const TOKEN_RULES = {
  issuer: `https://securetoken.google.com/${PROJECT}`,
  audience: PROJECT,
  algorithms: ["RS256"],
};
const MAX_BODY = 8000;

type Claims = { sub?: unknown; email?: unknown; email_verified?: unknown; firebase?: { sign_in_provider?: unknown } };
export type Deps = {
  /** Throws unless the token is signed, unexpired and meets TOKEN_RULES. */
  verify: (token: string) => Promise<Claims>;
  rpc: (name: string, args: Record<string, unknown>) => Promise<Response>;
};

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });

const RULES = new Map([["shops", "own_data_mine_v1"], ["badges", "own_data_badges_v1"], ["reviews", "own_data_reviews_v1"], ["facts", "own_data_facts_v1"]]);
// An admin of the Control Center decides about reviews, and their facts count at once.
const NEEDS_EMAIL = new Set(["reviews", "facts"]);

const PROBLEMS: [string, number, string][] = [
  ["own_data_mine_invalid", 400, "invalid"],
  ["own_data_mine_blocked", 403, "blocked"],
  ["own_data_mine_not_admin", 403, "not_admin"],
  ["own_data_mine_unavailable", 404, "unavailable"],
  ["own_data_mine_far", 409, "far"],
  ["own_data_mine_early", 425, "early"],
  ["own_data_mine_limit", 429, "limit"],
  ["own_data_hours_invalid", 400, "invalid"],
  ["own_data_hours_unavailable", 404, "unavailable"],
  ["own_data_hours_limit", 429, "limit"],
];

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

  if (Number(req.headers.get("content-length") ?? 0) > MAX_BODY) return reply(400, { error: "invalid" });
  let body: { about?: unknown; action?: unknown; item?: unknown };
  try {
    const text = await req.text();
    if (text.length > MAX_BODY) return reply(400, { error: "invalid" });
    body = JSON.parse(text);
  } catch { return reply(400, { error: "invalid" }); }
  const item = body?.item ?? {}, about = body?.about ?? "shops";
  const rules = typeof about === "string" && RULES.get(about);
  if (!rules) return reply(400, { error: "invalid" });
  if (typeof body?.action !== "string" || typeof item !== "object" || Array.isArray(item)) return reply(400, { error: "invalid" });

  try {
    const res = await deps.rpc(rules, {
      p_uid: uid,
      ...(NEEDS_EMAIL.has(about as string) ? { p_email: email } : {}),
      p_action: body.action,
      p_item: item,
    });
    const text = await res.text();
    if (res.ok) return reply(200, JSON.parse(text));
    const known = PROBLEMS.find(([code]) => text.includes(code));
    if (known) return reply(known[1], { error: known[2] });
    console.error("my shops failed", res.status, text.slice(0, 200));
  } catch (error) {
    console.error("my shops failed", String(error).slice(0, 200));
  }
  return reply(503, { error: "try_again" });
}
