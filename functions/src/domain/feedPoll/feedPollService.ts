/**
 * QA-DEV17 — Feed/Status Poll: Firestore write paths (create / vote / close).
 *
 * Server-authoritative. Injectable Firestore + FieldValue so the SAME code runs
 * in production and against the Firestore emulator in tests (mirrors
 * domain/calorieScan/firestoreScanStore.ts). Access/auth/identity resolution
 * lives in the callable wrapper; here we only write validated data.
 *
 * Feed polls are ordinary feed_posts docs (postType:"poll") so they inherit the
 * existing post read rules, moderation, delete and feed rendering. Votes are a
 * subcollection feed_posts/{postId}/pollVotes/{uid} written ONLY here.
 */
import type {Firestore} from "firebase-admin/firestore";

import {
  applyVote,
  isValidOptionKey,
  PollOption,
  ValidatedPoll,
} from "./pollValidation";

interface FieldValueLike {
  serverTimestamp(): unknown;
  increment(n: number): unknown;
}

/** Domain error with a callable-mappable code (kept off firebase-functions). */
export class PollError extends Error {
  constructor(public readonly code: string, message: string) {
    super(message);
    this.name = "PollError";
  }
}

export interface PollAuthor {
  uid: string;
  displayName: string;
  username: string | null;
  photoUrl: string | null;
  avatarPreset: string | null;
}

/**
 * Create a feed poll post. Mirrors createFeedPost's feed_posts shape so the
 * poll is a first-class post (visibility/moderation/delete/like/comment).
 * Returns the new postId.
 */
export async function createFeedPollPost(
  db: Firestore,
  FieldValue: FieldValueLike,
  args: {
    author: PollAuthor;
    text: string;
    poll: ValidatedPoll;
    visibility: string;
    groupId: string | null;
    timeSlot: string;
  },
): Promise<string> {
  const {author, text, poll, visibility, groupId, timeSlot} = args;
  const ref = await db.collection("feed_posts").add({
    avatarPreset: author.avatarPreset,
    type: "status",
    postType: "poll",
    authorUid: author.uid,
    displayName: author.displayName,
    username: author.username,
    photoUrl: author.photoUrl,
    text,
    imageUrl: null,
    imageUrls: null,
    mediaCount: 0,
    groupId: groupId && groupId.length > 0 ? groupId : null,
    visibility,
    payload: null,
    poll: {
      question: poll.question,
      type: poll.type,
      options: poll.options,
      totalVotes: 0,
      status: "open",
    },
    placeId: null,
    placeName: null,
    emoji: "🗳️",
    likeCount: 0,
    likedBy: [],
    commentCount: 0,
    commentEnabled: true,
    timeSlot,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  });

  // Match createFeedPost: postsCount only for public non-group posts.
  if ((!groupId || groupId.length === 0) && visibility === "public") {
    await db
      .collection("public_profiles")
      .doc(author.uid)
      .set({postsCount: FieldValue.increment(1)}, {merge: true});
  }
  return ref.id;
}

interface PollPostData {
  postType?: string;
  poll?: {
    question?: string;
    type?: string;
    options?: PollOption[];
    totalVotes?: number;
    status?: string;
  };
  authorUid?: string;
}

/**
 * Cast a vote transactionally. One current vote per user; changing vote moves
 * the count atomically (old -1, new +1, total unchanged). Idempotent when the
 * same option is re-picked. Never double-counts, never goes negative.
 */
export async function voteFeedPollTx(
  db: Firestore,
  FieldValue: FieldValueLike,
  args: {postId: string; uid: string; optionKey: string},
): Promise<{status: "OK" | "NOOP"}> {
  const {postId, uid, optionKey} = args;
  const postRef = db.collection("feed_posts").doc(postId);
  const voteRef = postRef.collection("pollVotes").doc(uid);

  return db.runTransaction(async (tx) => {
    const postSnap = await tx.get(postRef);
    if (!postSnap.exists) throw new PollError("not-found", "Undian tiada.");
    const data = postSnap.data() as PollPostData;
    const poll = data.poll;
    if (data.postType !== "poll" || !poll || !Array.isArray(poll.options)) {
      throw new PollError("failed-precondition", "Post ini bukan undian.");
    }
    if (poll.status !== "open") {
      throw new PollError("failed-precondition", "Undian sudah ditutup.");
    }
    if (!isValidOptionKey(poll.options, optionKey)) {
      throw new PollError("invalid-argument", "Pilihan tidak sah.");
    }
    const voteSnap = await tx.get(voteRef);
    const prevKey = voteSnap.exists ?
      ((voteSnap.data() as {optionKey?: string}).optionKey ?? null) :
      null;
    const {options, totalDelta, changed} = applyVote(
      poll.options, prevKey, optionKey);
    if (!changed) return {status: "NOOP"};
    tx.set(
      postRef,
      {
        poll: {
          ...poll,
          options,
          totalVotes: Math.max(0, (poll.totalVotes ?? 0) + totalDelta),
        },
        updatedAt: FieldValue.serverTimestamp(),
      },
      {merge: true},
    );
    tx.set(voteRef, {
      uid,
      optionKey,
      updatedAt: FieldValue.serverTimestamp(),
    });
    return {status: "OK"};
  });
}

/**
 * QA-DEV18 — Hard-delete a feed poll's vote subcollection in bounded batches.
 *
 * Server-side ONLY. Idempotent (0 votes → returns 0). Touches ONLY
 * feed_posts/{postId}/pollVotes — never another post and never a Group Poll
 * (groups/{gid}/polls/{pid}/votes lives under a different path). Returns the
 * number of vote docs removed (for verification; no voter UIDs surfaced).
 */
export async function deletePollVotes(
  db: Firestore,
  postId: string,
  opts: {batchSize?: number} = {},
): Promise<number> {
  const batchSize = opts.batchSize ?? 300;
  const votesRef = db
    .collection("feed_posts")
    .doc(postId)
    .collection("pollVotes");
  let deleted = 0;
  // Bounded loop: page → batch-delete → repeat until drained. No unbounded op.
  for (;;) {
    const snap = await votesRef.limit(batchSize).get();
    if (snap.empty) break;
    const batch = db.batch();
    for (const d of snap.docs) batch.delete(d.ref);
    await batch.commit();
    deleted += snap.size;
    if (snap.size < batchSize) break;
  }
  return deleted;
}

/** Close a feed poll (author or admin). Closed polls reject further votes. */
export async function closeFeedPollTx(
  db: Firestore,
  FieldValue: FieldValueLike,
  args: {postId: string; uid: string; isAdmin: boolean},
): Promise<{status: "OK"}> {
  const {postId, uid, isAdmin} = args;
  const postRef = db.collection("feed_posts").doc(postId);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(postRef);
    if (!snap.exists) throw new PollError("not-found", "Undian tiada.");
    const data = snap.data() as PollPostData;
    if (data.postType !== "poll" || !data.poll) {
      throw new PollError("failed-precondition", "Post ini bukan undian.");
    }
    if (data.authorUid !== uid && !isAdmin) {
      throw new PollError("permission-denied", "Tak dibenarkan tutup undian.");
    }
    tx.set(
      postRef,
      {
        poll: {...data.poll, status: "closed"},
        updatedAt: FieldValue.serverTimestamp(),
      },
      {merge: true},
    );
    return {status: "OK"};
  });
}
