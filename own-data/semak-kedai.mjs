#!/usr/bin/env node
// Semak senarai kedai (CSV) dan sediakan fail SQL untuk diimport sebagai draf.
//   node own-data/semak-kedai.mjs senarai.csv --admin emel@admin --hak "Lawatan pasukan Jan 2027"
// Alat ini tidak menyambung ke mana-mana pangkalan data.
import {createHash} from "node:crypto";
import {readFileSync, writeFileSync} from "node:fs";
import {basename} from "node:path";
import {pathToFileURL} from "node:url";

const COLUMNS = {
  nama_kedai: "display_name", cawangan: "branch_name", alamat: "address_line1", kawasan: "locality",
  bandar: "city", poskod: "postcode", negeri: "state", latitude: "latitude", longitude: "longitude",
  jenis_makanan: "primary_category", tag_masakan: "cuisine_tags", harga: "price_range", halal: "halal_status",
  bukti_halal: "halal_source", tarikh_semak_halal: "halal_verified_on", telefon: "phone",
  instagram: "instagram", tiktok: "tiktok", status: "business_status", sumber: "data_source",
};
const REQUIRED = ["nama_kedai", "alamat", "negeri", "latitude", "longitude", "jenis_makanan", "sumber"];
const WORDS = {
  harga: {"bajet": "budget", "sederhana": "mid", "premium": "premium", "mewah": "luxury", "tidak pasti": "unknown"},
  halal: {"halal disahkan": "verified_halal", "milik muslim": "muslim_owned", "tiada babi": "pork_free",
    "tidak halal": "not_halal", "tidak pasti": "unknown"},
  status: {"buka": "active", "tutup sementara": "temporarily_closed"},
  sumber: {"lawatan sendiri": "own_visit", "pemilik kedai": "owner_submitted"},
};
const STATES = ["Johor", "Kedah", "Kelantan", "Melaka", "Negeri Sembilan", "Pahang", "Perak", "Perlis", "Pulau Pinang",
  "Sabah", "Sarawak", "Selangor", "Terengganu", "Kuala Lumpur", "Labuan", "Putrajaya"];

/** CSV dengan petikan, baris baharu dalam sel, dan pemisah koma atau koma bertitik (Excel). */
export function parseCsv(text) {
  const src = text.replace(/^\uFEFF/, "");
  const first = src.split(/\r?\n/, 1)[0];
  const sep = first.split(";").length > first.split(",").length ? ";" : ",";
  const rows = [];
  let row = [], cell = "", quoted = false;
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (quoted) {
      if (c === '"' && src[i + 1] === '"') { cell += '"'; i++; } else if (c === '"') quoted = false;
      else cell += c;
    } else if (c === '"' && cell === "") quoted = true;
    else if (c === sep) { row.push(cell); cell = ""; }
    else if (c === "\n") { row.push(cell); rows.push(row); row = []; cell = ""; }
    else if (c !== "\r") cell += c;
  }
  if (quoted) throw new Error("Tanda petikan (\") tidak ditutup dalam fail.");
  if (cell !== "" || row.length) { row.push(cell); rows.push(row); }
  return rows;
}

export function convert(text) {
  const [head = [], ...body] = parseCsv(text);
  const names = head.map((h) => h.trim().toLowerCase());
  const unknown = names.filter((n) => !(n in COLUMNS));
  const missing = REQUIRED.filter((n) => !names.includes(n));
  if (unknown.length) throw new Error(`Tajuk lajur tidak dikenali: ${unknown.map((n) => n || "(kosong)").join(", ")}`);
  if (missing.length) throw new Error(`Lajur wajib tiada: ${missing.join(", ")}`);
  if (new Set(names).size !== names.length) throw new Error("Ada tajuk lajur yang berulang.");
  const rows = [], errors = [];
  body.forEach((cells, i) => {
    if (cells.every((c) => c.trim() === "")) return;
    const line = i + 2, bad = (m) => errors.push({line, message: m}), out = {}, cell = {};
    if (cells.length > names.length) bad("terlalu banyak sel; letak petikan pada teks yang mengandungi koma");
    names.forEach((n, k) => { cell[n] = (cells[k] ?? "").trim().replace(/\s+/g, " "); });
    for (const n of names) {
      let v = cell[n];
      if (!v) {
        if (REQUIRED.includes(n)) bad(`${n} kosong`);
        continue;
      }
      if (WORDS[n]) {
        const w = WORDS[n][v.toLowerCase()];
        if (!w) { bad(`${n} "${v}" tidak sah; pilih: ${Object.keys(WORDS[n]).join(", ")}`); continue; }
        v = w;
      } else if (n === "negeri") {
        const s = STATES.find((x) => x.toLowerCase() === v.toLowerCase());
        if (!s) { bad(`negeri "${v}" tidak sah; pilih: ${STATES.join(", ")}`); continue; }
        v = s;
      } else if (n === "poskod") {
        // Excel membuang sifar di depan: 1000 (Perlis) sepatutnya 01000.
        if (/^\d{4}$/.test(v)) v = `0${v}`;
        if (!/^\d{5}$/.test(v)) bad(`poskod "${v}" mesti 5 digit`);
      } else if ((n === "latitude" || n === "longitude") && !/^\d{1,3}\.\d{4,12}$/.test(v)) {
        bad(`${n} "${v}" perlu sekurang-kurangnya 4 tempat perpuluhan, contoh 3.1390`);
      } else if (n === "tarikh_semak_halal" && !/^\d{4}-\d{2}-\d{2}$/.test(v)) {
        bad(`tarikh_semak_halal "${v}" mesti dalam bentuk 2027-01-31`);
      }
      out[COLUMNS[n]] = v;
    }
    const lat = Number(out.latitude), lng = Number(out.longitude);
    if (lat && lng && !(lat >= 0.8 && lat <= 7.6 && lng >= 99.5 && lng <= 119.4)) {
      bad(lat > 99 && lng < 8 ? "latitude dan longitude tertukar" : "lokasi di luar Malaysia");
    }
    if (out.halal_status === "verified_halal" && !(out.halal_source && out.halal_verified_on)) {
      bad("\"halal disahkan\" perlu bukti_halal (no. sijil) dan tarikh_semak_halal");
    }
    if (/^contoh\b/i.test(out.display_name ?? "")) bad("ini baris contoh; padam sebelum import");
    rows.push(out);
  });
  if (!rows.length) throw new Error("Tiada kedai dalam fail.");
  if (rows.length > 1000) throw new Error("Maksimum 1000 kedai bagi satu fail; pecahkan senarai.");
  return {rows, errors};
}

const q = (s) => `'${s.replaceAll("'", "''")}'`;

/** SQL yang sama untuk fail yang sama: menjalankannya dua kali tidak menggandakan kedai. */
export function toSql(rows, {admin, rights, label}) {
  const json = JSON.stringify(rows);
  const h = createHash("sha256").update(JSON.stringify([admin, rights, label, json])).digest("hex");
  const id = `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
  return `-- ${rows.length} kedai. Langkah ini hanya menyimpan senarai untuk disemak;\n` +
    "-- tiada kedai dicipta atau diterbitkan.\n" +
    "select public.own_data_import_create_v1(\n" +
    `  (select id from public.admin_profiles where lower(email)=lower(${q(admin)}) and status='active'),\n` +
    `  '${id}', ${q(label)}, ${q(rights)},\n  ${q(json)}::jsonb);\n\n` +
    // Arahan berasingan: semakan dalam arahan yang sama tidak nampak baris yang baru disimpan.
    "select k.* from own_data_private.place_import_batches b, public.own_data_import_check_v1(b.id) k\n" +
    `  where b.request_id='${id}' order by k.row_number;\n\n` +
    "-- Selepas semakan di atas betul, buang tanda -- pada tiga baris ini untuk mencipta DRAF:\n" +
    "-- select public.own_data_import_apply_v1(b.id, b.created_by)\n" +
    `--   from own_data_private.place_import_batches b\n--   where b.request_id='${id}';\n`;
}

function main(args) {
  const opt = (n) => { const i = args.indexOf(n); return i < 0 ? "" : args[i + 1] ?? ""; };
  const file = args[0], admin = opt("--admin"), rights = opt("--hak");
  if (!file || file.startsWith("--")) {
    console.error('Guna: node own-data/semak-kedai.mjs senarai.csv [--admin emel --hak "asal data"]');
    return 2;
  }
  const {rows, errors} = convert(readFileSync(file, "utf8"));
  for (const e of errors) console.log(`Baris ${e.line}: ${e.message}`);
  console.log(`\n${rows.length} kedai dibaca, ${errors.length} masalah.`);
  if (errors.length) return 1;
  if (!admin || rights.trim().length < 8) {
    console.log("Senarai bersih. Tambah --admin dan --hak untuk menghasilkan fail SQL.");
    return 0;
  }
  const out = file.replace(/\.csv$/i, "") + ".sql";
  if (out === file) throw new Error("Fail senarai mesti berakhir dengan .csv");
  writeFileSync(out, toSql(rows, {admin, rights, label: basename(file)}));
  console.log(`Fail SQL: ${out}`);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try { process.exitCode = main(process.argv.slice(2)); } catch (e) { console.error(e.message); process.exitCode = 1; }
}
