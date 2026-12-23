#!/usr/bin/env python3
"""
Align book CD MP3 tracks (data/audios/<level>/) with cd_transcripts.json and unit JSON exercises.

Capabilities:
  1. --map-tracks: Scans data/audios/<level>/ and binds trackNumber (1..42), sourceFile,
     canonical bundle audioFile ('a1_cd_01.mp3'), and exact durationSec into cd_transcripts.json.
  2. --align-items: Detects exact speech bursts using native macOS AVFoundation
     (scripts/detect_audio_segments.swift) and uses Gemini multimodal audio structured output
     to map each numbered exercise item to exact silence-snapped [startSec, endSec] timestamps.
  3. --inject-units: Writes audioFile, cdTrackNumber, audioStartSec, audioEndSec, and
     audioTranscriptFr into every matching unit JSON under data/levels/<level>/units/.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

PIPELINE_DIR = Path(__file__).resolve().parent / "pipeline"
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

from book_utils import (  # noqa: E402
    REPO_ROOT,
    get_book_config,
    load_books_config,
    load_dotenv,
    load_json,
    save_json,
    verify_cd_transcripts_timings,
)

TRACK_NUM_RE = re.compile(r"(?:^|[\s_\-])(?:traccia|track|piste|cd\d*[_\-\s]*)?0*(\d{1,3})\b", re.IGNORECASE)

ALIGN_SYSTEM_INSTRUCTION = """\
You are a precision French audio alignment engineer aligning textbook CD recordings
from "Grammaire active" to their numbered exercise items.

You are given:
1. The MP3 audio recording of ONE exercise track.
2. The ordered list of exercise items (1..N) from the book.
3. A table of exact waveform-detected speech segments (`segIndex`, `startSec`, `endSec`)
   measured directly from the MP3 silence gaps.

Your job:
- Listen to the MP3 carefully. Note that EVERY track begins with a narrator intro
  "Unité X. Exercice Y." lasting ~4.5 to 6.0 seconds — this intro MUST BE EXCLUDED
  from item 1 (item 1 NEVER starts before 5.5s!). Ignore any segment marked `[INTRO - SKIP]`.
- For each numbered item (itemIndex 1..N), find the exact `startSegIndex` and `endSegIndex`
  in the speech segment table that cover the spoken French sentence/word for that item!
- Important: The narrator almost always says the item number ("1", "2", "3"...) in a short
  (~0.3s-0.7s) segment right before the spoken French sentence.
  * When the item number is in a separate segment, set `startSegIndex` to the **spoken French
    sentence segment** (NOT the digit segment), so the learner hears clean French speech!
  * Pay close attention to the exact timing in the audio so you NEVER shift items off by one!
  * If a spoken dialogue (e.g. Q&A) spans two consecutive segments after the item number,
    set `startSegIndex` to the question segment and `endSegIndex` to the answer segment!
  * If an exercise has multiple items spoken inside a single long segment (no silence gap
    between them), provide exact `fallbackStartSec` and `fallbackEndSec` in seconds.
- Items MUST be strictly ordered in time (non-decreasing start time) and cover ALL N items.
"""


def find_audio_files(audio_dir: Path) -> dict[int, Path]:
    tracks: dict[int, Path] = {}
    if not audio_dir.is_dir():
        return tracks
    for entry in sorted(audio_dir.iterdir()):
        if entry.suffix.lower() not in {".mp3", ".m4a", ".wav"}:
            continue
        # Prefer leading digits ("01 Traccia 1.mp3"), otherwise match "Track 01" / "Piste 01"
        m_lead = re.match(r"^0*(\d{1,3})\b", entry.stem)
        if m_lead:
            tracks[int(m_lead.group(1))] = entry
            continue
        m = TRACK_NUM_RE.search(entry.stem)
        if m:
            tracks[int(m.group(1))] = entry
    return tracks


def align_single_track_heuristic(
    audio_path: Path,
    track: dict[str, Any],
    intro_cutoff_sec: float = 5.4,
) -> list[dict[str, Any]] | None:
    """
    Zero-token waveform-only chunker using AVFoundation silence bursts.
    Succeeds automatically when post-intro speech bursts cleanly match item count (N or 2*N with digit prompts).
    Returns None if manual/Gemini alignment is safer.
    """
    items = expand_track_items(track)
    if not items:
        return None
    min_silence = 0.25 if len(items) >= 10 and all(len(x.split()) <= 2 for x in items) else 0.40
    analysis = analyze_audio_segments(audio_path, min_silence=min_silence)
    segs = [s for s in analysis["segments"] if float(s["endSec"]) >= intro_cutoff_sec]
    n = len(items)
    if len(segs) == n:
        return [
            {
                "itemIndex": idx,
                "textFr": items[idx - 1],
                "startSec": round(float(s["startSec"]), 2),
                "endSec": round(float(s["endSec"]), 2),
            }
            for idx, s in enumerate(segs, start=1)
        ]
    # Common ELI pattern: short spoken digit (<0.9s) followed by spoken French sentence
    if len(segs) == 2 * n:
        pairs_ok = all(float(segs[2 * i]["durationSec"]) <= 1.0 for i in range(n))
        if pairs_ok:
            return [
                {
                    "itemIndex": i + 1,
                    "textFr": items[i],
                    "startSec": round(float(segs[2 * i + 1]["startSec"]), 2),
                    "endSec": round(float(segs[2 * i + 1]["endSec"]), 2),
                }
                for i in range(n)
            ]
    return None


def analyze_audio_segments(audio_path: Path, min_silence: float = 0.40) -> dict[str, Any]:
    script = REPO_ROOT / "scripts" / "detect_audio_segments.swift"
    cmd = [
        "swift",
        "-module-cache-path",
        "/tmp/swift-mod-cache",
        str(script),
        "--audio",
        str(audio_path),
        "--min-silence",
        str(min_silence),
    ]
    env = os.environ.copy()
    env.setdefault("CLANG_MODULE_CACHE_PATH", "/tmp/clang-mod-cache")
    env.setdefault("SWIFT_MODULECACHE_PATH", "/tmp/swift-mod-cache")
    proc = subprocess.run(cmd, cwd=REPO_ROOT, env=env, capture_output=True, text=True, check=True)
    return json.loads(proc.stdout)


def get_duration_afinfo(audio_path: Path) -> float:
    proc = subprocess.run(["afinfo", str(audio_path)], capture_output=True, text=True, check=True)
    m = re.search(r"estimated duration:\s*([0-9.]+)\s*sec", proc.stdout)
    if m:
        return round(float(m.group(1)), 2)
    return 0.0


def parse_track_spec(spec: str, max_track: int) -> list[int]:
    s = spec.strip().lower()
    if s == "all":
        return list(range(1, max_track + 1))
    result: set[int] = set()
    for part in s.split(","):
        part = part.strip()
        if not part:
            continue
        if "-" in part:
            a, b = part.split("-", 1)
            for n in range(int(a), int(b) + 1):
                if 1 <= n <= max_track:
                    result.add(n)
        else:
            n = int(part)
            if 1 <= n <= max_track:
                result.add(n)
    return sorted(result)


def map_tracks_to_manifest(level_id: str) -> dict[str, Any]:
    book = get_book_config(level_id)
    audio_dir = REPO_ROOT / book.get("audioDir", f"data/audios/{level_id}")
    transcripts_path = REPO_ROOT / book["cdTranscriptsPath"]
    if not transcripts_path.is_file():
        raise FileNotFoundError(f"Missing {transcripts_path}. Run --extract-transcripts first.")

    doc = load_json(transcripts_path)
    audio_files = find_audio_files(audio_dir)
    if not audio_files:
        raise FileNotFoundError(f"No MP3 audio files found in {audio_dir}")

    tracks = doc.get("tracks", [])
    mapped = 0
    for idx, track in enumerate(tracks, start=1):
        tnum = int(track.get("trackNumber") or idx)
        track["trackNumber"] = tnum
        if tnum in audio_files:
            src_path = audio_files[tnum]
            track["sourceFile"] = src_path.name
            track["audioFile"] = f"{level_id.lower()}_cd_{tnum:02d}{src_path.suffix.lower()}"
            track["durationSec"] = get_duration_afinfo(src_path)
            mapped += 1

    ipa_track = book.get("ipaAudioTrackNumber")
    if ipa_track and int(ipa_track) in audio_files:
        src_path = audio_files[int(ipa_track)]
        doc["ipaAudio"] = {
            "trackNumber": int(ipa_track),
            "sourceFile": src_path.name,
            "audioFile": f"{level_id.lower()}_cd_{int(ipa_track):02d}{src_path.suffix.lower()}",
            "durationSec": get_duration_afinfo(src_path),
        }

    save_json(transcripts_path, doc)
    print(f"PASS: Mapped {mapped}/{len(tracks)} exercise tracks (+ IPA track {ipa_track}) in {transcripts_path.relative_to(REPO_ROOT)}")
    return doc


def expand_track_items(track: dict[str, Any]) -> list[str]:
    """Handles word-list tracks like U3 Ex 6 ('heureuse • bon • grand ...') -> 12 individual items."""
    raw_items: list[str] = list(track.get("items", []))
    if len(raw_items) == 1 and "•" in raw_items[0]:
        parts = [p.strip() for p in raw_items[0].split("•") if p.strip()]
        # Strip leading item numbers like "2 triste" -> "triste"
        cleaned = [re.sub(r"^\d+\.?\s*", "", p).strip() for p in parts]
        return cleaned
    return raw_items


def align_single_track(
    client: Any,
    model: str,
    fallback_models: list[str],
    audio_path: Path,
    track: dict[str, Any],
) -> list[dict[str, Any]]:
    from pydantic import BaseModel, Field

    class AlignedItem(BaseModel):
        itemIndex: int = Field(description="1-based index into the exercise's items list.")
        startSegIndex: int = Field(description="0-based index in the provided speech segments table where this item's French speech starts.")
        endSegIndex: int = Field(description="0-based index in the provided speech segments table where this item's French speech ends (>= startSegIndex).")
        fallbackStartSec: float | None = Field(default=None, description="Only set if multiple items share the same segment and need sub-segment timestamps.")
        fallbackEndSec: float | None = Field(default=None, description="Only set if multiple items share the same segment and need sub-segment timestamps.")

    class TrackAlignment(BaseModel):
        items: list[AlignedItem]

    items = expand_track_items(track)
    # Use a tighter silence gap for rapid single-word lists (like U3 Ex 6)
    min_silence = 0.25 if len(items) >= 10 and all(len(x.split()) <= 2 for x in items) else 0.40
    analysis = analyze_audio_segments(audio_path, min_silence=min_silence)
    segments = analysis["segments"]
    duration = analysis["durationSec"]

    seg_lines = [
        f"  seg {s['index']:02d}: {s['startSec']:6.2f}s -> {s['endSec']:6.2f}s (dur {s['durationSec']:.2f}s)"
        + ("  [INTRO - SKIP]" if s["endSec"] < 5.6 else "")
        for s in segments
    ]
    item_lines = [f"  item {idx}: {text}" for idx, text in enumerate(items, start=1)]

    prompt = (
        f"Align Track {track['trackNumber']} (UNITÉ {track['unitNumber']}, Ex {track['exerciseNumber']}, "
        f"total duration {duration:.2f}s) to its {len(items)} items.\n\n"
        "Exercise items:\n"
        + "\n".join(item_lines)
        + "\n\nWaveform-detected speech segments:\n"
        + "\n".join(seg_lines)
        + "\n\nReturn exact segment mapping for all items 1..N."
    )

    b64_audio = base64.b64encode(audio_path.read_bytes()).decode("ascii")
    input_content = [
        {"type": "text", "text": prompt},
        {"type": "audio", "data": b64_audio, "mime_type": "audio/mp3"},
    ]

    candidates = [model] + [fb for fb in fallback_models if fb and fb != model]
    interaction = None
    used_model = model
    for idx, cand in enumerate(candidates):
        used_model = cand
        create_kwargs: dict[str, Any] = {
            "model": cand,
            "system_instruction": ALIGN_SYSTEM_INSTRUCTION,
            "input": input_content,
            "response_format": {
                "type": "text",
                "mime_type": "application/json",
                "schema": TrackAlignment.model_json_schema(),
            },
            "store": False,
            "timeout": 120.0,
        }
        if cand.startswith(("gemini-2.", "gemini-3.0", "gemini-3.1")):
            create_kwargs["generation_config"] = {"temperature": 0.0}
        else:
            create_kwargs["generation_config"] = {"thinking_level": "low"}
        try:
            interaction = client.interactions.create(**create_kwargs)
            break
        except Exception as exc:
            err = str(exc).lower()
            is_recoverable = any(
                k in err
                for k in ("500", "503", "internal", "service_unavailable", "high demand", "timeout", "timed out", "429", "404", "not_found", "not found")
            )
            if is_recoverable and idx + 1 < len(candidates):
                print(f"   WARN: {cand} unavailable, falling back to {candidates[idx + 1]}...", flush=True)
                continue
            raise

    parsed = TrackAlignment.model_validate_json(interaction.output_text)
    seg_by_idx = {s["index"]: s for s in segments}

    timings: list[dict[str, Any]] = []
    for aligned in sorted(parsed.items, key=lambda x: x.itemIndex):
        if aligned.fallbackStartSec is not None and aligned.fallbackEndSec is not None and aligned.fallbackEndSec > aligned.fallbackStartSec:
            start_s = max(0.0, round(aligned.fallbackStartSec, 2))
            end_s = min(duration, round(aligned.fallbackEndSec, 2))
        else:
            s0 = seg_by_idx.get(aligned.startSegIndex)
            s1 = seg_by_idx.get(aligned.endSegIndex, s0)
            if not s0 or not s1:
                continue
            start_s = s0["startSec"]
            end_s = max(s0["endSec"], s1["endSec"])
        text = items[aligned.itemIndex - 1] if 1 <= aligned.itemIndex <= len(items) else ""
        timings.append(
            {
                "itemIndex": aligned.itemIndex,
                "textFr": text,
                "startSec": round(start_s, 2),
                "endSec": round(end_s, 2),
            }
        )

    print(
        f"   Aligned Track {track['trackNumber']:02d} (U{track['unitNumber']} Ex {track['exerciseNumber']}) "
        f"-> {len(timings)}/{len(items)} items with {used_model} (dur={duration:.1f}s)",
        flush=True,
    )
    return timings


def inject_audio_into_units(level_id: str) -> int:
    book = get_book_config(level_id)
    transcripts_path = REPO_ROOT / book["cdTranscriptsPath"]
    units_dir = REPO_ROOT / book["unitsOutputDir"]
    doc = load_json(transcripts_path)

    tracks_by_key: dict[tuple[int, int], dict[str, Any]] = {}
    for t in doc.get("tracks", []):
        key = (int(t["unitNumber"]), int(t["exerciseNumber"]))
        tracks_by_key[key] = t

    updated_units = 0
    for unit_path in sorted(units_dir.glob(f"{level_id.lower()}_u*.json")):
        unit = load_json(unit_path)
        u_num = int(unit["unitNumber"])
        changed = False

        for ex in unit.get("exercises", []):
            ex_num = int(ex["exerciseNumber"])
            track = tracks_by_key.get((u_num, ex_num))
            if not track:
                continue

            if track.get("trackNumber"):
                ex["hasAudio"] = True
                ex["cdTrackNumber"] = int(track["trackNumber"])
                changed = True
            if track.get("audioFile"):
                ex["audioFile"] = track["audioFile"]
                changed = True

            timings = track.get("itemTimings") or []
            timing_by_idx = {int(t["itemIndex"]): t for t in timings}
            items = ex.get("payload", {}).get("items", [])
            if isinstance(items, list) and items:
                for idx, item in enumerate(items, start=1):
                    t_entry = timing_by_idx.get(idx)
                    if t_entry:
                        item["audioStartSec"] = t_entry["startSec"]
                        item["audioEndSec"] = t_entry["endSec"]
                        if not item.get("audioTranscriptFr") and t_entry.get("textFr"):
                            item["audioTranscriptFr"] = t_entry["textFr"]
                        changed = True

        if changed:
            save_json(unit_path, unit)
            updated_units += 1
            print(f"PASS: Injected CD audio alignment into {unit_path.relative_to(REPO_ROOT)}")

    return updated_units


def main() -> int:
    cfg = load_books_config()
    p = argparse.ArgumentParser(description="Map & timestamp-align CD MP3 tracks to Grammaire Active exercises.")
    p.add_argument("--level", default="a1", choices=["a1", "a2", "b1", "b2"])
    p.add_argument("--map-tracks", action="store_true", help="Map MP3 files and durations into cd_transcripts.json")
    p.add_argument("--align-items", action="store_true", help="Align item-level [startSec, endSec] timestamps using AVFoundation + Gemini")
    p.add_argument("--align-heuristic", action="store_true", help="Zero-token waveform-only chunking when speech bursts cleanly match item counts")
    p.add_argument("--verify-timings", action="store_true", help="Zero-token integrity check of all [startSec, endSec] chunk timings")
    p.add_argument("--tracks", default="all", help="Track numbers to align, e.g. '20-42', '1,4,5', or 'all'")
    p.add_argument("--force-align", action="store_true", help="Re-align tracks that already have itemTimings")
    p.add_argument("--inject-units", action="store_true", help="Inject audioFile & item timestamps into existing unit JSON files")
    p.add_argument("--model", default="gemini-3.5-flash-lite", help="Gemini model for audio alignment")
    p.add_argument(
        "--fallback-models",
        default=",".join(cfg.get("fallbackModels", ["gemini-3.8-flash", "gemini-3.5-flash-lite"])),
    )
    args = p.parse_args()

    if args.map_tracks or not (args.align_items or args.align_heuristic or args.inject_units or args.verify_timings):
        map_tracks_to_manifest(args.level)

    if args.align_heuristic:
        book = get_book_config(args.level)
        audio_dir = REPO_ROOT / book.get("audioDir", f"data/audios/{args.level}")
        transcripts_path = REPO_ROOT / book["cdTranscriptsPath"]
        doc = load_json(transcripts_path)
        audio_files = find_audio_files(audio_dir)
        tracks = doc.get("tracks", [])
        target_nums = set(parse_track_spec(args.tracks, len(tracks)))
        aligned_cnt = 0
        skipped_cnt = 0
        for track in tracks:
            tnum = int(track.get("trackNumber", 0))
            if tnum not in target_nums:
                continue
            if track.get("itemTimings") and not args.force_align:
                continue
            audio_path = audio_files.get(tnum)
            if not audio_path:
                continue
            timings = align_single_track_heuristic(audio_path, track)
            if timings:
                track["itemTimings"] = timings
                aligned_cnt += 1
                print(f"PASS [Heuristic] Track {tnum:02d} -> {len(timings)} items")
            else:
                skipped_cnt += 1
                print(f"DEFER [Heuristic] Track {tnum:02d}: burst pattern ambiguous -> use --align-items")
        if aligned_cnt > 0:
            save_json(transcripts_path, doc)
        print(f"Heuristic chunking summary: {aligned_cnt} aligned (0 tokens), {skipped_cnt} deferred to Gemini.")

    if args.align_items:
        load_dotenv()
        api_key = os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")
        if not api_key:
            print("ERROR: Missing GEMINI_API_KEY", file=sys.stderr)
            return 1
        from google import genai

        client = genai.Client(api_key=api_key)
        book = get_book_config(args.level)
        audio_dir = REPO_ROOT / book.get("audioDir", f"data/audios/{args.level}")
        transcripts_path = REPO_ROOT / book["cdTranscriptsPath"]
        doc = load_json(transcripts_path)
        audio_files = find_audio_files(audio_dir)
        tracks = doc.get("tracks", [])
        target_nums = set(parse_track_spec(args.tracks, len(tracks)))
        fallbacks = [m.strip() for m in args.fallback_models.split(",") if m.strip()]

        for track in tracks:
            tnum = int(track.get("trackNumber", 0))
            if tnum not in target_nums:
                continue
            if track.get("itemTimings") and not args.force_align:
                print(f"SKIP: Track {tnum:02d} already has {len(track['itemTimings'])} itemTimings (use --force-align).")
                continue
            audio_path = audio_files.get(tnum)
            if not audio_path:
                print(f"WARN: Missing MP3 for track {tnum:02d}, skipping.")
                continue
            t0 = time.time()
            timings = align_single_track(client, args.model, fallbacks, audio_path, track)
            track["itemTimings"] = timings
            save_json(transcripts_path, doc)
            print(f"   Saved Track {tnum:02d} timings in {time.time() - t0:.1f}s", flush=True)

    if args.inject_units:
        inject_audio_into_units(args.level)

    if args.verify_timings:
        book = get_book_config(args.level)
        transcripts_path = REPO_ROOT / book["cdTranscriptsPath"]
        doc = load_json(transcripts_path)
        issues = verify_cd_transcripts_timings(doc)
        total_tracks = len(doc.get("tracks", []))
        chunked_tracks = sum(1 for t in doc.get("tracks", []) if t.get("itemTimings"))
        total_chunks = sum(len(t.get("itemTimings") or []) for t in doc.get("tracks", []))
        if issues:
            print(f"FAIL [Audio Timings {args.level.upper()}]: {len(issues)} issue(s):")
            for iss in issues[:20]:
                print(f"  - {iss}")
            return 1
        print(
            f"PASS [Audio Timings {args.level.upper()}]: "
            f"{chunked_tracks}/{total_tracks} tracks chunked ({total_chunks} items), 0 timing issues."
        )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
