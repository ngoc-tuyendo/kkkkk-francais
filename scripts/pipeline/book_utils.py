"""Pure-stdlib helpers for book config, page mapping, validation, and catalog sync."""

from __future__ import annotations

import json
import os
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
CONFIG_PATH = Path(__file__).resolve().parent / "books_config.json"
CATALOG_PATH = REPO_ROOT / "data" / "catalog.json"

UNIT_ID_RE = re.compile(r"^(a1|a2|b1|b2)_u[0-9]{2}$")
FILL_LIKE_TYPES = {
    "fill_in_blank",
    "dialogue_fill_blank",
    "image_prompt_fill",
    "listening_fill_blank",
    "sentence_transform",
    "error_correction",
}
INLINE_CHOICE_TYPES = {"inline_choice", "connector_cloze"}
PLACEHOLDER_TYPES = {"listening_liaison", "listening_cloze_passage", "free_writing"}
ALL_EXERCISE_TYPES = (
    FILL_LIKE_TYPES
    | INLINE_CHOICE_TYPES
    | PLACEHOLDER_TYPES
    | {"matching_pairs", "word_order", "crossword_grid", "categorize", "label_diagram"}
)


@dataclass
class UnitPlan:
    unit_id: str
    unit_number: int
    level_id: str
    cefr_level: str
    module_id: str
    title_fr: str
    title_vi: str
    book_pages: list[int]
    pdf_pages: list[int]
    concept_ids: list[str]
    prerequisite_unit_ids: list[str]
    next_in_spiral_unit_ids: list[str]
    auto_evaluation_ids: list[str]
    is_available: bool
    output_path: Path


def load_json(path: Path) -> Any:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def save_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def load_dotenv(env_path: Path | None = None) -> None:
    """Minimal .env loader (no external dependency required)."""
    path = env_path or (REPO_ROOT / ".env")
    if not path.is_file():
        return
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip().strip('"').strip("'")
        if key and key not in os.environ:
            os.environ[key] = val


def load_books_config() -> dict[str, Any]:
    return load_json(CONFIG_PATH)


def get_book_config(level_id: str) -> dict[str, Any]:
    cfg = load_books_config()
    lvl = level_id.lower()
    books = cfg.get("books", {})
    if lvl not in books:
        raise ValueError(f"Unknown level '{level_id}'. Available: {', '.join(books.keys())}")
    return books[lvl]


def compute_unit_plans(level_id: str) -> list[UnitPlan]:
    """Derives exact book & PDF page ranges for every unit from level.json + books_config.json."""
    book = get_book_config(level_id)
    manifest_path = REPO_ROOT / book["levelManifestPath"]
    manifest = load_json(manifest_path)

    units_index = sorted(manifest["unitsIndex"], key=lambda u: u["unitNumber"])
    page_offset = int(book.get("pageOffset", 0))
    last_unit_end = int(book.get("lastUnitEndPage", 0))
    overrides: dict[str, list[int]] = book.get("unitPageOverrides", {})
    units_out_dir = REPO_ROOT / book["unitsOutputDir"]

    # Map unit_id -> autoEvaluationIds from manifest["autoEvaluation"]
    ae_by_unit: dict[str, list[str]] = {}
    for ae in manifest.get("autoEvaluation", []):
        for uid in ae.get("linkedUnitIds", []):
            ae_by_unit.setdefault(uid, []).append(ae["id"])

    plans: list[UnitPlan] = []
    for idx, entry in enumerate(units_index):
        uid = entry["id"]
        if uid in overrides:
            book_pages = [int(p) for p in overrides[uid]]
        else:
            start_page = int(entry["sourcePage"])
            if idx + 1 < len(units_index):
                next_start = int(units_index[idx + 1]["sourcePage"])
                end_page = max(start_page, next_start - 1)
            else:
                end_page = max(start_page, last_unit_end) if last_unit_end > 0 else start_page + 1
            book_pages = list(range(start_page, end_page + 1))

        pdf_pages = [p + page_offset for p in book_pages]
        plans.append(
            UnitPlan(
                unit_id=uid,
                unit_number=int(entry["unitNumber"]),
                level_id=entry["levelId"],
                cefr_level=manifest["cefrLevel"],
                module_id=entry["moduleId"],
                title_fr=entry["titleFr"],
                title_vi=entry["titleVi"],
                book_pages=book_pages,
                pdf_pages=pdf_pages,
                concept_ids=list(entry.get("conceptIds", [])),
                prerequisite_unit_ids=list(entry.get("prerequisiteUnitIds", [])),
                next_in_spiral_unit_ids=list(entry.get("nextInSpiralUnitIds", [])),
                auto_evaluation_ids=ae_by_unit.get(uid, []),
                is_available=bool(entry.get("isAvailable", False)),
                output_path=units_out_dir / f"{uid}.json",
            )
        )
    return plans


def load_render_manifest(level_id: str) -> dict[int, dict[str, Any]]:
    book = get_book_config(level_id)
    render_dir = REPO_ROOT / book["renderDir"]
    manifest_path = render_dir / "manifest.json"
    if not manifest_path.is_file():
        return {}
    data = load_json(manifest_path)
    return {int(p["pdfPage"]): p for p in data.get("pages", [])}


def load_cd_transcripts(level_id: str) -> dict[str, Any] | None:
    book = get_book_config(level_id)
    path = REPO_ROOT / book["cdTranscriptsPath"]
    if not path.is_file():
        return None
    return load_json(path)


def load_answer_key(level_id: str) -> dict[str, Any] | None:
    book = get_book_config(level_id)
    rel = book.get("answerKeyPath") or f"data/levels/{level_id.lower()}/answer_key.json"
    path = REPO_ROOT / rel
    if not path.is_file():
        return None
    return load_json(path)


def answer_key_for_unit(answer_key_doc: dict[str, Any] | None, unit_number: int) -> dict[str, Any] | None:
    if not answer_key_doc:
        return None
    for u in answer_key_doc.get("units", []):
        if int(u.get("unitNumber", -1)) == unit_number:
            return u
    return None


def transcripts_for_unit(transcripts_doc: dict[str, Any] | None, unit_number: int) -> list[dict[str, Any]]:
    if not transcripts_doc:
        return []
    return [
        t for t in transcripts_doc.get("tracks", [])
        if int(t.get("unitNumber", -1)) == unit_number
    ]


def validate_unit_dict(unit: dict[str, Any], expected_id: str | None = None) -> list[str]:
    """Deep deterministic validator matching UnitModels.swift & GrammaireValidator."""
    issues: list[str] = []

    if unit.get("schemaVersion") != "2.0.0":
        issues.append(f"schemaVersion must be '2.0.0', got {unit.get('schemaVersion')!r}")

    uid = unit.get("id", "")
    if not isinstance(uid, str) or not UNIT_ID_RE.match(uid):
        issues.append(f"id {uid!r} does not match ^(a1|a2|b1|b2)_u[0-9]{{2}}$")
    if expected_id and uid != expected_id:
        issues.append(f"id {uid!r} does not match expected {expected_id!r}")

    if not unit.get("sourcePages"):
        issues.append("sourcePages must be a non-empty list of integers")
    if not isinstance(unit.get("estimatedMinutes"), int) or unit["estimatedMinutes"] < 1:
        issues.append("estimatedMinutes must be an integer >= 1")

    lesson = unit.get("grammarLesson")
    if not isinstance(lesson, dict):
        issues.append("grammarLesson must be an object")
    else:
        if not str(lesson.get("summaryVi", "")).strip():
            issues.append("grammarLesson.summaryVi is empty")
        for tbl in lesson.get("tables", []):
            headers = tbl.get("headers", [])
            rows = tbl.get("rows", [])
            if headers:
                for r_idx, row in enumerate(rows):
                    if len(row) != len(headers):
                        issues.append(
                            f"table {tbl.get('id')!r} row {r_idx} has {len(row)} cols, expected {len(headers)}"
                        )
        for rule in lesson.get("rules", []):
            if rule.get("kind") not in {"rule", "attention", "tip_vi", "register_b2"}:
                issues.append(f"rule {rule.get('id')!r} has invalid kind {rule.get('kind')!r}")

    exercises = unit.get("exercises")
    if not isinstance(exercises, list) or not exercises:
        issues.append("exercises must be a non-empty array")
        return issues

    seen_ex_ids: set[str] = set()
    seen_ex_nums: set[int] = set()

    for ex in exercises:
        ex_id = ex.get("id", "<missing>")
        ex_num = ex.get("exerciseNumber")
        ex_type = ex.get("type")
        payload = ex.get("payload")

        if ex_id in seen_ex_ids:
            issues.append(f"duplicate exercise id {ex_id!r}")
        seen_ex_ids.add(ex_id)

        if ex_num in seen_ex_nums:
            issues.append(f"duplicate exerciseNumber {ex_num}")
        if isinstance(ex_num, int):
            seen_ex_nums.add(ex_num)

        if ex_type not in ALL_EXERCISE_TYPES:
            issues.append(f"{ex_id}: unknown exercise type {ex_type!r}")
            continue

        diff = ex.get("difficulty")
        if not isinstance(diff, int) or not (1 <= diff <= 4):
            issues.append(f"{ex_id}: difficulty {diff!r} must be in 1..4")

        if not isinstance(payload, dict):
            issues.append(f"{ex_id}: payload must be an object")
            continue

        if ex_type == "matching_pairs":
            pairs = payload.get("pairs", [])
            if not pairs:
                issues.append(f"{ex_id}: matching_pairs has 0 pairs")
            seen_ids: set[str] = set()
            for p in pairs:
                pid = p.get("id", "")
                if pid in seen_ids:
                    issues.append(f"{ex_id}: duplicate pair id {pid!r}")
                seen_ids.add(pid)
                if not str(p.get("left", "")).strip() or not str(p.get("right", "")).strip():
                    issues.append(f"{ex_id}/{pid}: empty left or right text")

        elif ex_type in INLINE_CHOICE_TYPES:
            items = payload.get("items", [])
            if not items:
                issues.append(f"{ex_id}: {ex_type} has 0 items")
            seen_ids = set()
            for item in items:
                iid = item.get("id", "")
                if iid in seen_ids:
                    issues.append(f"{ex_id}: duplicate item id {iid!r}")
                seen_ids.add(iid)
                opts = item.get("options", [])
                correct = item.get("correctOption")
                if len(opts) < 2:
                    issues.append(f"{ex_id}/{iid}: options must have >= 2 choices")
                if correct not in opts:
                    issues.append(f"{ex_id}/{iid}: correctOption {correct!r} not in options {opts!r}")

        elif ex_type in FILL_LIKE_TYPES:
            items = payload.get("items", [])
            if not items:
                issues.append(f"{ex_id}: {ex_type} has 0 items")
            seen_ids = set()
            for item in items:
                iid = item.get("id", "")
                if iid in seen_ids:
                    issues.append(f"{ex_id}: duplicate item id {iid!r}")
                seen_ids.add(iid)
                template = str(item.get("template", ""))
                blanks = item.get("blanks", [])
                marker_count = template.count("___")
                if marker_count != len(blanks):
                    issues.append(
                        f"{ex_id}/{iid}: template has {marker_count} '___' markers but blanks has {len(blanks)} entries"
                    )
                if not blanks:
                    issues.append(f"{ex_id}/{iid}: blanks must not be empty")
                for b_idx, b in enumerate(blanks):
                    acc = b.get("accepted", [])
                    if not acc or all(not str(a).strip() for a in acc):
                        issues.append(f"{ex_id}/{iid}: blank[{b_idx}] has no accepted answers")

        elif ex_type == "word_order":
            items = payload.get("items", [])
            if not items:
                issues.append(f"{ex_id}: word_order has 0 items")
            seen_ids = set()
            for item in items:
                iid = item.get("id", "")
                if iid in seen_ids:
                    issues.append(f"{ex_id}: duplicate item id {iid!r}")
                seen_ids.add(iid)
                if not item.get("tokens"):
                    issues.append(f"{ex_id}/{iid}: tokens is empty")
                if not item.get("acceptedSentences"):
                    issues.append(f"{ex_id}/{iid}: acceptedSentences is empty")

        elif ex_type == "crossword_grid":
            rows = int(payload.get("rows", 0))
            cols = int(payload.get("cols", 0))
            words = payload.get("words", [])
            prefilled = payload.get("prefilledCells", [])
            if rows <= 0 or cols <= 0 or not words:
                issues.append(f"{ex_id}: invalid crossword dimensions or empty words")
            else:
                grid: dict[tuple[int, int], str] = {}
                for w in words:
                    wid = w.get("id", "")
                    direction = w.get("direction")
                    r0 = int(w.get("row", -1))
                    c0 = int(w.get("col", -1))
                    ans = str(w.get("answer", "")).upper()
                    if direction not in {"across", "down"}:
                        issues.append(f"{ex_id}/{wid}: invalid direction {direction!r}")
                        continue
                    for offset, ch in enumerate(ans):
                        r = r0 if direction == "across" else r0 + offset
                        c = c0 + offset if direction == "across" else c0
                        if not (0 <= r < rows and 0 <= c < cols):
                            issues.append(f"{ex_id}/{wid}: cell ({r},{c}) out of bounds {rows}x{cols}")
                            break
                        if (r, c) in grid and grid[(r, c)] != ch:
                            issues.append(
                                f"{ex_id}/{wid}: intersection conflict at ({r},{c}): {grid[(r, c)]!r} vs {ch!r}"
                            )
                        grid[(r, c)] = ch
                for pre in prefilled:
                    coord = (int(pre.get("row", -1)), int(pre.get("col", -1)))
                    letter = str(pre.get("letter", "")).upper()
                    if grid.get(coord) != letter:
                        issues.append(
                            f"{ex_id}: prefilled cell {coord}={letter!r} does not match grid {grid.get(coord)!r}"
                        )

        elif ex_type == "categorize":
            cats = payload.get("categories", [])
            items = payload.get("items", [])
            if len(cats) < 2:
                issues.append(f"{ex_id}: categorize requires >= 2 categories")
            cat_ids = {c.get("id") for c in cats}
            if not items:
                issues.append(f"{ex_id}: categorize has 0 items")
            seen_ids = set()
            for item in items:
                iid = item.get("id", "")
                if iid in seen_ids:
                    issues.append(f"{ex_id}: duplicate item id {iid!r}")
                seen_ids.add(iid)
                if item.get("categoryId") not in cat_ids:
                    issues.append(f"{ex_id}/{iid}: categoryId {item.get('categoryId')!r} not in {sorted(cat_ids)}")

        elif ex_type == "label_diagram":
            kind = payload.get("diagramKind")
            if kind == "clock":
                if not payload.get("clockItems"):
                    issues.append(f"{ex_id}: label_diagram(clock) has 0 clockItems")
            elif kind == "postcard":
                if not payload.get("postcardSlots"):
                    issues.append(f"{ex_id}: label_diagram(postcard) has 0 postcardSlots")
            else:
                issues.append(f"{ex_id}: label_diagram has invalid diagramKind {kind!r}")

    return issues


def _norm_compare(text: str) -> str:
    """Normalizes French answer strings for zero-token Answer Key cross-checking."""
    s = text.strip().lower()
    s = s.replace("’", "'").replace("‘", "'").replace("«", "").replace("»", "").replace('"', "")
    s = re.sub(r"\s*'\s*", "'", s)
    s = re.sub(r"[\.\!\?,;:…\(\)\[\]]+", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    return s


def _split_key_alternatives(ak_val: str) -> list[str]:
    """Splits ELI answer key alternatives like 'Il/Elle/On' or 'Est / elle est'."""
    parts = [p.strip() for p in re.split(r"\s*/\s*|\s*–\s*|\s+ou\s+", ak_val) if p.strip()]
    return parts if parts else [ak_val.strip()]


def verify_unit_against_answer_key(
    unit: dict[str, Any],
    unit_ak: dict[str, Any] | None,
) -> list[dict[str, Any]]:
    """
    Zero-token deterministic verifier comparing a digitized unit JSON against the official
    ELI Corrigés (`answer_key.json`). Returns structured findings compatible with VerificationReport.
    """
    if not unit_ak:
        return []

    findings: list[dict[str, Any]] = []
    uid = unit.get("id", "<unit>")
    ak_by_ex = {int(e["exerciseNumber"]): e for e in unit_ak.get("exercises", []) if "exerciseNumber" in e}
    unit_by_ex = {int(e["exerciseNumber"]): e for e in unit.get("exercises", []) if "exerciseNumber" in e}

    # 1. Exercise coverage check
    for ex_num, ak_ex in sorted(ak_by_ex.items()):
        if ex_num not in unit_by_ex:
            findings.append(
                {
                    "severity": "critical",
                    "axis": "answer_key_mismatch",
                    "targetPath": f"{uid}_ex{ex_num:02d}",
                    "bookEvidence": f"Official Corrigés includes Exercice {ex_num}",
                    "currentValue": "<missing exercise>",
                    "suggestedFix": f"Add missing Exercice {ex_num} from textbook pages.",
                }
            )

    # 2. Item-level deterministic comparison
    for ex_num, ex in sorted(unit_by_ex.items()):
        ak_ex = ak_by_ex.get(ex_num)
        if not ak_ex:
            continue
        if ak_ex.get("isOpenEnded"):
            continue

        ex_id = ex.get("id", f"{uid}_ex{ex_num:02d}")
        ex_type = ex.get("type", "")
        payload = ex.get("payload", {}) or {}
        ak_items: dict[str, str] = ak_ex.get("items", {}) or {}
        ak_raw = str(ak_ex.get("rawText", ""))

        # Check CD track consistency when Answer Key prints "Cd piste N"
        if ak_ex.get("cdTrackNumber") and ex.get("cdTrackNumber"):
            if int(ak_ex["cdTrackNumber"]) != int(ex["cdTrackNumber"]):
                findings.append(
                    {
                        "severity": "major",
                        "axis": "audio_alignment",
                        "targetPath": f"{ex_id}.cdTrackNumber",
                        "bookEvidence": f"Cd piste {ak_ex['cdTrackNumber']}",
                        "currentValue": str(ex["cdTrackNumber"]),
                        "suggestedFix": f"Set cdTrackNumber to {ak_ex['cdTrackNumber']}.",
                    }
                )

        if ex_type in INLINE_CHOICE_TYPES and ak_items:
            items = payload.get("items", [])
            for idx, item in enumerate(items, start=1):
                ak_val = ak_items.get(str(idx))
                if not ak_val:
                    continue
                opts = [str(o) for o in item.get("options", [])]
                correct = str(item.get("correctOption", ""))
                norm_correct = _norm_compare(correct)
                norm_ak = _norm_compare(ak_val)
                alts = [_norm_compare(a) for a in _split_key_alternatives(ak_val)]
                # Handle V/F <-> Vrai/Faux and A/B/C/D <-> option index in ELI Corrigés
                vf_match = (norm_ak == "v" and norm_correct == "vrai") or (norm_ak == "f" and norm_correct == "faux")
                letter_match = False
                if len(norm_ak) == 1 and "a" <= norm_ak <= "f":
                    opt_idx = ord(norm_ak) - ord("a")
                    if 0 <= opt_idx < len(opts) and _norm_compare(opts[opt_idx]) == norm_correct:
                        letter_match = True
                # Also allow matching the full reconstructed sentence against full-sentence Corrigés
                full_sent = _norm_compare(
                    f"{item.get('beforeBlank', '')} {correct} {item.get('afterBlank', '')}"
                )
                if not vf_match and not letter_match and norm_correct != norm_ak and norm_correct not in alts and norm_correct not in norm_ak and full_sent != norm_ak:
                    findings.append(
                        {
                            "severity": "critical",
                            "axis": "answer_key_mismatch",
                            "targetPath": f"{item.get('id', f'{ex_id}_i{idx:02d}')}.correctOption",
                            "bookEvidence": ak_val,
                            "currentValue": correct,
                            "suggestedFix": f"Verify correctOption against official Corrigés: {ak_val!r}",
                        }
                    )

        elif ex_type in FILL_LIKE_TYPES and ak_items:
            items = payload.get("items", [])
            for idx, item in enumerate(items, start=1):
                ak_val = ak_items.get(str(idx))
                if not ak_val:
                    continue
                blanks = item.get("blanks", [])
                if not blanks:
                    continue
                norm_ak = _norm_compare(ak_val)
                ak_parts = [_norm_compare(a) for a in _split_key_alternatives(ak_val)]

                # Reconstruct full canonical sentence from template + first accepted answer of each blank
                filled = str(item.get("template", ""))
                for b in blanks:
                    first_acc = str((b.get("accepted") or [""])[0])
                    filled = filled.replace("___", first_acc, 1)
                norm_filled = _norm_compare(filled)

                if len(blanks) == 1:
                    acc_norms = [_norm_compare(str(a)) for a in blanks[0].get("accepted", [])]
                    matched = (
                        any(a == norm_ak or a in ak_parts for a in acc_norms)
                        or norm_filled == norm_ak
                        or (len(norm_ak) >= 4 and norm_ak in norm_filled)
                    )
                else:
                    # Multi-blank: check either full sentence match OR every blank appears in normalized Corrigés
                    all_blanks_in_ak = all(
                        any(
                            _norm_compare(str(a)) in norm_ak or _norm_compare(str(a)) in ak_parts
                            for a in b.get("accepted", [])
                            if _norm_compare(str(a))
                        )
                        for b in blanks
                    )
                    matched = norm_filled == norm_ak or all_blanks_in_ak

                if not matched:
                    cur_summary = " / ".join(str((b.get("accepted") or [""])[0]) for b in blanks)
                    findings.append(
                        {
                            "severity": "major",
                            "axis": "answer_key_mismatch",
                            "targetPath": f"{item.get('id', f'{ex_id}_i{idx:02d}')}.blanks",
                            "bookEvidence": ak_val,
                            "currentValue": cur_summary,
                            "suggestedFix": f"Check blanks against official Corrigés: {ak_val!r}",
                        }
                    )

        elif ex_type == "word_order" and ak_items:
            items = payload.get("items", [])
            for idx, item in enumerate(items, start=1):
                ak_val = ak_items.get(str(idx))
                if not ak_val:
                    continue
                norm_ak = _norm_compare(ak_val)
                acc_norms = [_norm_compare(str(s)) for s in item.get("acceptedSentences", [])]
                if norm_ak not in acc_norms:
                    findings.append(
                        {
                            "severity": "major",
                            "axis": "answer_key_mismatch",
                            "targetPath": f"{item.get('id', f'{ex_id}_i{idx:02d}')}.acceptedSentences",
                            "bookEvidence": ak_val,
                            "currentValue": "; ".join(item.get("acceptedSentences", [])[:2]),
                            "suggestedFix": f"Include official Corrigés sentence: {ak_val!r}",
                        }
                    )

        elif ex_type == "crossword_grid" and ak_raw:
            norm_raw = _norm_compare(ak_raw)
            for w in payload.get("words", []):
                ans = str(w.get("answer", ""))
                if ans and _norm_compare(ans) not in norm_raw:
                    findings.append(
                        {
                            "severity": "critical",
                            "axis": "answer_key_mismatch",
                            "targetPath": f"{ex_id}.{w.get('id', 'word')}.answer",
                            "bookEvidence": ak_raw.replace("\n", " | "),
                            "currentValue": ans,
                            "suggestedFix": f"Verify crossword word {ans!r} against official Corrigés.",
                        }
                    )

    return findings


def verify_cd_transcripts_timings(cd_doc: dict[str, Any]) -> list[str]:
    """Zero-token deterministic validator for audio chunk [startSec, endSec] integrity."""
    issues: list[str] = []
    for track in cd_doc.get("tracks", []):
        tnum = track.get("trackNumber", "?")
        dur = float(track.get("durationSec") or 0.0)
        timings = track.get("itemTimings") or []
        if not timings:
            continue
        prev_start = -1.0
        for ti in timings:
            idx = ti.get("itemIndex", "?")
            s = float(ti.get("startSec", -1.0))
            e = float(ti.get("endSec", -1.0))
            if s < 0 or e <= s:
                issues.append(f"Track {tnum} item {idx}: invalid interval [{s}, {e}]")
            if dur > 0 and e > dur + 0.5:
                issues.append(f"Track {tnum} item {idx}: endSec {e} exceeds durationSec {dur}")
            if s < prev_start:
                issues.append(f"Track {tnum} item {idx}: non-monotonic startSec {s} < {prev_start}")
            prev_start = s
    return issues


def summarize_verification_report(report: dict[str, Any]) -> tuple[bool, int, int, int]:
    """Returns (has_blocking_issues, critical_count, major_count, minor_count)."""
    findings = report.get("findings", []) or []
    crit = sum(1 for f in findings if f.get("severity") == "critical")
    maj = sum(1 for f in findings if f.get("severity") == "major")
    minor = sum(1 for f in findings if f.get("severity") == "minor")
    has_blocking = (crit > 0) or (maj > 0) or (report.get("verdict") == "needs_fix" and (crit + maj) > 0)
    return has_blocking, crit, maj, minor


def register_unit_in_manifests(level_id: str, unit_id: str) -> None:
    """Marks unit as available in data/levels/<lvl>/level.json and data/catalog.json."""
    book = get_book_config(level_id)
    level_path = REPO_ROOT / book["levelManifestPath"]
    level_data = load_json(level_path)

    found = False
    for entry in level_data.get("unitsIndex", []):
        if entry["id"] == unit_id:
            entry["isAvailable"] = True
            found = True
            break
    if not found:
        raise ValueError(f"Unit {unit_id} not found in {level_path}")
    save_json(level_path, level_data)

    catalog = load_json(CATALOG_PATH)
    for lvl in catalog.get("levels", []):
        if lvl["id"] == level_id.lower():
            avail = set(lvl.get("availableUnitIds", []))
            avail.add(unit_id)
            lvl["availableUnitIds"] = sorted(avail)
            break
    save_json(CATALOG_PATH, catalog)
