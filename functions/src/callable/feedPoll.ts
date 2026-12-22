import {HttpsError, onCall} from "firebase-functions/v2/https";
import {requireActiveAuth} from "../utils/requireActiveAuth";

import {db, FieldValue} from "../config/firebase";
import {
  canAccessPollPost,
  validateFeedPoll,
} from "../domain/feedPoll/pollValidation";
import {
  closeFeedPollTx,
  createFeedPollPost,
  PollAuthor,
  PollError,
  voteFeedPollTx,
} from "../domain/feedPoll/feedPollService";
import {logEvent} from "../services/eventService";
import {currentTimeSlot} from "../utils/timeSlot";

/**
 * QA-DEV17 — Feed/Status Poll callables. Poll is now a normal feed post
 * (postType:"poll") — NOT group-scoped. Group Poll (groupPoll.ts) is unchanged.
 */

const MAX_TEXT_LENGTH = 500;
const FEED_VISIBILITIES = ["public", "private", "unlisted", "group_only"];

/** PollError → HttpsError (same codes/messages the client expects). */
function toHttps(e: unknown): HttpsError {
  if (e instanceof PollError) return new HttpsError(e.code as never, e.message);
  if (e instanceof HttpsError) return e;
  throw e;
}

async function resolveAuthor(uid: string): Promise<PollAuthor> {
  const userSnap = await db.collection("users").doc(uid).get();
  const email = (userSnap.data()?.email as string | undefined) ?? "";
  const displayName =
    (userSnap.data()?.displayName as string | undefined) ||
    (email.includes("@") ? email.split("@")[0] : "Foodie");
  return {
    uid,
    displayName,
    username: (userSnap.data()?.username as string | undefined) ?? null,
    photoUrl: (userSnap.data()?.photoUrl as string | undefined) ?? null,
    avatarPreset:
      (userSnap.data()?.avatarPreset as string | undefined) ?? null,
  };
}

async function isGroupMember(groupId: string, uid: string): Promise<boolean> {
  if (!groupId) return false;
  const snap = await db
    .collection("groups")
    .doc(groupId)
    .collection("members")
    .doc(uid)
    .get();
  return snap.exists;
}

/** Cipta undian sebagai post feed (Status/awam) — tiada keperluan grup. */
export const createFeedPoll = onCall(async (request) => {
  const uid = await requireActiveAuth(request);
  const input = (request.data ?? {}) as {
    question?: unknown;
    type?: unknown;
    options?: unknown;
    text?: unknown;
    visibility?: unknown;
    groupId?: unknown;
  };

  const result = validateFeedPoll(input);
  if (!result.ok) throw new HttpsError(result.code as never, result.message);

  const text =
    typeof input.text === "string" ?
      input.text.trim().slice(0, MAX_TEXT_LENGTH) :
      "";

  const groupId =
    typeof input.groupId === "string" ? input.groupId.trim() : "";

  // Grup: mesti ahli + grup belum dipadam; keterlihatan dipaksa group_only.
  let visibility =
    typeof input.visibility === "string" &&
    FEED_VISIBILITIES.includes(input.visibility) ?
      input.visibility :
      "public";
  if (groupId.length > 0) {
    const gRef = db.collection("groups").doc(groupId);
    const [gSnap, member] = await Promise.all([
      gRef.get(),
      gRef.collection("members").doc(uid).get(),
    ]);
    if ((gSnap.data()?.status as string | undefined) === "deleted") {
      throw new HttpsError("failed-precondition", "Grup telah dipadam.");
    }
    if (!member.exists) {
      throw new HttpsError("permission-denied", "Sertai grup dahulu.");
    }
    visibility = "group_only";
  } else if (visibility === "group_only") {
    // group_only tanpa groupId tidak sah.
    visibility = "public";
  }

  const author = await resolveAuthor(uid);
  const postId = await createFeedPollPost(db, FieldValue, {
    author,
    text,
    poll: result.poll,
    visibility,
    groupId: groupId.length > 0 ? groupId : null,
    timeSlot: currentTimeSlot(),
  });

  await logEvent({
    userId: uid,
    eventType: "feed_poll_created",
    metadata: {postId, visibility, optionCount: result.poll.options.length},
  });
  return {status: "OK", postId};
});

/** Undi feed poll — satu undi per pengguna; ikut keterlihatan post. */
export const voteFeedPoll = onCall(async (request) => {
  const uid = await requireActiveAuth(request);
  const {postId, optionKey} = (request.data ?? {}) as {
    postId?: string;
    optionKey?: string;
  };
  if (!postId || !optionKey) {
    throw new HttpsError("invalid-argument", "Data tidak lengkap.");
  }

  // Access gate: user yang tak boleh baca post tak boleh undi (elak TOCTOU
  // pada privasi; status/pilihan disemak semula dalam transaksi).
  const postSnap = await db.collection("feed_posts").doc(postId).get();
  if (!postSnap.exists) throw new HttpsError("not-found", "Undian tiada.");
  const data = postSnap.data() as {
    postType?: string;
    visibility?: string;
    authorUid?: string;
    groupId?: string | null;
  };
  if (data.postType !== "poll") {
    throw new HttpsError("failed-precondition", "Post ini bukan undian.");
  }
  const member =
    data.visibility === "group_only" && data.groupId ?
      await isGroupMember(data.groupId, uid) :
      false;
  if (!canAccessPollPost(data, uid, member)) {
    throw new HttpsError("permission-denied", "Tiada akses undian ini.");
  }

  try {
    return await voteFeedPollTx(db, FieldValue, {postId, uid, optionKey});
  } catch (e) {
    throw toHttps(e);
  }
});

/** Tutup feed poll (pengarang atau admin). */
export const closeFeedPoll = onCall(async (request) => {
  const uid = await requireActiveAuth(request);
  const {postId} = (request.data ?? {}) as {postId?: string};
  if (!postId) throw new HttpsError("invalid-argument", "postId perlu.");

  const userSnap = await db.collection("users").doc(uid).get();
  const isAdmin = userSnap.data()?.isAdmin === true;

  try {
    return await closeFeedPollTx(db, FieldValue, {postId, uid, isAdmin});
  } catch (e) {
    throw toHttps(e);
  }
});
