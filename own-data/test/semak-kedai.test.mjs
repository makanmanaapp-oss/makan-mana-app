import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import test from "node:test";
import {convert, parseCsv, toSql} from "../semak-kedai.mjs";

const template = readFileSync(new URL("../templat-kedai.csv", import.meta.url), "utf8");
const good = template.replaceAll("CONTOH ", "");

test("templat sah, tetapi baris contohnya tidak boleh terimport", () => {
  assert.equal(convert(good).errors.length, 0);
  assert.equal(convert(template).errors.length, 2);
  assert.equal(convert(good).rows[0].price_range, "budget");
});

test("fail Excel: BOM, koma bertitik, petikan, CRLF dan baris kosong", () => {
  assert.deepEqual(parseCsv('\uFEFFa;b\r\n"x;1";"kata ""ya"""\r\n;\r\n'), [["a", "b"], ["x;1", 'kata "ya"'], ["", ""]]);
  assert.throws(() => parseCsv('a\n"b'), /petikan/);
});

test("sifar hadapan poskod dipulihkan", () => {
  assert.equal(convert(good.replace("43000", "1000")).rows[0].postcode, "01000");
});

for (const [name, from, to, expected] of [
  ["lokasi tertukar", "2.9935,101.7874", "101.7874,2.9935", /tertukar/],
  ["luar Malaysia", "2.9935,101.7874", "13.7563,100.5018", /luar Malaysia/],
  ["koordinat kasar", "2.9935", "2.9", /perpuluhan/],
  ["halal disahkan tanpa bukti", "milik muslim", "halal disahkan", /bukti_halal/],
  ["sumber Google", "lawatan sendiri", "google", /sumber/],
  ["negeri salah", ",Selangor,", ",Selangar,", /negeri/],
]) {
  test(`ditolak: ${name}`, () => {
    const {errors} = convert(good.replace(from, to));
    assert.ok(errors.some((e) => e.line === 2 && expected.test(e.message)), JSON.stringify(errors));
  });
}

test("lajur tidak dikenali atau hilang dihentikan", () => {
  assert.throws(() => convert(good.replace("nama_kedai", "nama")), /tidak dikenali: nama/);
  assert.throws(() => convert("nama_kedai\nA"), /Lajur wajib tiada/);
});

test("SQL: petikan dilepaskan, ID tetap bagi fail sama, dan langkah draf dimatikan", () => {
  const {rows} = convert(good.replace("Warung Satu", "Mak Cik's"));
  const options = {admin: "a@example.test", rights: "Lawatan pasukan", label: "x.csv"};
  const sql = toSql(rows, options);
  assert.match(sql, /Mak Cik''s/);
  assert.equal(sql, toSql(rows, options));
  assert.ok(sql.split("\n").every((l) => !l.includes("own_data_import_apply_v1") || l.startsWith("--")));
});
