import {strict as assert} from "node:assert";
import {test} from "node:test";

import {applyVouch, parseVouchInput, readVouchStats, storedVouch} from "../placeVouch";

test("input: hanya bentuk yang dikenali diterima", () => {
  assert.deepEqual(parseVouchInput({recommend: null}), {kind: "remove"});
  assert.deepEqual(parseVouchInput({recommend: true, tags: ["tasty", "tasty"]}),
    {kind: "set", vouch: {recommend: true, tags: ["tasty"]}});
  assert.deepEqual(parseVouchInput({recommend: false, tags: ["clean"]}),
    {kind: "set", vouch: {recommend: false, tags: []}});
  for (const bad of [undefined, {}, {recommend: "yes"}, {recommend: true, tags: ["best"]},
    {recommend: true, tags: "tasty"}, {recommend: true, tags: Array(6).fill("tasty")}]) {
    assert.equal(parseVouchInput(bad), null);
  }
});

test("undi sama dua kali tidak mengira dua kali; tukar dan buang kekal tepat", () => {
  const up = storedVouch({recommend: true, tags: ["tasty", "clean"]})!;
  const down = storedVouch({recommend: false})!;
  let s = applyVouch(readVouchStats(undefined), null, up);
  assert.equal(s.up, 1);
  s = applyVouch(s, up, up);
  assert.deepEqual([s.up, s.down, s.tags.tasty, s.tags.clean], [1, 0, 1, 1]);
  s = applyVouch(s, up, down);
  assert.deepEqual([s.up, s.down, s.tags.tasty], [0, 1, 0]);
  s = applyVouch(s, down, null);
  assert.deepEqual([s.up, s.down], [0, 0]);
});

test("agregat rosak tidak pernah menjadi negatif", () => {
  const s = readVouchStats({up: -4, down: "x", tags: {tasty: NaN}});
  assert.deepEqual([s.up, s.down, s.tags.tasty], [0, 0, 0]);
  assert.equal(applyVouch(s, {recommend: true, tags: ["tasty"]}, null).up, 0);
});
