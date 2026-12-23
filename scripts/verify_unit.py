#!/usr/bin/env python3
"""
Pass-2 Independent Vision + Grammar Verification & Auto-Fix for Grammaire Active units.

Cross-checks an already-digitized unit JSON directly against its rendered textbook scans
and Transcription du CD audio across 5 axes:
  1. OCR fidelity (French spelling, accents, punctuation, missing exercises/items/tables/Attention boxes)
  2. French grammar correctness (independently solves every exercise from scratch)
  3. Learner grading fairness (accepted variants: apostrophes, capitalization, equivalent pronouns/forms)
  4. Audio alignment consistency (hasAudio, cdTrackNumber, audioFile, transcripts & timings)
  5. Vietnamese pedagogy accuracy (instructionVi, bodyVi, explanationVi)

Usage:
  uv run --project scripts/pipeline python scripts/verify_unit.py --level a1 --module a1_m02 --dry-run
  uv run --project scripts/pipeline python scripts/verify_unit.py --level a1 --units a1_u14,a1_u15 --auto-fix
  ./scripts/digitize_a1.sh --verify --module a1_m03 --auto-fix
"""

from __future__ import annotations

import argparse
import concurrent.futures
import copy
import json
import sys
import time
from pathlib import Path
from typing import Any

SCRIPTS_DIR = Path(__file__).resolve().parent
PIPELINE_DIR = SCRIPTS_DIR / "pipeline"
for _d in (SCRIPTS_DIR, PIPELINE_DIR):
    if str(_d) not in sys.path:
        sys.path.insert(0, str(_d))

from book_utils import (  # noqa: E402
    REPO_ROOT,
    UnitPlan,
    answer_key_for_unit,
    compute_unit_plans,
    get_book_config,
    load_answer_key,
    load_books_config,
    load_cd_transcripts,
    load_json,
    load_render_manifest,
    save_json,
    transcripts_for_unit,
    validate_unit_dict,
    verify_cd_transcripts_timings,
    verify_unit_against_answer_key,
)
from digitize_unit import (  # noqa: E402
    TRANSCRIPT_SYSTEM_INSTRUCTION,
    UNIT_SYSTEM_INSTRUCTION,
    build_unit_prompt,
    call_gemini_structured,
    ensure_pages_rendered,
    get_gemini_client,
    run_swift_validator,
    select_unit_plans,
)

VERIFY_SYSTEM_INSTRUCTION = """\
You are a strict, skeptical INDEPENDENT French-Vietnamese textbook QA auditor verifying
a digitized JSON unit from the ELI textbook "Grammaire active" against its scanned pages.

Do NOT trust the existing JSON! Independently read every scanned page image and solve
every single French grammar exercise from scratch, then compare against the JSON across 5 axes:

1. `ocr_fidelity`:
   - Every French word, proper noun, diacritic (é è ê ë à â ç î ï ô ù û œ), apostrophe,
     punctuation mark, printed example, grammar table cell, and "Attention !" box matches the scan.
   - No skipped exercises, no skipped items, no hallucinated items.

2. `grammar_answer`:
   - Independently solve EVERY item and verify `correctOption`, `blanks[*].accepted`, `pairs`,
     `acceptedSentences`, `categoryId`, `crossword_grid` words, and `referenceAnswersFr`.
   - Flag ANY wrong conjugation, wrong gender/number agreement, wrong article reduction
     (e.g. un/des/du -> de in negative), wrong Oui/Non/Si, or wrong drawing/audio match as `critical`.

3. `accepted_variants`:
   - Flag as `major` when a valid learner answer would be unfairly marked wrong (e.g. missing
     curly/straight apostrophe variants, missing optional trailing `.` or `?` in `sentence_transform`,
     missing valid equivalent subject pronouns like Ils/Elles or Il/Elle/On, missing valid word-order
     or capitalization variants).

4. `audio_alignment`:
   - Verify `hasAudio`, `cdTrackNumber`, `audioFile`, and `audioTranscriptFr` match the provided
     CD transcript for every exercise with a CD icon.

5. `vietnamese_pedagogy`:
   - Verify `instructionVi`, `bodyVi`, and every `explanationVi` accurately explain the actual
     French item and answer without contradicting the French text.

Severity rules:
- `critical`: wrong French answer, wrong option/category, missing exercise/item, OCR error changing meaning.
- `major`: missing valid accepted variant, audio transcript/track mismatch, inaccurate Vietnamese explanation.
- `minor`: cosmetic typo or punctuation polish that does not affect grading or comprehension.

Set `verdict = "pass"` ONLY when there are 0 `critical` and 0 `major` findings. Otherwise set `verdict = "needs_fix"`.
"""


def build_verify_prompt(
    plan: UnitPlan,
    unit_doc: dict[str, Any],
    unit_tracks: list[dict[str, Any]],
    unit_ak: dict[str, Any] | None = None,
) -> str:
    transcript_block = (
        "Pre-extracted Transcription du CD audio for this unit:\n"
        + json.dumps(unit_tracks, ensure_ascii=False, indent=2)
        if unit_tracks
        else "No CD audio tracks exist for this unit."
    )
    ak_block = ""
    if unit_ak:
        ak_slim = [
            {
                "exerciseNumber": e.get("exerciseNumber"),
                **({"cdTrackNumber": e["cdTrackNumber"]} if e.get("cdTrackNumber") else {}),
                "rawText": e.get("rawText", ""),
            }
            for e in unit_ak.get("exercises", [])
        ]
        ak_block = (
            "\n\nOfficial ELI Answer Key (Corrigés) for this unit (authoritative ground truth for answers):\n"
            + json.dumps(ak_slim, ensure_ascii=False, indent=2)
        )
    unit_json_str = json.dumps(unit_doc, ensure_ascii=False, indent=2)
    return f"""Perform an independent Pass-2 Vision + Grammar QA audit for unit `{plan.unit_id}` ({plan.title_fr}):

- Book pages attached in exact order: {plan.book_pages}
- Expected Unit ID: {plan.unit_id} (Unit {plan.unit_number}, {plan.cefr_level})

{transcript_block}{ak_block}

Current digitized unit JSON to audit:
```json
{unit_json_str}
```

Inspect every page image carefully, cross-check against the official Corrigés (when provided) and French grammar, and return the structured VerificationReport listing every discrepancy found.
"""


def preserve_audio_metadata(original: dict[str, Any], repaired: dict[str, Any]) -> dict[str, Any]:
    """Keeps verified audioFile/cdTrackNumber/audioStartSec/audioEndSec from original when repairing text/answers."""
    out = copy.deepcopy(repaired)
    orig_by_ex = {int(e["exerciseNumber"]): e for e in original.get("exercises", []) if "exerciseNumber" in e}

    for ex in out.get("exercises", []):
        o_ex = orig_by_ex.get(int(ex["exerciseNumber"]))
        if not o_ex:
            continue
        for field in ("audioFile", "cdTrackNumber"):
            if o_ex.get(field) and not ex.get(field):
                ex[field] = o_ex[field]
        if o_ex.get("hasAudio"):
            ex["hasAudio"] = True

        o_items = o_ex.get("payload", {}).get("items", [])
        r_items = ex.get("payload", {}).get("items", [])
        if isinstance(o_items, list) and isinstance(r_items, list) and len(o_items) == len(r_items):
            for o_it, r_it in zip(o_items, r_items):
                if isinstance(o_it, dict) and isinstance(r_it, dict):
                    for tfield in ("audioStartSec", "audioEndSec", "audioTranscriptFr"):
                        if tfield in o_it and tfield not in r_it:
                            r_it[tfield] = o_it[tfield]
    return out


def verify_single_unit_offline(
    plan: UnitPlan,
    level_id: str,
    save_report: bool = True,
    run_swift: bool = False,
) -> tuple[bool, dict[str, Any] | None]:
    """
    Zero-token deterministic verification:
      1. Python deep schema & invariant checks (`validate_unit_dict`)
      2. Official ELI Answer Key (`answer_key.json`) cross-check (`verify_unit_against_answer_key`)
      3. Optional Swift `GrammaireValidator` check
    """
    if not plan.output_path.is_file():
        print(f"SKIP [Offline Verify]: {plan.unit_id} does not exist yet")
        return False, None

    unit_doc = load_json(plan.output_path)
    ak_doc = load_answer_key(level_id)
    unit_ak = answer_key_for_unit(ak_doc, plan.unit_number)

    findings: list[dict[str, Any]] = []
    for iss in validate_unit_dict(unit_doc, expected_id=plan.unit_id):
        findings.append(
            {
                "severity": "critical",
                "axis": "schema_invariant",
                "targetPath": plan.unit_id,
                "bookEvidence": "unit.schema.json v2.0.0",
                "currentValue": iss,
                "suggestedFix": iss,
            }
        )

    findings.extend(verify_unit_against_answer_key(unit_doc, unit_ak))

    if run_swift:
        ok_swift, swift_out = run_swift_validator(plan.output_path)
        if not ok_swift:
            findings.append(
                {
                    "severity": "critical",
                    "axis": "swift_validator",
                    "targetPath": plan.unit_id,
                    "bookEvidence": "GrammaireValidator",
                    "currentValue": swift_out.strip(),
                    "suggestedFix": "Fix Swift decoding/validation failure.",
                }
            )

    crit = sum(1 for f in findings if f["severity"] == "critical")
    maj = sum(1 for f in findings if f["severity"] == "major")
    minor = sum(1 for f in findings if f["severity"] == "minor")
    verdict = "pass" if (crit == 0 and maj == 0) else "needs_fix"

    report_dict = {
        "unitId": plan.unit_id,
        "mode": "offline_deterministic",
        "answerKeyAvailable": unit_ak is not None,
        "verdict": verdict,
        "checkedExercises": len(unit_doc.get("exercises", [])),
        "summary": f"Offline deterministic check against schema + official Corrigés: critical={crit}, major={maj}, minor={minor}.",
        "findings": findings,
    }
    if save_report:
        report_path = REPO_ROOT / "build" / "qa" / level_id.lower() / f"{plan.unit_id}_offline_qa.json"
        save_json(report_path, report_dict)

    status = "PASS" if verdict == "pass" else "WARN"
    print(f"{status} [Offline {plan.unit_id}]: verdict={verdict} (critical={crit}, major={maj}, minor={minor}, ak={'yes' if unit_ak else 'no'})")
    for f in findings[:6]:
        print(f"   - [{f['severity'].upper()}/{f['axis']}] {f['targetPath']}: expected {f['bookEvidence']!r} | got {f['currentValue']!r}")
    if len(findings) > 6:
        print(f"   ... (+{len(findings) - 6} more in build/qa/{level_id.lower()}/{plan.unit_id}_offline_qa.json)")
    return verdict == "pass", report_dict


def verify_single_unit(
    plan: UnitPlan,
    level_id: str,
    verify_model: str,
    fallback_models: list[str],
    dpi: int,
    auto_fix: bool,
    save_report: bool,
    dry_run: bool,
    client: Any | None = None,
) -> tuple[bool, dict[str, Any] | None]:
    """
    Runs Pass-2 Vision + Grammar + Answer Key verification for a single existing unit JSON.
    Returns (passed, report_dict).
    """
    if not plan.output_path.is_file():
        print(f"SKIP [Verify]: {plan.unit_id} does not exist yet ({plan.output_path.relative_to(REPO_ROOT)})")
        return False, None

    book = get_book_config(level_id)
    render_dir = REPO_ROOT / book["renderDir"]
    cd_doc = load_cd_transcripts(level_id)
    ak_doc = load_answer_key(level_id)
    unit_tracks = transcripts_for_unit(cd_doc, plan.unit_number)
    unit_ak = answer_key_for_unit(ak_doc, plan.unit_number)
    manifest = ensure_pages_rendered(level_id, plan.pdf_pages, dpi=dpi, force=False)
    img_paths = [render_dir / manifest[p]["imagePath"] for p in plan.pdf_pages]

    unit_doc = load_json(plan.output_path)
    prompt = build_verify_prompt(plan, unit_doc, unit_tracks, unit_ak)
    report_path = REPO_ROOT / "build" / "qa" / level_id.lower() / f"{plan.unit_id}_qa.json"

    if dry_run:
        total_kb = sum(p.stat().st_size for p in img_paths if p.is_file()) // 1024
        print(f"[DRY-RUN VERIFY] {plan.unit_id} — {plan.title_fr}")
        print(f"  Verify model:   {verify_model} (fallbacks={fallback_models})")
        print(f"  Images:         {[p.name for p in img_paths]} ({total_kb} KB total)")
        print(f"  CD tracks:      {len(unit_tracks)}")
        print(f"  Answer Key:     {len(unit_ak.get('exercises', [])) if unit_ak else 0} exercise(s)")
        print(f"  Prompt length:  {len(prompt)} chars")
        print(f"  Report output:  {report_path.relative_to(REPO_ROOT)}")
        print(f"  Auto-fix:       {auto_fix}")
        return True, None

    from schemas import ExtractedUnit, VerificationReport, normalize_extracted_unit, summarize_verification_report

    if client is None:
        client = get_gemini_client()

    print(f"-> [Verify {plan.unit_id}] Auditing against pages {plan.book_pages} with {verify_model}...", flush=True)
    t0 = time.time()
    raw_report, usage, used_model = call_gemini_structured(
        client=client,
        model=verify_model,
        system_instruction=VERIFY_SYSTEM_INSTRUCTION,
        prompt_text=prompt,
        image_paths=img_paths,
        schema_dict=VerificationReport.model_json_schema(),
        temperature=0.0,
        fallback_models=fallback_models,
        timeout_seconds=180.0,
        thinking_level="medium",
    )
    parsed_report = VerificationReport.model_validate_json(raw_report)
    report_dict = parsed_report.model_dump()
    report_dict["verifierModel"] = used_model
    report_dict["checkedPages"] = plan.book_pages

    has_blocking, crit, maj, minor = summarize_verification_report(report_dict)
    dt = time.time() - t0
    print(
        f"   [Verify {plan.unit_id}] verdict={parsed_report.verdict} "
        f"(critical={crit}, major={maj}, minor={minor}) in {dt:.1f}s via {used_model} (usage={usage})",
        flush=True,
    )

    if save_report:
        save_json(report_path, report_dict)
        print(f"   Saved QA report -> {report_path.relative_to(REPO_ROOT)}", flush=True)

    if not has_blocking:
        print(f"PASS [Verify]: {plan.unit_id} ({parsed_report.summary})", flush=True)
        return True, report_dict

    for f in parsed_report.findings:
        if f.severity in ("critical", "major"):
            print(f"   - [{f.severity.upper()}/{f.axis}] {f.targetPath}: {f.suggestedFix}", flush=True)

    if not auto_fix:
        print(f"WARN [Verify]: {plan.unit_id} has {crit} critical and {maj} major findings (re-run with --auto-fix to repair).", flush=True)
        return False, report_dict

    # Targeted auto-fix pass using the exact audit findings + book page scans
    print(f"-> [Auto-Fix {plan.unit_id}] Applying {crit + maj} verified fix(es) with {used_model}...", flush=True)
    transcript_pages_used = sorted({int(t["sourcePage"]) for t in unit_tracks if "sourcePage" in t})
    base_unit_prompt = build_unit_prompt(plan, render_dir, manifest, unit_tracks, [])
    repair_prompt = (
        base_unit_prompt
        + "\n\nAn independent Vision + Grammar QA audit found the following discrepancies in the current unit JSON. "
        "Fix EVERY critical, major, and minor issue listed below while keeping all already-correct content intact:\n"
        + json.dumps(report_dict["findings"], ensure_ascii=False, indent=2)
        + "\n\nCurrent unit JSON to repair:\n"
        + json.dumps(unit_doc, ensure_ascii=False, indent=2)
    )

    raw_fixed, fix_usage, fix_model = call_gemini_structured(
        client=client,
        model=used_model,
        system_instruction=UNIT_SYSTEM_INSTRUCTION,
        prompt_text=repair_prompt,
        image_paths=img_paths,
        schema_dict=ExtractedUnit.model_json_schema(),
        temperature=0.0,
        fallback_models=fallback_models,
        timeout_seconds=180.0,
        thinking_level="medium",
    )
    extracted = ExtractedUnit.model_validate_json(raw_fixed)
    repaired = normalize_extracted_unit(extracted, plan, transcript_pages_used=transcript_pages_used)
    repaired = preserve_audio_metadata(unit_doc, repaired)

    py_issues = validate_unit_dict(repaired, expected_id=plan.unit_id)
    if py_issues:
        print(f"FAIL [Auto-Fix Python] {plan.unit_id}: {py_issues[:5]}", flush=True)
        return False, report_dict

    backup_path = REPO_ROOT / "build" / "qa" / level_id.lower() / f"{plan.unit_id}.pre_fix.json"
    save_json(backup_path, unit_doc)
    save_json(plan.output_path, repaired)

    ok, swift_out = run_swift_validator(plan.output_path)
    if not ok:
        # Roll back to pre-fix backup if Swift validation fails
        save_json(plan.output_path, unit_doc)
        print(f"FAIL [Auto-Fix Swift] {plan.unit_id} (rolled back):\n{swift_out}", flush=True)
        return False, report_dict

    report_dict["autoFixed"] = True
    report_dict["fixModel"] = fix_model
    report_dict["fixUsage"] = fix_usage
    if save_report:
        save_json(report_path, report_dict)
    print(f"PASS [Auto-Fix]: {plan.unit_id} repaired & Swift-validated ({swift_out.splitlines()[-1]})", flush=True)
    return True, report_dict


VERIFY_TRANSCRIPTS_SYSTEM_INSTRUCTION = """\
You are a strict, skeptical INDEPENDENT French textbook OCR auditor verifying
`cd_transcripts.json` (the "Transcription du CD audio" appendix of ELI "Grammaire active")
directly against the scanned appendix pages.

Do NOT trust the existing JSON! Read every single column of every scanned page top-to-bottom,
left-to-right, and audit across 4 axes:
1. `ocr_fidelity`: exact French spelling, diacritics (é è ê ë à â ç î ï ô ù û œ), apostrophes,
   proper nouns, numbers, guillemets (« »), and punctuation.
2. `missing_or_extra_item`: no missing tracks, no missing numbered items/dialogues, no duplicated or hallucinated lines.
3. `track_mapping`: `unitNumber`, `exerciseNumber`, and `sourcePage` match the printed headers on the scan.
4. `column_page_merge`: exercises split across two columns or across a page break are merged in order into one track.

Ignore narrow page-edge gutter bleeds from adjacent pages.
Ignore `audioFile`, `sourceFile`, `durationSec`, `itemTimings`, and `ipaAudio` metadata fields (those are generated from MP3 audio alignment).

Set `verdict = "pass"` ONLY when there are 0 `critical` and 0 `major` findings. Otherwise set `verdict = "needs_fix"`.
"""


def build_verify_transcripts_prompt(
    level_id: str,
    book_title: str,
    cd_book_pages: list[int],
    cd_doc: dict[str, Any],
) -> str:
    # Strip audio timing metadata so the vision verifier focuses cleanly on OCR text & mapping
    slim_tracks: list[dict[str, Any]] = []
    for t in cd_doc.get("tracks", []):
        slim_tracks.append(
            {
                "trackNumber": t.get("trackNumber"),
                "unitNumber": t.get("unitNumber"),
                "exerciseNumber": t.get("exerciseNumber"),
                "sourcePage": t.get("sourcePage"),
                "items": t.get("items", []),
            }
        )
    slim_json = json.dumps({"levelId": level_id.lower(), "tracks": slim_tracks}, ensure_ascii=False, indent=2)
    return f"""Perform an independent Pass-2 Vision OCR audit of `cd_transcripts.json` for {book_title} ({level_id.upper()}):

- Attached page images correspond in exact order to book pages: {cd_book_pages}

Current extracted transcripts to audit:
```json
{slim_json}
```

Inspect every page image carefully (left column then right column) and return the structured TranscriptVerificationReport listing every discrepancy found.
"""


def preserve_transcript_audio_metadata(original: dict[str, Any], repaired_tracks: list[dict[str, Any]]) -> dict[str, Any]:
    """Preserves aligned MP3 metadata (trackNumber, audioFile, durationSec, itemTimings, ipaAudio) when repairing OCR text."""
    out = copy.deepcopy(original)
    orig_by_key = {
        (int(t["unitNumber"]), int(t["exerciseNumber"])): t
        for t in original.get("tracks", [])
        if "unitNumber" in t and "exerciseNumber" in t
    }

    merged_tracks: list[dict[str, Any]] = []
    for rt in repaired_tracks:
        track = copy.deepcopy(rt)
        key = (int(track["unitNumber"]), int(track["exerciseNumber"]))
        o_track = orig_by_key.get(key)
        if o_track:
            for field in ("trackNumber", "sourceFile", "audioFile", "durationSec"):
                if o_track.get(field) is not None and track.get(field) is None:
                    track[field] = o_track[field]
            o_timings = o_track.get("itemTimings")
            if isinstance(o_timings, list) and o_timings:
                new_items = track.get("items", [])
                updated_timings = copy.deepcopy(o_timings)
                if isinstance(new_items, list) and len(updated_timings) == len(new_items):
                    for ti, text_fr in zip(updated_timings, new_items):
                        if isinstance(ti, dict):
                            ti["textFr"] = text_fr
                track["itemTimings"] = updated_timings
        merged_tracks.append(track)

    out["tracks"] = merged_tracks
    return out


def verify_cd_transcripts(
    level_id: str,
    verify_model: str,
    fallback_models: list[str],
    dpi: int,
    auto_fix: bool,
    save_report: bool,
    dry_run: bool,
    client: Any | None = None,
) -> tuple[bool, dict[str, Any] | None]:
    """Runs Pass-2 independent Vision OCR verification (and optional auto-fix) on cd_transcripts.json."""
    book = get_book_config(level_id)
    cd_path = REPO_ROOT / book["cdTranscriptsPath"]
    if not cd_path.is_file():
        print(f"SKIP [Verify Transcripts]: {cd_path.relative_to(REPO_ROOT)} does not exist yet.")
        return False, None

    cd_book_pages = [int(p) for p in book.get("cdTranscriptPages", [])]
    if not cd_book_pages:
        print(f"SKIP [Verify Transcripts]: No cdTranscriptPages configured for {level_id}.")
        return False, None

    page_offset = int(book.get("pageOffset", 0))
    pdf_pages = [p + page_offset for p in cd_book_pages]
    render_dir = REPO_ROOT / book["renderDir"]
    manifest = ensure_pages_rendered(level_id, pdf_pages, dpi=dpi, force=False)
    img_paths = [render_dir / manifest[p]["imagePath"] for p in pdf_pages]

    cd_doc = load_json(cd_path)
    prompt = build_verify_transcripts_prompt(level_id, book["bookTitle"], cd_book_pages, cd_doc)
    report_path = REPO_ROOT / "build" / "qa" / level_id.lower() / "cd_transcripts_qa.json"

    if dry_run:
        total_kb = sum(p.stat().st_size for p in img_paths if p.is_file()) // 1024
        print(f"[DRY-RUN VERIFY TRANSCRIPTS] {level_id.upper()} ({len(cd_doc.get('tracks', []))} tracks)")
        print(f"  Verify model:   {verify_model} (fallbacks={fallback_models})")
        print(f"  Images:         {[p.name for p in img_paths]} ({total_kb} KB total)")
        print(f"  Prompt length:  {len(prompt)} chars")
        print(f"  Report output:  {report_path.relative_to(REPO_ROOT)}")
        print(f"  Auto-fix:       {auto_fix}")
        return True, None

    from schemas import ExtractedCDTranscripts, TranscriptVerificationReport, summarize_verification_report

    if client is None:
        client = get_gemini_client()

    print(f"-> [Verify Transcripts {level_id.upper()}] Auditing pages {cd_book_pages} with {verify_model}...", flush=True)
    t0 = time.time()
    raw_report, usage, used_model = call_gemini_structured(
        client=client,
        model=verify_model,
        system_instruction=VERIFY_TRANSCRIPTS_SYSTEM_INSTRUCTION,
        prompt_text=prompt,
        image_paths=img_paths,
        schema_dict=TranscriptVerificationReport.model_json_schema(),
        temperature=0.0,
        fallback_models=fallback_models,
        timeout_seconds=180.0,
        thinking_level="medium",
    )
    parsed_report = TranscriptVerificationReport.model_validate_json(raw_report)
    report_dict = parsed_report.model_dump()
    report_dict["verifierModel"] = used_model
    report_dict["checkedPages"] = cd_book_pages

    has_blocking, crit, maj, minor = summarize_verification_report(report_dict)
    dt = time.time() - t0
    print(
        f"   [Verify Transcripts {level_id.upper()}] verdict={parsed_report.verdict} "
        f"(critical={crit}, major={maj}, minor={minor}) in {dt:.1f}s via {used_model} (usage={usage})",
        flush=True,
    )

    if save_report:
        save_json(report_path, report_dict)
        print(f"   Saved QA report -> {report_path.relative_to(REPO_ROOT)}", flush=True)

    if not has_blocking:
        print(f"PASS [Verify Transcripts]: {level_id.upper()} ({parsed_report.summary})", flush=True)
        return True, report_dict

    for f in parsed_report.findings:
        if f.severity in ("critical", "major"):
            print(f"   - [{f.severity.upper()}/{f.axis}] {f.targetPath}: {f.suggestedFix}", flush=True)

    if not auto_fix:
        print(
            f"WARN [Verify Transcripts]: {level_id.upper()} has {crit} critical and {maj} major findings "
            "(re-run with --auto-fix to repair).",
            flush=True,
        )
        return False, report_dict

    print(f"-> [Auto-Fix Transcripts {level_id.upper()}] Applying {crit + maj} fix(es) with {used_model}...", flush=True)
    repair_prompt = (
        f"Repair the extracted 'Transcription du CD audio' entries for {book['bookTitle']} ({level_id.upper()}) "
        f"using attached pages {cd_book_pages}.\n"
        "Fix EVERY critical, major, and minor discrepancy listed below while keeping all already-correct tracks/items intact:\n"
        + json.dumps(report_dict["findings"], ensure_ascii=False, indent=2)
        + "\n\nCurrent tracks to repair:\n"
        + json.dumps(
            [
                {
                    "trackNumber": t.get("trackNumber"),
                    "unitNumber": t.get("unitNumber"),
                    "exerciseNumber": t.get("exerciseNumber"),
                    "sourcePage": t.get("sourcePage"),
                    "items": t.get("items", []),
                }
                for t in cd_doc.get("tracks", [])
            ],
            ensure_ascii=False,
            indent=2,
        )
    )
    raw_fixed, fix_usage, fix_model = call_gemini_structured(
        client=client,
        model=used_model,
        system_instruction=TRANSCRIPT_SYSTEM_INSTRUCTION,
        prompt_text=repair_prompt,
        image_paths=img_paths,
        schema_dict=ExtractedCDTranscripts.model_json_schema(),
        temperature=0.0,
        fallback_models=fallback_models,
        timeout_seconds=180.0,
        thinking_level="medium",
    )
    parsed_fixed = ExtractedCDTranscripts.model_validate_json(raw_fixed)
    repaired_tracks = [t.model_dump(exclude_none=True) for t in parsed_fixed.tracks]
    repaired_doc = preserve_transcript_audio_metadata(cd_doc, repaired_tracks)

    backup_path = REPO_ROOT / "build" / "qa" / level_id.lower() / "cd_transcripts.pre_fix.json"
    save_json(backup_path, cd_doc)
    save_json(cd_path, repaired_doc)

    ok, swift_out = run_swift_validator(None)
    if not ok:
        save_json(cd_path, cd_doc)
        print(f"FAIL [Auto-Fix Transcripts Swift] (rolled back):\n{swift_out}", flush=True)
        return False, report_dict

    report_dict["autoFixed"] = True
    report_dict["fixModel"] = fix_model
    report_dict["fixUsage"] = fix_usage
    if save_report:
        save_json(report_path, report_dict)
    print(f"PASS [Auto-Fix Transcripts]: {level_id.upper()} repaired & Swift-validated", flush=True)
    return True, report_dict


def parse_args() -> argparse.Namespace:
    cfg = load_books_config()
    p = argparse.ArgumentParser(
        description="Pass-2 Independent Vision + Grammar QA Verifier for Grammaire Active unit JSON & CD transcripts."
    )
    p.add_argument("--level", default="a1", choices=["a1", "a2", "b1", "b2"])
    p.add_argument("--transcripts", action="store_true", help="Verify cd_transcripts.json against scanned CD transcript pages")
    p.add_argument("--units", help="Comma-separated unit IDs or numbers, e.g. 'a1_u07,a1_u08' or '7,8'")
    p.add_argument("--module", help="Verify all existing units in a module, e.g. 'a1_m02'")
    p.add_argument("--all-existing", action="store_true", help="Verify all existing unit JSON files for the level")
    p.add_argument(
        "--model",
        default=cfg.get("verifyModel", "gemini-3.6-flash"),
        help="Independent verifier model (default from books_config.json: gemini-3.6-flash)",
    )
    p.add_argument(
        "--fallback-models",
        default=",".join(cfg.get("fallbackModels", ["gemini-3.8-flash", "gemini-3.6-flash", "gemini-3.5-flash-lite"])),
        help="Comma-separated fallback models if verifier returns 500/503/timeout/429/404",
    )
    p.add_argument("--dpi", type=int, default=int(cfg.get("defaultDpi", 200)))
    p.add_argument("--workers", type=int, default=4, help="Parallel audit workers when running read-only verification (default: 4)")
    p.add_argument("--offline-only", action="store_true", help="Zero-token deterministic check (schema + official Corrigés + audio timings, 0 API calls)")
    p.add_argument("--with-swift", action="store_true", help="Also invoke Swift GrammaireValidator during --offline-only")
    p.add_argument("--auto-fix", action="store_true", help="Automatically repair units/transcripts with critical/major findings")
    p.add_argument("--no-save-report", action="store_true", help="Do not write JSON reports to build/qa/")
    p.add_argument("--dry-run", action="store_true", help="Show audit targets and prompt sizes without calling Gemini API")
    return p.parse_args()


def main() -> int:
    args = parse_args()
    fallbacks = [m.strip() for m in args.fallback_models.split(",") if m.strip()]
    client = None if (args.dry_run or args.offline_only) else get_gemini_client()

    passed_ids: list[str] = []
    failed_ids: list[str] = []

    if args.transcripts:
        if args.offline_only:
            cd_doc = load_cd_transcripts(args.level)
            if not cd_doc:
                print(f"SKIP [Offline Transcripts]: no cd_transcripts.json for {args.level}")
                t_ok = False
            else:
                t_issues = verify_cd_transcripts_timings(cd_doc)
                t_ok = len(t_issues) == 0
                print(f"{'PASS' if t_ok else 'FAIL'} [Offline Transcripts {args.level.upper()}]: {len(cd_doc.get('tracks', []))} tracks, {len(t_issues)} timing issue(s)")
                for iss in t_issues[:10]:
                    print(f"   - {iss}")
        else:
            t_ok, _ = verify_cd_transcripts(
                level_id=args.level,
                verify_model=args.model,
                fallback_models=fallbacks,
                dpi=args.dpi,
                auto_fix=args.auto_fix,
                save_report=not args.no_save_report,
                dry_run=args.dry_run,
                client=client,
            )
        (passed_ids if t_ok else failed_ids).append(f"{args.level}_cd_transcripts")

    has_unit_selection = bool(args.all_existing or args.units or args.module)
    if has_unit_selection:
        plans = compute_unit_plans(args.level)
        if args.all_existing:
            selected = [p for p in plans if p.output_path.is_file()]
        else:
            selected = select_unit_plans(plans, args.units, args.module, all_missing=False)
            selected = [p for p in selected if p.output_path.is_file()]

        if args.offline_only:
            for plan in selected:
                ok, _ = verify_single_unit_offline(
                    plan=plan,
                    level_id=args.level,
                    save_report=not args.no_save_report,
                    run_swift=args.with_swift,
                )
                (passed_ids if ok else failed_ids).append(plan.unit_id)
        else:
            effective_workers = 1 if (args.dry_run or args.auto_fix or len(selected) <= 1) else max(1, min(args.workers, len(selected)))
            if effective_workers == 1:
                for plan in selected:
                    ok, _ = verify_single_unit(
                        plan=plan,
                        level_id=args.level,
                        verify_model=args.model,
                        fallback_models=fallbacks,
                        dpi=args.dpi,
                        auto_fix=args.auto_fix,
                        save_report=not args.no_save_report,
                        dry_run=args.dry_run,
                        client=client,
                    )
                    (passed_ids if ok else failed_ids).append(plan.unit_id)
            else:
                def _run_one(plan: UnitPlan) -> tuple[str, bool]:
                    worker_client = get_gemini_client()
                    ok, _ = verify_single_unit(
                        plan=plan,
                        level_id=args.level,
                        verify_model=args.model,
                        fallback_models=fallbacks,
                        dpi=args.dpi,
                        auto_fix=False,
                        save_report=not args.no_save_report,
                        dry_run=False,
                        client=worker_client,
                    )
                    return plan.unit_id, ok

                with concurrent.futures.ThreadPoolExecutor(max_workers=effective_workers) as pool:
                    results_map: dict[str, bool] = {}
                    futures = {pool.submit(_run_one, plan): plan.unit_id for plan in selected}
                    for fut in concurrent.futures.as_completed(futures):
                        uid = futures[fut]
                        try:
                            _, ok = fut.result()
                            results_map[uid] = ok
                        except Exception as exc:
                            print(f"ERROR [Verify {uid}]: {exc}", flush=True)
                            results_map[uid] = False
                    for plan in selected:
                        (passed_ids if results_map.get(plan.unit_id, False) else failed_ids).append(plan.unit_id)
    elif not args.transcripts:
        print("Specify --transcripts, --units, --module, or --all-existing.")
        return 1

    if not passed_ids and not failed_ids:
        print("No existing files matched selection.")
        return 0

    print(f"\nVerify summary: {len(passed_ids)} passed ({passed_ids}), {len(failed_ids)} needing attention ({failed_ids}).")
    return 1 if failed_ids else 0


if __name__ == "__main__":
    raise SystemExit(main())
