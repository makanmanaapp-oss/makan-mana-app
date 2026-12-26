// Receives the opening hours a signed-in person filled in and hands them to
// Postgres (own_data_hours_submit_v1), which holds every rule about the answer.
// The app's own sign-in is only used to know that one person is one vote.

export const PROJECT = "makanmana-c59f3";
export const TOKEN_RULES = {
  issuer: `https://securetoken.google.com/${PROJECT}`,
  audience: PROJECT,
  algorithms: ["RS256"],
};
const MAX_BODY = 2000;

type Claims = { sub?: unknown; firebase?: { sign_in_provider?: unknown } };
export type Deps = {
  /** Throws unless the token is signed, unexpired and meets TOKEN_RULES. */
  verify: (token: string) => Promise<Claims>;
  submit: (args: { p_uid: string; p_place_id: string; p_hours: unknown }) => Promise<Response>;
};

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });

const PROBLEMS: [string, number, string][] = [
  ["own_data_hours_invalid", 400, "invalid"],
  ["own_data_hours_blocked", 403, "blocked"],
  ["own_data_hours_unavailable", 404, "unavailable"],
  ["own_data_hours_limit", 429, "limit"],
];

export async function handle(req: Request, deps: Deps): Promise<Response> {
  if (req.method !== "POST") return reply(405, { error: "invalid" });

  const token = /^Bearer (\S{1,4096})$/.exec(req.headers.get("authorization") ?? "")?.[1];
  let uid = "";
  try {
    const claims = token ? await deps.verify(token) : {};
    if (typeof claims.sub === "string" && claims.firebase?.sign_in_provider !== "anonymous") uid = claims.sub;
  } catch { /* Answered below: whatever is wrong with the token, sign in again. */ }
  if (!uid || uid.length > 128) return reply(401, { error: "sign_in" });

  if (Number(req.headers.get("content-length") ?? 0) > MAX_BODY) return reply(400, { error: "invalid" });
  let body: { placeId?: unknown; hours?: unknown };
  try {
    const text = await req.text();
    if (text.length > MAX_BODY) return reply(400, { error: "invalid" });
    body = JSON.parse(text);
  } catch { return reply(400, { error: "invalid" }); }
  if (typeof body?.placeId !== "string" || !body.placeId || body.placeId.length > 256 || !Array.isArray(body.hours)) {
    return reply(400, { error: "invalid" });
  }

  try {
    const res = await deps.submit({ p_uid: uid, p_place_id: body.placeId, p_hours: body.hours });
    const text = await res.text();
    if (res.ok) return reply(200, JSON.parse(text));
    const known = PROBLEMS.find(([code]) => text.includes(code));
    if (known) return reply(known[1], { error: known[2] });
    console.error("hours submit failed", res.status, text.slice(0, 200));
  } catch (error) {
    console.error("hours submit failed", String(error).slice(0, 200));
  }
  return reply(503, { error: "try_again" });
}
