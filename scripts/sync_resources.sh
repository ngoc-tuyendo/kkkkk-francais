#!/usr/bin/env zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/ios/GrammaireActive/App/Resources"

rm -rf "$DEST"
mkdir -p "$DEST"

# 1. Master multi-level catalog
cp "$ROOT/data/catalog.json" "$DEST/"

# 2. All CEFR level manifests (level_a1.json, level_a2.json, level_b1.json, level_b2.json)
for lvl_dir in "$ROOT/data/levels/"*; do
  if [[ -d "$lvl_dir" && -f "$lvl_dir/level.json" ]]; then
    lvl_id="$(basename "$lvl_dir")"
    cp "$lvl_dir/level.json" "$DEST/level_${lvl_id}.json"
    # Copy all available unit JSONs for this level
    if [[ -d "$lvl_dir/units" ]]; then
      for ufile in "$lvl_dir/units/"*.json(N); do
        cp "$ufile" "$DEST/"
      done
    fi
  fi
done

# 3. Shared reference packs (IPA, conjugations)
cp "$ROOT/data/reference/"*.json "$DEST/"

echo "Synced $(ls -1 "$DEST"/*.json | wc -l | tr -d ' ') multi-level JSON files to $DEST"
