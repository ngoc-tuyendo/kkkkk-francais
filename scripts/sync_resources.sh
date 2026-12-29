#!/usr/bin/env zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/ios/GrammaireActive/App/Resources"

rm -rf "$DEST"
mkdir -p "$DEST"

# 1. Master multi-level catalog
cp "$ROOT/data/catalog.json" "$DEST/"

# 2. All CEFR level manifests (level_a1.json, level_a2.json, level_b1.json, level_b2.json)
#    plus book CD transcripts (cd_transcripts_<level>.json) when available
for lvl_dir in "$ROOT/data/levels/"*; do
  if [[ -d "$lvl_dir" && -f "$lvl_dir/level.json" ]]; then
    lvl_id="$(basename "$lvl_dir")"
    cp "$lvl_dir/level.json" "$DEST/level_${lvl_id}.json"
    if [[ -f "$lvl_dir/cd_transcripts.json" ]]; then
      cp "$lvl_dir/cd_transcripts.json" "$DEST/cd_transcripts_${lvl_id}.json"
    fi
    if [[ -f "$lvl_dir/bilan.json" ]]; then
      cp "$lvl_dir/bilan.json" "$DEST/bilan_${lvl_id}.json"
    fi
    # Copy all available unit JSONs for this level
    if [[ -d "$lvl_dir/units" ]]; then
      for ufile in "$lvl_dir/units/"*.json(N); do
        cp "$ufile" "$DEST/"
      done
    fi
  fi
done

# 3. Shared reference packs (IPA, conjugations, offline SQLite dictionary)
cp "$ROOT/data/reference/"*.json "$DEST/"
if [[ -f "$ROOT/data/reference/dictionary_fr_vi.sqlite" ]]; then
  cp "$ROOT/data/reference/dictionary_fr_vi.sqlite" "$DEST/"
fi

# 4. Book CD audio MP3s (normalized to <level>_cd_<NN>.mp3 via cd_transcripts.json)
AUDIO_COUNT=$(python3 - "$ROOT" "$DEST" <<'PY'
import json, shutil, sys
from pathlib import Path

root = Path(sys.argv[1])
dest = Path(sys.argv[2])
copied = 0

for level_dir in sorted((root / "data" / "levels").iterdir()):
    if not level_dir.is_dir():
        continue
    lvl_id = level_dir.name
    audio_dir = root / "data" / "audios" / lvl_id
    transcripts_path = level_dir / "cd_transcripts.json"
    if not audio_dir.is_dir() or not transcripts_path.is_file():
        continue
    doc = json.loads(transcripts_path.read_text(encoding="utf-8"))
    entries = list(doc.get("tracks", []))
    if isinstance(doc.get("ipaAudio"), dict):
        entries.append(doc["ipaAudio"])
    for entry in entries:
        src_name = entry.get("sourceFile")
        out_name = entry.get("audioFile")
        if not src_name or not out_name:
            continue
        src_path = audio_dir / src_name
        if src_path.is_file():
            shutil.copy2(src_path, dest / out_name)
            copied += 1

print(copied)
PY
)

JSON_COUNT="$(ls -1 "$DEST"/*.json | wc -l | tr -d ' ')"
echo "Synced ${JSON_COUNT} multi-level JSON files and ${AUDIO_COUNT} CD audio MP3 files to $DEST"
