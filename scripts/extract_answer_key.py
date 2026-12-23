#!/usr/bin/env python3
"""
Zero-token offline extractor for ELI 'Grammaire active' Answer Key PDFs (A1–B2).

Uses native macOS PDFKit (scripts/extract_pdf_columns.swift) to read 2-column PDF text
in exact visual reading order and structures every Unité, Exercice, numbered item, and
Bilan solution into `data/levels/<lvl>/answer_key.json`.

Usage:
  python3 scripts/extract_answer_key.py --level all
  python3 scripts/extract_answer_key.py --level a1
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

PIPELINE_DIR = Path(__file__).resolve().parent / "pipeline"
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

from book_utils import REPO_ROOT, get_book_config, load_books_config, save_json  # noqa: E402

# Running header/footer patterns in ELI Solutions PDFs (including PUA copyright glyph \uf6d9)
HEADER_FOOTER_RE = re.compile(
    r"^(GRAMMAIRE\s+ACTIVE\s+[AB][12]\s+Solutions|(?:©|[\uf0d3\uf0e3\uf6d9\u00a9])\s*ELI.*|\d{1,2})$",
    re.IGNORECASE,
)
# Matches 'Unité 1', 'Unitè 19' (typo in A1 p.9), 'UNITÉ 34'
UNIT_HEADER_RE = re.compile(r"^unit[eéè]\s*(\d+)\b", re.IGNORECASE)
BILAN_HEADER_RE = re.compile(r"^bilan\b", re.IGNORECASE)
# Matches 'Exercice 1', 'Exercices 2' (typo in A1 U4), 'Exercice 6 – Cd piste 1'
EX_HEADER_RE = re.compile(
    r"^exercices?\s+(\d+)(?:\s*[-–—]\s*(?:cd\s*piste\s*(\d+)|.*))?$",
    re.IGNORECASE,
)
CD_PISTE_RE = re.compile(r"cd\s*piste\s*(\d+)", re.IGNORECASE)
TRANSCRIPT_LABEL_RE = re.compile(r"^transcription\s+et\s+solution\s*:?$", re.IGNORECASE)
OPEN_ANSWER_RE = re.compile(
    r"^(r[eé]ponse(?:s)?\s+(?:libre|possible|personnelle)|exemple\s+de\s+production|production\s+libre)",
    re.IGNORECASE,
)


def extract_pdf_columns(pdf_path: Path) -> dict[str, Any]:
    script = REPO_ROOT / "scripts" / "extract_pdf_columns.swift"
    cmd = [
        "swift",
        "-module-cache-path",
        "/tmp/swift-mod-cache",
        str(script),
        "--pdf",
        str(pdf_path),
    ]
    env = os.environ.copy()
    env.setdefault("CLANG_MODULE_CACHE_PATH", "/tmp/clang-mod-cache")
    env.setdefault("SWIFT_MODULECACHE_PATH", "/tmp/swift-mod-cache")
    proc = subprocess.run(cmd, cwd=REPO_ROOT, env=env, capture_output=True, text=True, check=True)
    return json.loads(proc.stdout)


def parse_numbered_items(raw_lines: list[str]) -> dict[str, str]:
    """
    Extracts numbered item answers ('1 ...', '2 ...') from an exercise solution block.
    Handles both multi-line lists ('1 Il est\\n2 Elles sont') and inline comma lists
    ('1 est, 2 suis, 3 sommes, 4 est, 5 sont, 6 est, 7 êtes, 8 es.').
    """
    cleaned_lines = [
        ln.strip()
        for ln in raw_lines
        if ln.strip() and not TRANSCRIPT_LABEL_RE.match(ln.strip())
    ]
    if not cleaned_lines:
        return {}

    joined = "\n".join(cleaned_lines)

    # First try line-oriented numbered items (each item starts at beginning of a line with 'N ' or 'N.')
    line_items: dict[str, list[str]] = {}
    current_num: int | None = None
    line_starts_numbered = 0

    for ln in cleaned_lines:
        m = re.match(r"^(\d{1,2})(?:[.)]|\s+)\s*(.*)$", ln)
        if m:
            num = int(m.group(1))
            rest = m.group(2).strip()
            # Guard against lines like "20 euros" continuing a previous item unless sequential/new
            if current_num is None or (num > current_num and num <= current_num + 5):
                current_num = num
                line_items[str(num)] = [rest] if rest else []
                line_starts_numbered += 1
                continue
        if current_num is not None:
            line_items[str(current_num)].append(ln)

    # Check if the exercise is actually inline comma-separated: e.g. "1 est, 2 suis, 3 sommes..."
    flat = re.sub(r"\s+", " ", joined).strip()
    # Find sequential inline markers: "1 ..., 2 ..., 3 ..." or "1 ... • 2 ... • 3 ..."
    inline_matches = list(re.finditer(r"(?:^|[,;•\.\!\?]\s+)(\d{1,2})\s+(?=[A-Za-zÀ-ÿ«\"'(’‘\-])", flat))
    seq_inline: list[tuple[int, int, int]] = []  # (num, content_start, match_start)
    last_n = 0
    for m in inline_matches:
        n = int(m.group(1))
        if n > last_n and n <= last_n + 3:
            seq_inline.append((n, m.end(), m.start()))
            last_n = n

    if len(seq_inline) > line_starts_numbered and len(seq_inline) >= 2:
        items_out: dict[str, str] = {}
        for idx, (num, content_start, _) in enumerate(seq_inline):
            end_pos = seq_inline[idx + 1][2] if idx + 1 < len(seq_inline) else len(flat)
            val = flat[content_start:end_pos].strip().rstrip(",;•").strip()
            if val:
                items_out[str(num)] = val
        return items_out

    if line_starts_numbered >= 1:
        return {
            k: re.sub(r"\s+", " ", " ".join(v)).strip()
            for k, v in line_items.items()
            if " ".join(v).strip()
        }

    return {}


def parse_answer_key_pages(level_id: str, book_title: str, pdf_rel: str, extracted: dict[str, Any]) -> dict[str, Any]:
    units_map: dict[int, dict[str, Any]] = {}
    bilan_sec: dict[str, Any] = {"sourcePages": [], "exercises": []}

    current_scope: str | None = None  # "unit" | "bilan"
    current_unit_num: int | None = None
    current_ex: dict[str, Any] | None = None

    def flush_ex() -> None:
        nonlocal current_ex
        if current_ex is None:
            return
        raw_lines: list[str] = current_ex.pop("_lines", [])
        raw_text = "\n".join(raw_lines).strip()
        current_ex["rawText"] = raw_text
        current_ex["items"] = parse_numbered_items(raw_lines)
        current_ex["isOpenEnded"] = any(OPEN_ANSWER_RE.match(ln.strip()) for ln in raw_lines[:2])
        current_ex["hasTranscriptAndSolution"] = any(TRANSCRIPT_LABEL_RE.match(ln.strip()) for ln in raw_lines[:2])

        if current_scope == "unit" and current_unit_num is not None:
            units_map[current_unit_num]["exercises"].append(current_ex)
        elif current_scope == "bilan":
            bilan_sec["exercises"].append(current_ex)
        current_ex = None

    for page_obj in extracted.get("pages", []):
        page_num = int(page_obj["page"])
        for raw_line in page_obj.get("lines", []):
            # Strip inline ELI copyright footer bleeds if merged on the same line
            line = re.sub(r"\s*(?:©|[\uf0d3\uf0e3\uf6d9\u00a9])\s*ELI\s*\d{4}.*$", "", raw_line).strip()
            if not line or HEADER_FOOTER_RE.match(line):
                continue

            m_unit = UNIT_HEADER_RE.match(line)
            if m_unit and len(line) <= 16:
                flush_ex()
                u_num = int(m_unit.group(1))
                current_scope = "unit"
                current_unit_num = u_num
                if u_num not in units_map:
                    units_map[u_num] = {
                        "unitNumber": u_num,
                        "unitId": f"{level_id.lower()}_u{u_num:02d}",
                        "sourcePages": [page_num],
                        "exercises": [],
                    }
                elif page_num not in units_map[u_num]["sourcePages"]:
                    units_map[u_num]["sourcePages"].append(page_num)
                continue

            if BILAN_HEADER_RE.match(line) and len(line) <= 24:
                flush_ex()
                current_scope = "bilan"
                current_unit_num = None
                if page_num not in bilan_sec["sourcePages"]:
                    bilan_sec["sourcePages"].append(page_num)
                continue

            m_ex = EX_HEADER_RE.match(line)
            if m_ex and current_scope is not None:
                flush_ex()
                ex_num = int(m_ex.group(1))
                cd_match = CD_PISTE_RE.search(line)
                cd_track = int(cd_match.group(1)) if cd_match else None
                current_ex = {
                    "exerciseNumber": ex_num,
                    "sourcePage": page_num,
                    "_lines": [],
                }
                if cd_track is not None:
                    current_ex["cdTrackNumber"] = cd_track
                if current_scope == "unit" and current_unit_num is not None:
                    if page_num not in units_map[current_unit_num]["sourcePages"]:
                        units_map[current_unit_num]["sourcePages"].append(page_num)
                elif current_scope == "bilan":
                    if page_num not in bilan_sec["sourcePages"]:
                        bilan_sec["sourcePages"].append(page_num)
                continue

            if current_ex is not None:
                current_ex["_lines"].append(line)

    flush_ex()

    ordered_units = [units_map[k] for k in sorted(units_map.keys())]
    total_ex = sum(len(u["exercises"]) for u in ordered_units)
    return {
        "schemaVersion": "1.0.0",
        "levelId": level_id.lower(),
        "bookTitle": book_title,
        "sourcePdf": pdf_rel,
        "totalPages": int(extracted.get("totalPages", 0)),
        "unitCount": len(ordered_units),
        "totalExercises": total_ex,
        "units": ordered_units,
        "bilan": bilan_sec,
    }


def extract_for_level(level_id: str) -> Path:
    book = get_book_config(level_id)
    pdf_rel = book.get("answerKeyPdfPath") or f"books/Grammaire active {level_id.upper()} answer key.pdf"
    pdf_path = REPO_ROOT / pdf_rel
    if not pdf_path.is_file():
        raise FileNotFoundError(f"Missing answer key PDF: {pdf_path}")

    out_rel = book.get("answerKeyPath") or f"data/levels/{level_id.lower()}/answer_key.json"
    out_path = REPO_ROOT / out_rel

    extracted = extract_pdf_columns(pdf_path)
    doc = parse_answer_key_pages(level_id, book["bookTitle"], pdf_rel, extracted)
    save_json(out_path, doc)

    bilan_ex = len(doc["bilan"]["exercises"])
    print(
        f"PASS [{level_id.upper()}]: Extracted {doc['unitCount']} units "
        f"({doc['totalExercises']} unit exercises + {bilan_ex} bilan exercises) "
        f"-> {out_path.relative_to(REPO_ROOT)}"
    )
    return out_path


def main() -> int:
    p = argparse.ArgumentParser(description="Extract structured answer_key.json from ELI Solutions PDFs (0 LLM tokens).")
    p.add_argument("--level", default="all", choices=["all", "a1", "a2", "b1", "b2"])
    args = p.parse_args()

    levels = ["a1", "a2", "b1", "b2"] if args.level == "all" else [args.level]
    for lvl in levels:
        extract_for_level(lvl)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
