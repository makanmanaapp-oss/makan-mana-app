// Brings the older Threads records over from the service used before, once.
//
// It reads with the sign-in of the person who asks, so the rules over there
// decide what may be read: everybody's public posts, and only that person's own
// private ones, blocks and saved posts.

const ROOT = "https://firestore.googleapis.com/v1/projects/makanmana-c59f3/databases/(default)/documents";
const OLD_PHOTO = /^https:\/\/firebasestorage\.googleapis\.com\/v0\/b\/makanmana-c59f3\.(firebasestorage\.app|appspot\.com)\/o\/[!-~]+$/;
const PAGE = 300, PAGES = 20;

// deno-lint-ignore no-explicit-any
type Json = any;
export type Row = Record<string, Json>;
export type Bring = {
  fetch: (url: string, init?: RequestInit) => Promise<Response>;
  rpc: (part: string, rows?: Row[]) => Promise<Json>;
  /** Keeps a photo and answers its path, or null when it is not a photo. */
  keep: (bytes: Uint8Array) => Promise<string | null>;
};

export function plain(value: Json): Json {
  if (!value || typeof value !== "object") return null;
  if ("integerValue" in value) return Number(value.integerValue);
  if ("mapValue" in value) return fields(value.mapValue.fields);
  if ("arrayValue" in value) return (value.arrayValue.values ?? []).map(plain);
  for (const kind of ["stringValue", "doubleValue", "booleanValue", "timestampValue"]) if (kind in value) return value[kind];
  return null;
}
const fields = (map: Json): Row => Object.fromEntries(Object.entries(map ?? {}).map(([key, value]) => [key, plain(value)]));
const row = (doc: Json): Row => ({ ...fields(doc.fields), id: String(doc.name).split("/").pop() });

export async function bring(uid: string, token: string, appCheck: string, deps: Bring) {
  const ask = async (url: string, body?: unknown) => {
    const res = await deps.fetch(ROOT + url, {
      ...(body ? { method: "POST", body: JSON.stringify(body) } : {}),
      headers: { authorization: `Bearer ${token}`, "content-type": "application/json", ...(appCheck ? { "x-firebase-appcheck": appCheck } : {}) },
    });
    if (res.status === 404 && !body) return {};
    if (!res.ok) throw new Error(`old records ${res.status} ${(await res.text()).slice(0, 160)}`);
    return await res.json();
  };
  const list = async (path: string) => {
    const rows: Row[] = [];
    for (let next = "", n = 0; n < PAGES && (n === 0 || next); n++) {
      const page = await ask(`/${path}?pageSize=${PAGE}${next && `&pageToken=${encodeURIComponent(next)}`}`);
      rows.push(...(page.documents ?? []).map(row));
      next = page.nextPageToken ?? "";
    }
    return rows;
  };
  const find = async (parent: string, collection: string, where: Row, order?: "ASCENDING" | "DESCENDING") => {
    const rows: Row[] = [];
    const filters = Object.entries(where).map(([fieldPath, stringValue]) => ({ fieldFilter: { field: { fieldPath }, op: "EQUAL", value: { stringValue } } }));
    for (let n = 0; n < PAGES; n++) {
      const found = (await ask(`${parent}:runQuery`, {
        structuredQuery: {
          from: [{ collectionId: collection }], limit: PAGE, offset: n * PAGE,
          where: filters.length === 1 ? filters[0] : { compositeFilter: { op: "AND", filters } },
          ...(order ? { orderBy: [{ field: { fieldPath: "createdAt" }, direction: order }] } : {}),
        },
      })).filter((answer: Json) => answer.document);
      rows.push(...found.map((answer: Json) => row(answer.document)));
      if (found.length < PAGE) break;
    }
    return rows;
  };
  const send = async (part: string, rows: Row[]) => {
    for (let at = 0; at < rows.length; at += 200) await deps.rpc(part, rows.slice(at, at + 200));
  };
  // Posts of a group stay where the groups are.
  const posts = async (found: Row[]) => {
    const wanted = found.filter((post) => post.status === "active" && !post.groupId && post.authorUid);
    await send("posts", wanted);
    for (let at = 0; at < wanted.length; at += 10) {
      const comments = await Promise.all(wanted.slice(at, at + 10).map(async (post) =>
        (await find(`/feed_posts/${encodeURIComponent(post.id)}`, "comments", { status: "active" }, "ASCENDING")).map((comment) => ({ ...comment, postId: post.id }))
      ));
      await send("comments", comments.flat());
    }
  };

  const todo = await deps.rpc("begin");
  if (todo.public) {
    await send("people", (await list("public_profiles")).map((person) => ({ ...person, uid: person.id })));
    await posts(await find("", "feed_posts", { visibility: "public", status: "active" }, "DESCENDING"));
    await send("follows", await list("follows"));
    await deps.rpc("done_public");
  }
  if (todo.mine) {
    const me = encodeURIComponent(uid);
    const profile = await ask(`/public_profiles/${me}`);
    if (profile.fields) await send("people", [{ ...fields(profile.fields), uid }]);
    const own = await find("", "feed_posts", { authorUid: uid }, "DESCENDING");
    // The public ones may have been brought already; bringing twice does nothing.
    await posts(own.filter((post) => post.visibility !== "public" || todo.public === false));
    const [blocks, mutes, saves] = await Promise.all([
      find("", "blocks", { blockerUid: uid }), find("", "mutes", { muterUid: uid }), list(`users/${me}/saved_posts`),
    ]);
    await send("limits", [...blocks.map((b) => ({ other: b.blockedUid, kind: "block" })), ...mutes.map((m) => ({ other: m.mutedUid, kind: "mute" }))]);
    await send("saves", saves);
    await deps.rpc("done_mine");
  }
  if (todo.photos || todo.public || todo.mine) await photos(deps);
}

/** A few at a time. While the old photo store is closed, they stay where they are. */
async function photos(deps: Bring) {
  const old: string[] = (await deps.rpc("old_photos")).photos.filter((url: string) => OLD_PHOTO.test(url));
  const moved = (await Promise.all(old.map(async (from) => {
    try {
      const res = await deps.fetch(from);
      if (!res.ok) { await res.body?.cancel(); return null; }
      const to = await deps.keep(new Uint8Array(await res.arrayBuffer()));
      return to && { from, to };
    } catch { return null; }
  }))).filter((photo) => photo !== null);
  if (moved.length) await deps.rpc("moved_photos", moved as Row[]);
}
