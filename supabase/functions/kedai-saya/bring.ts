// Brings the older Threads and group records over from the service used before,
// once.
//
// It reads with the sign-in of the person who asks, so the rules over there
// decide what may be read: everybody's public posts, only that person's own
// private ones, blocks and saved posts, and the groups they are a member of.

const ROOT = "https://firestore.googleapis.com/v1/projects/makanmana-c59f3/databases/(default)/documents";
const OLD_PHOTO = /^https:\/\/firebasestorage\.googleapis\.com\/v0\/b\/makanmana-c59f3\.(firebasestorage\.app|appspot\.com)\/o\/[!-~]+$/;
const PAGE = 300, PAGES = 20;

// deno-lint-ignore no-explicit-any
type Json = any;
export type Row = Record<string, Json>;
export type Bring = {
  fetch: (url: string, init?: RequestInit) => Promise<Response>;
  rpc: (part: string, rows?: Row[]) => Promise<Json>;
  /** The same for groups. */
  groups: (part: string, rows?: Row[]) => Promise<Json>;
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
  /** [where] names a list of values as `{ has: value }`. */
  const find = async (parent: string, collection: string, where: Row, order?: "ASCENDING" | "DESCENDING", deep = false) => {
    const rows: Row[] = [];
    const filters = Object.entries(where).map(([fieldPath, value]) => ({
      fieldFilter: { field: { fieldPath }, op: value.has ? "ARRAY_CONTAINS" : "EQUAL", value: { stringValue: value.has ?? value } },
    }));
    for (let n = 0; n < PAGES; n++) {
      const found = (await ask(`${parent}:runQuery`, {
        structuredQuery: {
          from: [{ collectionId: collection, ...(deep ? { allDescendants: true } : {}) }], limit: PAGE, offset: n * PAGE,
          where: filters.length === 1 ? filters[0] : { compositeFilter: { op: "AND", filters } },
          ...(order ? { orderBy: [{ field: { fieldPath: "createdAt" }, direction: order }] } : {}),
        },
      })).filter((answer: Json) => answer.document);
      rows.push(...found.map((answer: Json) => ({ ...row(answer.document), ...(deep ? { _path: String(answer.document.name) } : {}) })));
      if (found.length < PAGE) break;
    }
    return rows;
  };
  const send = async (part: string, rows: Row[], to = deps.rpc) => {
    for (let at = 0; at < rows.length; at += 200) await to(part, rows.slice(at, at + 200));
  };
  // Posts of a group come with the group.
  const posts = async (found: Row[], group?: string) => {
    const wanted = found.filter((post) => post.status === "active" && (post.groupId || undefined) === group && post.authorUid);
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

  // Each group once, by the first member who comes.
  if ((await deps.groups("begin")).mine) {
    const me = encodeURIComponent(uid);
    const ids = (await find("", "members", { uid }, undefined, true)).map((member) => /\/documents\/groups\/([^/]+)\/members\/[^/]+$/.exec(member._path)?.[1]).filter((id) => id !== undefined);
    const taken = await deps.groups("begin", ids.map((id) => ({ id })));
    for (const id of taken.groups as string[]) {
      const at = `groups/${encodeURIComponent(id)}`, groupId = id;
      const group = fields((await ask(`/${at}`)).fields);
      // One that was deleted over there is only marked as done.
      if (group.name && group.status !== "deleted") {
        const [members, status, polls] = await Promise.all([list(`${at}/members`), list(`${at}/status`), list(`${at}/polls`)]);
        const votes = await Promise.all(polls.map(async (poll) => (await list(`${at}/polls/${encodeURIComponent(poll.id)}/votes`)).map((vote) => ({ ...vote, uid: vote.id, pollId: poll.id }))));
        const to = deps.groups;
        await send("groups", [{ ...group, id }], to);
        await send("members", members.map((member) => ({ ...member, uid: member.id, groupId, ownerUid: group.ownerUid })), to);
        await send("status", status.map((one) => ({ ...one, uid: one.id, groupId })), to);
        await send("polls", polls.map((poll) => ({ ...poll, groupId })), to);
        await send("votes", votes.flat(), to);
        await posts(await find("", "feed_posts", { groupId, status: "active" }, "DESCENDING"), id);
      }
      await deps.groups("done", [{ id }]);
    }
    const [invites, bills] = await Promise.all([
      find("", "group_invites", { inviteeUid: uid, status: "pending" }), find("", "group_bills", { participantUids: { has: uid } }, "DESCENDING"),
    ]);
    await send("invites", invites, deps.groups);
    await send("bills", bills, deps.groups);
    // Somebody else is bringing one of them: look again next time.
    if (!taken.waiting) await deps.groups("done_mine");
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
