#!/usr/bin/env bash
# Pasang empat fungsi yang membaca kedai dari Supabase, dan tiada yang lain.
#
#   scripts/pasang_kedai_supabase.sh own_data_prod.json --siapkan   # bina sahaja
#   scripts/pasang_kedai_supabase.sh own_data_prod.json --cuba      # semak dengan Firebase, tidak memasang
#   scripts/pasang_kedai_supabase.sh own_data_prod.json --pasang    # pasang
#
# Fungsi ini dipasang sebagai codebase "own-shops", berasingan daripada fungsi
# sedia ada. Aplikasi lama tidak memanggilnya.
set -euo pipefail

PROJECT="${MM_FIREBASE_PROJECT:-makanmana-c59f3}"
FIREBASE_TOOLS="firebase-tools@16.0.1"
settings="${1:-}"
mode="${2:-}"
case "$mode" in --siapkan|--cuba|--pasang) ;; *) settings="" ;; esac
if [ -z "$settings" ] || [ ! -f "$settings" ]; then
  echo "Guna: $0 <own_data_prod.json> --siapkan|--cuba|--pasang" >&2
  exit 2
fi

if [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 22 ]; then
  echo "Perlukan Node 22 atau lebih baharu. Cuba: nvm install 22" >&2
  exit 2
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stage="$root/functions/.own-shops"
settings="$(cd "$(dirname "$settings")" && pwd)/$(basename "$settings")"

cd "$root/functions"
[ -d node_modules ] || npm ci --no-audit --no-fund
npm run --silent build

rm -rf "$stage"
mkdir -p "$stage/functions"
cp -R lib "$stage/functions/lib"
cp package-lock.json "$stage/functions/"

node - "$settings" "$stage" <<'JS'
const fs = require("fs");
const path = require("path");
const [settingsPath, stage] = process.argv.slice(2);
const settings = JSON.parse(fs.readFileSync(settingsPath, "utf8"));
const url = settings.MM_OWN_DATA_URL;
const key = settings.MM_OWN_DATA_PUBLISHABLE_KEY;
if (!/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(url ?? "")) throw new Error("MM_OWN_DATA_URL tidak sah");
// Kunci awam sahaja. Kunci rahsia Supabase tidak boleh masuk ke sini.
if (!/^sb_publishable_[\w-]+$/.test(key ?? "")) throw new Error("MM_OWN_DATA_PUBLISHABLE_KEY mesti kunci awam");
const out = (name, value) => fs.writeFileSync(path.join(stage, name), value);
const pkg = JSON.parse(fs.readFileSync("package.json", "utf8"));
pkg.main = "lib/ownShops.js";
delete pkg.scripts;
out("functions/package.json", JSON.stringify(pkg, null, 2) + "\n");
out("functions/.env", `OWN_DATA_URL=${url}\nOWN_DATA_PUBLISHABLE_KEY=${key}\n`);
out("firebase.json", JSON.stringify({
  functions: [{source: "functions", codebase: "own-shops", ignore: ["node_modules", ".git"]}],
}, null, 2) + "\n");
JS
ln -s "$root/functions/node_modules" "$stage/functions/node_modules"

echo "Sedia di $stage"
[ "$mode" = "--siapkan" ] && exit 0
cd "$stage"
args=(deploy --only functions:own-shops --project "$PROJECT")
[ "$mode" = "--cuba" ] && args+=(--dry-run)
npx -y "$FIREBASE_TOOLS" "${args[@]}"
