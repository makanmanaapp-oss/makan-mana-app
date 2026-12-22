/**
 * QA-DEV17 — Feed/Status Poll: PURE validation + vote math.
 *
 * No Firestore, no I/O — unit-testable in isolation. Shared limits mirror the
 * existing Group Poll (functions/src/callable/groupPoll.ts) so feed polls and
 * group polls stay consistent, without coupling their access contracts.
 */

export const POLL_QUESTION_MIN = 2;
export const POLL_QUESTION_MAX = 120;
export const POLL_OPTION_MIN = 2;
export const POLL_OPTION_MAX = 8;
export const POLL_OPTION_LABEL_MAX = 60;

/**
 * Feed poll "type" is an OPTIONAL tag (defaults to "general"). Superset of the
 * group poll types so a group-derived poll would validate too.
 */
export const FEED_POLL_TYPES = [
  "general",
  "restaurant",
  "cuisine",
  "time",
  "budget",
  "menu",
  "location",
  "health_friendly",
];

export interface PollOption {
  key: string;
  label: string;
  votes: number;
}

export interface ValidatedPoll {
  question: string;
  type: string;
  options: PollOption[];
  totalVotes: number;
  status: "open";
}

export type PollValidation =
  | {ok: true; poll: ValidatedPoll}
  | {ok: false; code: string; message: string};

export function cleanPollQuestion(q: unknown): string {
  return typeof q === "string" ? q.trim() : "";
}

export function normalizePollType(t: unknown): string {
  return typeof t === "string" && FEED_POLL_TYPES.includes(t) ? t : "general";
}

/**
 * Clean → trim → drop blanks → cap label length → drop case-insensitive
 * duplicates → cap at POLL_OPTION_MAX. Keys are re-indexed (o0..oN) AFTER
 * cleaning so they always match the final option order.
 */
export function buildPollOptions(rawOptions: unknown): PollOption[] {
  if (!Array.isArray(rawOptions)) return [];
  const seen = new Set<string>();
  const labels: string[] = [];
  for (const raw of rawOptions) {
    if (typeof raw !== "string") continue;
    const label = raw.trim().slice(0, POLL_OPTION_LABEL_MAX);
    if (label.length === 0) continue;
    const norm = label.toLowerCase();
    if (seen.has(norm)) continue;
    seen.add(norm);
    labels.push(label);
    if (labels.length >= POLL_OPTION_MAX) break;
  }
  return labels.map((label, i) => ({key: `o${i}`, label, votes: 0}));
}

/** Server-authoritative feed-poll validation. */
export function validateFeedPoll(input: {
  question?: unknown;
  type?: unknown;
  options?: unknown;
}): PollValidation {
  const question = cleanPollQuestion(input.question);
  if (question.length < POLL_QUESTION_MIN ||
      question.length > POLL_QUESTION_MAX) {
    return {
      ok: false,
      code: "invalid-argument",
      message: `Soalan ${POLL_QUESTION_MIN}-${POLL_QUESTION_MAX} aksara.`,
    };
  }
  const options = buildPollOptions(input.options);
  if (options.length < POLL_OPTION_MIN) {
    return {
      ok: false,
      code: "invalid-argument",
      message: `Perlu sekurang-kurangnya ${POLL_OPTION_MIN} pilihan berbeza.`,
    };
  }
  return {
    ok: true,
    poll: {
      question,
      type: normalizePollType(input.type),
      options,
      totalVotes: 0,
      status: "open",
    },
  };
}

export function isValidOptionKey(
  options: ReadonlyArray<{key: string}>,
  optionKey: unknown,
): boolean {
  return typeof optionKey === "string" &&
    options.some((o) => o.key === optionKey);
}

/**
 * PURE vote math (no I/O). Given the current options and a user's previous +
 * new choice, return the updated options and the delta to apply to totalVotes.
 *
 * - First-time vote:            totalDelta = +1
 * - Change vote (prev != new):  totalDelta =  0 (one option -1, another +1)
 * - Idempotent (prev == new):   changed = false, options untouched
 * Counts never go negative.
 */
export function applyVote(
  options: ReadonlyArray<PollOption>,
  prevKey: string | null,
  newKey: string,
): {options: PollOption[]; totalDelta: number; changed: boolean} {
  if (prevKey === newKey) {
    return {options: options.map((o) => ({...o})), totalDelta: 0, changed: false};
  }
  const updated = options.map((o) => {
    let votes = o.votes ?? 0;
    if (o.key === newKey) votes += 1;
    if (o.key === prevKey) votes -= 1;
    return {...o, votes: Math.max(0, votes)};
  });
  return {options: updated, totalDelta: prevKey ? 0 : 1, changed: true};
}

/**
 * Access gate for VOTING/reading a feed poll — mirrors the Firestore rules
 * `canReadPostData`: a user who cannot read the post cannot vote on it.
 * `isGroupMember` is only consulted for group_only polls.
 */
export function canAccessPollPost(
  post: {authorUid?: string; visibility?: string},
  uid: string,
  isGroupMember: boolean,
): boolean {
  if (post.authorUid === uid) return true;
  const vis = post.visibility ?? "public";
  if (vis === "group_only") return isGroupMember;
  return vis === "public" || vis === "unlisted";
}
