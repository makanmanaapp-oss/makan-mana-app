/**
 * QA-DEV17 — Feed Poll PURE validation + vote-math unit tests.
 * Run: npm test (no emulator needed).
 */
import test from "node:test";
import assert from "node:assert/strict";

import {
  applyVote,
  buildPollOptions,
  canAccessPollPost,
  isValidOptionKey,
  POLL_OPTION_LABEL_MAX,
  validateFeedPoll,
} from "../pollValidation";

test("validateFeedPoll: valid poll builds keyed options", () => {
  const r = validateFeedPoll({
    question: "Makan mana malam ni?",
    options: ["Nasi Lemak", "Roti Canai", "Laksa"],
  });
  assert.equal(r.ok, true);
  if (!r.ok) return;
  assert.equal(r.poll.question, "Makan mana malam ni?");
  assert.equal(r.poll.type, "general");
  assert.equal(r.poll.status, "open");
  assert.equal(r.poll.totalVotes, 0);
  assert.deepEqual(r.poll.options.map((o) => o.key), ["o0", "o1", "o2"]);
  assert.deepEqual(r.poll.options.map((o) => o.votes), [0, 0, 0]);
});

test("validateFeedPoll: question 2-120 enforced", () => {
  assert.equal(validateFeedPoll({question: "a", options: ["x", "y"]}).ok, false);
  assert.equal(
    validateFeedPoll({question: "a".repeat(121), options: ["x", "y"]}).ok,
    false);
  assert.equal(
    validateFeedPoll({question: "ok", options: ["x", "y"]}).ok, true);
});

test("validateFeedPoll: <2 distinct options denied", () => {
  assert.equal(validateFeedPoll({question: "Q?", options: ["only"]}).ok, false);
  assert.equal(validateFeedPoll({question: "Q?", options: []}).ok, false);
  assert.equal(
    validateFeedPoll({question: "Q?", options: ["a", "  ", ""]}).ok, false);
});

test("validateFeedPoll: blanks dropped, duplicates (case-insensitive) removed", () => {
  const r = validateFeedPoll({
    question: "Q?",
    options: ["Nasi", "  ", "nasi", "Roti", ""],
  });
  assert.equal(r.ok, true);
  if (!r.ok) return;
  assert.deepEqual(r.poll.options.map((o) => o.label), ["Nasi", "Roti"]);
});

test("validateFeedPoll: capped at 8 options", () => {
  const many = Array.from({length: 12}, (_, i) => `opt${i}`);
  const r = validateFeedPoll({question: "Q?", options: many});
  assert.equal(r.ok, true);
  if (!r.ok) return;
  assert.equal(r.poll.options.length, 8);
});

test("buildPollOptions: label truncated to max length", () => {
  const long = "x".repeat(POLL_OPTION_LABEL_MAX + 20);
  const opts = buildPollOptions([long, "y"]);
  assert.equal(opts[0].label.length, POLL_OPTION_LABEL_MAX);
});

test("validateFeedPoll: type normalized (unknown → general, known kept)", () => {
  const a = validateFeedPoll({question: "Q?", options: ["a", "b"], type: "spaceship"});
  const b = validateFeedPoll({question: "Q?", options: ["a", "b"], type: "cuisine"});
  assert.equal(a.ok && a.poll.type, "general");
  assert.equal(b.ok && b.poll.type, "cuisine");
});

const OPTS = [
  {key: "o0", label: "A", votes: 0},
  {key: "o1", label: "B", votes: 0},
];

test("applyVote: first vote increments option and total by 1", () => {
  const r = applyVote(OPTS, null, "o0");
  assert.equal(r.changed, true);
  assert.equal(r.totalDelta, 1);
  assert.equal(r.options.find((o) => o.key === "o0")?.votes, 1);
  assert.equal(r.options.find((o) => o.key === "o1")?.votes, 0);
});

test("applyVote: change vote moves count, total delta 0", () => {
  const after1 = applyVote(OPTS, null, "o0").options;
  const r = applyVote(after1, "o0", "o1");
  assert.equal(r.changed, true);
  assert.equal(r.totalDelta, 0);
  assert.equal(r.options.find((o) => o.key === "o0")?.votes, 0);
  assert.equal(r.options.find((o) => o.key === "o1")?.votes, 1);
});

test("applyVote: same option is idempotent (no change)", () => {
  const after1 = applyVote(OPTS, null, "o0").options;
  const r = applyVote(after1, "o0", "o0");
  assert.equal(r.changed, false);
  assert.equal(r.totalDelta, 0);
});

test("applyVote: counts never go negative", () => {
  const weird = [{key: "o0", label: "A", votes: 0}];
  const r = applyVote(weird, "o0", "o0");
  assert.equal(r.changed, false);
  const r2 = applyVote([{key: "o0", label: "A", votes: 5}], "o0", "o0");
  assert.equal(r2.options[0].votes, 5);
});

test("isValidOptionKey: only existing keys accepted", () => {
  assert.equal(isValidOptionKey(OPTS, "o0"), true);
  assert.equal(isValidOptionKey(OPTS, "o9"), false);
  assert.equal(isValidOptionKey(OPTS, ""), false);
  assert.equal(isValidOptionKey(OPTS, 3), false);
});

test("canAccessPollPost: public/unlisted readable by anyone signed in", () => {
  assert.equal(canAccessPollPost({visibility: "public", authorUid: "a"}, "b", false), true);
  assert.equal(canAccessPollPost({visibility: "unlisted", authorUid: "a"}, "b", false), true);
});

test("canAccessPollPost: private only by author", () => {
  assert.equal(canAccessPollPost({visibility: "private", authorUid: "a"}, "a", false), true);
  assert.equal(canAccessPollPost({visibility: "private", authorUid: "a"}, "b", false), false);
});

test("canAccessPollPost: group_only requires membership (author always ok)", () => {
  assert.equal(canAccessPollPost({visibility: "group_only", authorUid: "a"}, "b", true), true);
  assert.equal(canAccessPollPost({visibility: "group_only", authorUid: "a"}, "b", false), false);
  assert.equal(canAccessPollPost({visibility: "group_only", authorUid: "a"}, "a", false), true);
});
