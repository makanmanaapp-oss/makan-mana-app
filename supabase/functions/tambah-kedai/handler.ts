// "Tambah kedai": hands a signed-in person's request to Postgres, which holds
// every rule (own_data_shop_*_v1). This file only proves who is asking.

export const PROJECT = "makanmana-c59f3";
export const TOKEN_RULES = {
  issuer: `https://securetoken.google.com/${PROJECT}`,
  audience: PROJECT,
  algorithms: ["RS256"],
};
const MAX_BODY = 4000;

type Claims = { sub?: unknown; email?: unknown; email_verified?: unknown; firebase?: { sign_in_provider?: unknown } };
type Body = { action?: unknown; shop?: unknown; id?: unknown; decision?: unknown; reason?: unknown };
export type Deps = {
  /** Throws unless the token is signed, unexpired and meets TOKEN_RULES. */
  verify: (token: string) => Promise<Claims>;
  rpc: (name: string, args: Record<string, unknown>) => Promise<Response>;
};

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });

const PROBLEMS: [string, number, string][] = [
  ["own_data_shop_invalid", 400, "invalid"],
  ["own_data_shop_blocked", 403, "blocked"],
  ["own_data_shop_not_admin", 403, "not_admin"],
  ["own_data_shop_unavailable", 404, "unavailable"],
  ["own_data_shop_exists", 409, "exists"],
  ["own_data_shop_limit", 429, "limit"],
];

const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;

/** The database call for a request, or null when the request makes no sense. */
function call(body: Body, uid: string, email: string): [string, Record<string, unknown>] | null {
  switch (body?.action) {
    case "mine":
      return ["own_data_shop_mine_v1", { p_uid: uid, p_email: email }];
    case "submit":
      if (typeof body.shop !== "object" || !body.shop || Array.isArray(body.shop)) return null;
      return ["own_data_shop_submit_v1", { p_uid: uid, p_email: email, p_shop: body.shop }];
    case "queue":
      return ["own_data_shop_queue_v1", { p_email: email }];
    case "decide":
      if (typeof body.id !== "string" || !UUID.test(body.id) || typeof body.decision !== "string") return null;
      return ["own_data_shop_decide_v1", { p_email: email, p_id: body.id, p_action: body.decision, p_reason: typeof body.reason === "string" ? body.reason : null }];
    default:
      return null;
  }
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

  if (Number(req.headers.get("content-length") ?? 0) > MAX_BODY) return reply(400, { error: "invalid" });
  let request: ReturnType<typeof call>;
  try {
    const text = await req.text();
    request = text.length > MAX_BODY ? null : call(JSON.parse(text), uid, email);
  } catch { return reply(400, { error: "invalid" }); }
  if (!request) return reply(400, { error: "invalid" });

  try {
    const res = await deps.rpc(...request);
    const text = await res.text();
    if (res.ok) return reply(200, JSON.parse(text));
    const known = PROBLEMS.find(([code]) => text.includes(code));
    if (known) return reply(known[1], { error: known[2] });
    console.error("add shop failed", res.status, text.slice(0, 200));
  } catch (error) {
    console.error("add shop failed", String(error).slice(0, 200));
  }
  return reply(503, { error: "try_again" });
}
