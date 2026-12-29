#!/usr/bin/env python3
"""
Grammaire Active (A1–B2) Multimodal Digitization Pipeline.

Reads rendered PDF page images (via scripts/render_pdf_pages.swift) and calls
Gemini Vision Structured Output (google-genai Interactions API) to extract:
  1. Transcription du CD audio -> data/levels/<lvl>/cd_transcripts.json
  2. Individual Grammar Units  -> data/levels/<lvl>/units/<unit_id>.json

Then validates every output with both Python deep checks and Swift GrammaireValidator,
and optionally registers the unit in level.json, catalog.json, and the iOS App Bundle.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

PIPELINE_DIR = Path(__file__).resolve().parent / "pipeline"
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

from book_utils import (  # noqa: E402
    CONFIG_PATH,
    REPO_ROOT,
    UnitPlan,
    answer_key_for_unit,
    compute_unit_plans,
    get_book_config,
    load_answer_key,
    load_books_config,
    load_cd_transcripts,
    load_dotenv,
    load_json,
    load_render_manifest,
    register_unit_in_manifests,
    save_json,
    transcripts_for_unit,
    validate_unit_dict,
    verify_unit_against_answer_key,
)

INLINE_BYTES_LIMIT = 13 * 1024 * 1024  # Leave safe headroom below Gemini's 20MB inline base64 cap

TRANSCRIPT_SYSTEM_INSTRUCTION = """\
You are an expert French textbook OCR and pedagogy editor digitizing the
"Transcription du CD audio" appendix of the French textbook series "Grammaire active".

Rules:
- Read every scanned page carefully in order from top-to-bottom, left-column then right-column.
- Ignore narrow page-edge gutter bleeds showing cropped numbers/text from an adjacent book page.
- Preserve exact French orthography, diacritics (é è ê ë à â ç î ï ô ù û œ), guillemets (« »), and punctuation.
- Group transcripts strictly by UNITÉ number and Ex number.
- If an exercise continues from the bottom of column 1 to the top of column 2 (or onto the next page), merge all its items in order into a single track entry!
- Output ONLY valid JSON conforming strictly to the provided schema.
"""

UNIT_SYSTEM_INSTRUCTION = """\
You are a senior French-Vietnamese language curriculum author digitizing a unit from
the ELI textbook "Grammaire active" into structured JSON for a native iOS learning app.

Critical extraction rules:
1. FIDELITY TO BOOK & OFFICIAL ANSWER KEY:
   - Extract ALL grammar tables, ALL rules and "Attention :" callout boxes, and ALL numbered exercises on the unit's pages.
   - Ignore narrow gutter bleeds at the extreme left/right edge showing cropped text from adjacent pages.
   - Preserve exact French spelling, accents (é è ê ë à â ç î ï ô ù û œ), apostrophes, and punctuation.
   - Do NOT invent exercises that are not in the book, and do NOT skip exercises.
   - When an Official ELI Answer Key (Corrigés) block is provided in the prompt, treat it as the AUTHORITATIVE ground-truth answer key for every exercise (especially image_prompt_fill, fill_in_blank, inline_choice, matching_pairs, word_order, crossword_grid), while still adding helpful equivalent learner variants (apostrophes, punctuation, valid pronouns) in `accepted`.

2. BILINGUAL VIETNAMESE PEDAGOGY & TTS-FRIENDLY THEORY TABLES:
   - Provide natural, accurate Vietnamese translations (`titleVi`, `subtitleVi`, `summaryVi`, `instructionVi`, `bodyVi`, `explanationVi`).
   - Add one helpful `kind: "tip_vi"` rule tailored to common mistakes Vietnamese learners make on this grammar point (e.g., forgetting silent endings, omitting accents, confusion with Vietnamese grammar).
   - Every exercise item MUST have a concise, specific `explanationVi` explaining WHY the French answer is correct.
   - CRITICAL FOR `grammarLesson.tables` AND `grammarLesson.rules[].examples` (tapped for French TTS):
     * NEVER merge multiple pronouns, variants, or sentences in one French cell or example with `/`, `;`, `\n`, `→`, or optional parentheses like `(e)`, `(s)`, `(ne)` (e.g., NEVER write `"Il / Elle / On parle"`, `"Ils/Elles sont parti(e)s"`, or `"J'appelle / Tu appelles"`).
     * ALWAYS split each pronoun/form into its own natural French row (`Il parle`, `Elle parle`, `On parle`, `Ils parlent`, `Elles parlent`; `Je suis parti`, `Je suis partie`...) paired with an accurate Vietnamese meaning column (`Nghĩa tiếng Việt` or `Nghĩa ngôi`).
     * For single-verb conjugation tables, prefer a clean 2-column layout `["Tiếng Pháp", "Nghĩa tiếng Việt"]` with all 9 separated pronoun rows (`Je`, `Tu`, `Il`, `Elle`, `On`, `Nous`, `Vous`, `Ils`, `Elles`).
     * For multi-verb tables, keep at most 2–3 verb columns per table with Vietnamese verb glosses in headers plus a `Nghĩa ngôi` column so mobile columns stay readable.

3. STRICT EXERCISE TYPE & PAYLOAD MAPPING:
   Choose the single best `type` and populate ONLY its matching `*Payload` field (leave all other `*Payload` fields null):
   - `matching_pairs` -> `matchingPairsPayload` (2-column association, e.g., "Relie...", "Associe...").
   - `inline_choice` or `connector_cloze` -> `inlineChoicePayload` (choosing between 2-4 inline options, "Souligne / Choisis / Coche..."). `correctOption` MUST be an exact element of `options`. For audio exercises (`hasAudio: true`), `correctOption` MUST strictly match the exact form spoken in the provided CD transcript!
   - `fill_in_blank`, `dialogue_fill_blank`, `image_prompt_fill`, `listening_fill_blank`, `sentence_transform`, `error_correction` -> `fillInBlankPayload`.
     * Use exact `___` for every blank in `template`.
     * The count of `___` occurrences in `template` MUST EXACTLY EQUAL `len(blanks)`.
     * In `blanks[i].accepted`, list the canonical French answer first plus any valid equivalent forms (e.g. `["Ils", "Elles"]` when gender is ambiguous, or `["l'", "l’"]` for elided articles).
     * For `image_prompt_fill`, populate `visualCue` (expressive emoji) and `visualCaptionVi` describing the book's drawing.
     * For `sentence_transform`, show the source prompt + newline + `___` so the learner writes the transformed sentence in the single blank, and accept natural punctuation/capitalization variants.
     * For `listening_fill_blank` (or any exercise with CD icon), set `hasAudio: true` and populate `audioTranscriptFr` using the exact text from the provided CD transcript.
   - `word_order` -> `wordOrderPayload` ("Mets les mots dans le bon ordre"). Include all valid French word orders in `acceptedSentences`.
   - `crossword_grid` -> `crosswordGridPayload` ("Complète la grille").
     * Double-check EVERY intersection coordinate `(row, col)` so across and down words have the EXACT SAME uppercase letter!
     * Every `prefilledCells` entry MUST match the exact uppercase letter at `(row, col)` in the solution grid.
     * Verify `0 <= row < rows` and `0 <= col < cols` for every letter of every word.
   - `categorize` -> `categorizePayload` ("Classe les mots / phrases dans les groupes / tableau"). Every item's `categoryId` MUST exist in `categories[*].id`.
   - `listening_liaison`, `listening_cloze_passage`, `free_writing` -> `placeholderPayload` (store the book's exact prompts, reference answers/transcripts, and a Vietnamese rubric so Phase 2 UI widgets can render them later).

4. EXERCISE NUMBERING:
   - Match the textbook's printed exercise numbers (1, 2, 3...) without duplicates.
   - If the book has a printed example (e.g., "Ex. : ..."), put it in `exercise.example` rather than duplicating it as item 1 unless item 1 itself is graded.
"""


def run_swift_renderer(pdf_path: Path, out_dir: Path, pages: list[int], dpi: int, force: bool = False) -> None:
    pages_arg = ",".join(str(p) for p in sorted(set(pages)))
    script = REPO_ROOT / "scripts" / "render_pdf_pages.swift"
    cmd = [
        "swift",
        "-module-cache-path",
        "/tmp/swift-mod-cache",
        str(script),
        "--pdf",
        str(pdf_path),
        "--out",
        str(out_dir),
        "--pages",
        pages_arg,
        "--dpi",
        str(dpi),
    ]
    if force:
        cmd.append("--force")

    env = os.environ.copy()
    env.setdefault("CLANG_MODULE_CACHE_PATH", "/tmp/clang-mod-cache")
    env.setdefault("SWIFT_MODULECACHE_PATH", "/tmp/swift-mod-cache")
    print(f"-> Rendering PDF pages [{pages_arg}] at {dpi} DPI via PDFKit...")
    subprocess.run(cmd, cwd=REPO_ROOT, env=env, check=True)


def run_swift_validator(unit_path: Path | None = None) -> tuple[bool, str]:
    ios_dir = REPO_ROOT / "ios"
    base_cmd = ["swift", "run", "GrammaireValidator"]
    if unit_path is not None:
        base_cmd += ["--unit", str(unit_path)]

    env = os.environ.copy()
    env.setdefault("TMPDIR", "/tmp")
    env.setdefault("CLANG_MODULE_CACHE_PATH", "/tmp/clang-mod-cache")
    env.setdefault("SWIFT_MODULECACHE_PATH", "/tmp/swift-mod-cache")

    proc = subprocess.run(base_cmd, cwd=ios_dir, env=env, capture_output=True, text=True)
    if proc.returncode != 0 and "sandbox_apply: Operation not permitted" in proc.stderr:
        retry_cmd = ["swift", "run", "--disable-sandbox", "GrammaireValidator"]
        if unit_path is not None:
            retry_cmd += ["--unit", str(unit_path)]
        proc = subprocess.run(retry_cmd, cwd=ios_dir, env=env, capture_output=True, text=True)

    output = (proc.stdout + "\n" + proc.stderr).strip()
    return proc.returncode == 0, output


def run_sync_resources() -> None:
    sync_script = REPO_ROOT / "scripts" / "sync_resources.sh"
    subprocess.run([str(sync_script)], cwd=REPO_ROOT, check=True)


def ensure_pages_rendered(level_id: str, pdf_pages: list[int], dpi: int, force: bool = False) -> dict[int, dict[str, Any]]:
    book = get_book_config(level_id)
    pdf_path = REPO_ROOT / book["pdfPath"]
    render_dir = REPO_ROOT / book["renderDir"]
    if not pdf_path.is_file():
        raise FileNotFoundError(
            f"PDF not found at '{pdf_path}'. Drop the book PDF into books/ before running the pipeline."
        )

    manifest = load_render_manifest(level_id)
    missing = [
        p for p in pdf_pages
        if force
        or p not in manifest
        or not manifest[p].get("imagePath")
        or not (render_dir / manifest[p]["imagePath"]).is_file()
    ]
    if missing:
        run_swift_renderer(pdf_path, render_dir, missing, dpi=dpi, force=force)
        manifest = load_render_manifest(level_id)
    return manifest


def get_gemini_client():
    load_dotenv()
    api_key = os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")
    if not api_key:
        raise RuntimeError(
            "Missing GEMINI_API_KEY (or GOOGLE_API_KEY). "
            "Export GEMINI_API_KEY='...' or add it to .env in the repo root, then retry."
        )
    try:
        from google import genai
    except ImportError as exc:
        raise RuntimeError(
            "Missing Python package 'google-genai' (>=2.25.0). "
            "Run via: uv run --project scripts/pipeline python scripts/digitize_unit.py ..."
        ) from exc
    return genai.Client(api_key=api_key)


def compress_image_for_api(img_path: Path, max_dim: int = 1400, quality: int = 82) -> tuple[bytes, str]:
    """Compresses large 200-DPI PNG scans to crisp ~180KB JPEGs via native macOS sips (cached in /tmp)."""
    if img_path.suffix.lower() in {".jpg", ".jpeg"}:
        return img_path.read_bytes(), "image/jpeg"
    cache_dir = Path("/tmp/grammaire_jpeg_cache")
    cache_dir.mkdir(parents=True, exist_ok=True)
    # Include parent dir name (level) + mtime so cache is level-safe and auto-invalidates on re-render
    mtime = int(img_path.stat().st_mtime)
    level_tag = img_path.parent.parent.name
    cached = cache_dir / f"{level_tag}_{img_path.stem}_{max_dim}_q{quality}_{mtime}.jpg"
    if cached.is_file() and cached.stat().st_size > 1000:
        return cached.read_bytes(), "image/jpeg"
    try:
        subprocess.run(
            [
                "/usr/bin/sips",
                "-s",
                "format",
                "jpeg",
                "-s",
                "formatOptions",
                str(quality),
                "-Z",
                str(max_dim),
                str(img_path),
                "--out",
                str(cached),
            ],
            capture_output=True,
            check=True,
        )
        if cached.is_file() and cached.stat().st_size > 1000:
            return cached.read_bytes(), "image/jpeg"
    except Exception:
        pass
    return img_path.read_bytes(), "image/png"


def build_image_inputs(client: Any, image_paths: list[Path]) -> tuple[list[dict[str, Any]], list[Any]]:
    """Compresses scans to sharp JPEGs and encodes inline (base64) or via Files API if > INLINE_BYTES_LIMIT."""
    compressed: list[tuple[Path, bytes, str]] = []
    for img_path in image_paths:
        raw_bytes, mime = compress_image_for_api(img_path)
        compressed.append((img_path, raw_bytes, mime))

    total_bytes = sum(len(b) for _, b, _ in compressed)
    parts: list[dict[str, Any]] = []
    uploaded_files: list[Any] = []

    use_files_api = total_bytes > INLINE_BYTES_LIMIT
    for img_path, raw_bytes, mime in compressed:
        if use_files_api:
            up = client.files.upload(file=str(img_path))
            uploaded_files.append(up)
            parts.append({"type": "image", "uri": up.uri, "mime_type": up.mime_type or mime})
        else:
            b64 = base64.b64encode(raw_bytes).decode("ascii")
            parts.append({"type": "image", "data": b64, "mime_type": mime})
    return parts, uploaded_files


def call_gemini_structured(
    client: Any,
    model: str,
    system_instruction: str,
    prompt_text: str,
    image_paths: list[Path],
    schema_dict: dict[str, Any],
    temperature: float = 0.1,
    fallback_models: list[str] | None = None,
    timeout_seconds: float = 240.0,
    thinking_level: str | None = None,
) -> tuple[str, dict[str, Any], str]:
    """Calls Gemini Interactions API with multimodal images, JSON Schema structured output, and automatic fallback on 503/timeout."""
    image_parts, uploaded_files = build_image_inputs(client, image_paths)
    input_content: list[dict[str, Any]] = [{"type": "text", "text": prompt_text}] + image_parts

    candidates = [model]
    for fb in (fallback_models or []):
        if fb and fb not in candidates:
            candidates.append(fb)

    last_exc: Exception | None = None
    used_model = model
    interaction = None
    try:
        for idx, cand_model in enumerate(candidates):
            used_model = cand_model
            create_kwargs: dict[str, Any] = {
                "model": cand_model,
                "system_instruction": system_instruction,
                "input": input_content,
                "response_format": {
                    "type": "text",
                    "mime_type": "application/json",
                    "schema": schema_dict,
                },
                "store": False,
                "timeout": timeout_seconds,
            }
            # Gemini 3.5+/3.6+/3.8+/4.* deprecated temperature and use thinking_level instead
            gen_cfg: dict[str, Any] = {}
            if cand_model.startswith(("gemini-2.", "gemini-3.0", "gemini-3.1")):
                gen_cfg["temperature"] = temperature
            elif thinking_level:
                gen_cfg["thinking_level"] = thinking_level
            if gen_cfg:
                create_kwargs["generation_config"] = gen_cfg
            try:
                interaction = client.interactions.create(**create_kwargs)
                break
            except Exception as exc:
                last_exc = exc
                err_str = str(exc).lower()
                is_recoverable = any(
                    k in err_str
                    for k in ("500", "503", "internal", "service_unavailable", "high demand", "timeout", "timed out", "429", "rate limit", "404", "not_found", "not found", "recitation")
                )
                if is_recoverable and idx + 1 < len(candidates):
                    print(f"   WARN: Model '{cand_model}' unavailable ({type(exc).__name__}); falling back to '{candidates[idx + 1]}'...", flush=True)
                    continue
                raise
    finally:
        for up in uploaded_files:
            try:
                client.files.delete(name=up.name)
            except Exception:
                pass

    if interaction is None:
        raise last_exc or RuntimeError("Gemini call failed with no response")

    output_text = getattr(interaction, "output_text", None)
    if not output_text:
        raise RuntimeError(f"Gemini ({used_model}) returned empty output_text (status={getattr(interaction, 'status', 'unknown')})")

    usage_info: dict[str, Any] = {}
    usage = getattr(interaction, "usage", None)
    if usage is not None:
        for field in ("total_input_tokens", "total_output_tokens", "total_tokens"):
            val = getattr(usage, field, None)
            if val is not None:
                usage_info[field] = val
    return output_text, usage_info, used_model


def build_unit_prompt(
    plan: UnitPlan,
    render_dir: Path,
    render_manifest: dict[int, dict[str, Any]],
    unit_tracks: list[dict[str, Any]],
    transcript_image_book_pages: list[int],
    unit_answer_key: dict[str, Any] | None = None,
) -> str:
    page_lines = []
    text_hints = []
    for book_p, pdf_p in zip(plan.book_pages, plan.pdf_pages):
        rec = render_manifest.get(pdf_p, {})
        page_lines.append(f"- Book page {book_p} (PDF page {pdf_p}, embedded text={rec.get('hasTextLayer', False)})")
        if rec.get("textPath"):
            tpath = render_dir / rec["textPath"]
            if tpath.is_file():
                txt = tpath.read_text(encoding="utf-8").strip()
                if txt:
                    text_hints.append(f"=== Embedded text hint for book page {book_p} ===\n{txt}")

    transcript_section = ""
    if unit_tracks:
        transcript_section = (
            "Extracted Transcription du CD audio for this unit (use verbatim for audioTranscriptFr):\n"
            + json.dumps(unit_tracks, ensure_ascii=False, indent=2)
        )
    elif transcript_image_book_pages:
        transcript_section = (
            f"CD audio transcript page image(s) attached after the lesson pages: book pages {transcript_image_book_pages}. "
            f"Look up section 'UNITÉ {plan.unit_number}' on those pages for any exercise with a CD icon."
        )
    else:
        transcript_section = "No CD audio tracks were pre-extracted for this unit. If an exercise has a CD icon, mark hasAudio=true."

    ak_section = ""
    if unit_answer_key:
        ak_slim = [
            {
                "exerciseNumber": e.get("exerciseNumber"),
                **({"cdTrackNumber": e["cdTrackNumber"]} if e.get("cdTrackNumber") else {}),
                "rawText": e.get("rawText", ""),
            }
            for e in unit_answer_key.get("exercises", [])
        ]
        ak_section = (
            "\n\nOfficial ELI Answer Key (Corrigés) for this unit — AUTHORITATIVE ground truth for all exercise answers:\n"
            + json.dumps(ak_slim, ensure_ascii=False, indent=2)
        )

    hints_block = ""
    if text_hints:
        hints_block = (
            "\n\nOptional embedded PDF text layer (verify against the page images because visual formatting, "
            "tables, illustrations, and underlining are authoritative):\n"
            + "\n\n".join(text_hints)
        )

    return f"""Digitize the following unit from "{plan.cefr_level} — Grammaire active":

- Unit ID: {plan.unit_id}
- Unit Number: {plan.unit_number}
- CEFR Level: {plan.cefr_level}
- Module ID: {plan.module_id}
- Title (FR): {plan.title_fr}
- Title (VI): {plan.title_vi}
- Book Pages (attached in exact order):
{chr(10).join(page_lines)}

{transcript_section}{ak_section}{hints_block}

Return the complete ExtractedUnit JSON covering every grammar table, rule/Attention box, and exercise printed on pages {plan.book_pages}.
"""


# MARK: - Subcommands

def cmd_inspect_book(level_id: str) -> int:
    book = get_book_config(level_id)
    pdf_path = REPO_ROOT / book["pdfPath"]
    ak_pdf_rel = book.get("answerKeyPdfPath", "")
    ak_pdf_path = REPO_ROOT / ak_pdf_rel if ak_pdf_rel else None
    ak_doc = load_answer_key(level_id)
    render_dir = REPO_ROOT / book["renderDir"]
    render_manifest = load_render_manifest(level_id)
    cd_doc = load_cd_transcripts(level_id)
    audio_dir = REPO_ROOT / book.get("audioDir", f"data/audios/{level_id}")
    mp3_count = len(list(audio_dir.glob("*.mp3"))) if audio_dir.is_dir() else 0

    print(f"=== Book Inspection: {level_id.upper()} ({book['bookTitle']}) ===")
    print(f"Status:          {book['status']}")
    print(f"PDF Path:        {book['pdfPath']} ({'FOUND' if pdf_path.is_file() else 'MISSING'}, {book.get('totalPdfPages', '?')}p)")
    print(f"Answer Key PDF:  {ak_pdf_rel or '-'} ({'FOUND' if ak_pdf_path and ak_pdf_path.is_file() else 'MISSING'})")
    print(f"Answer Key JSON: {book.get('answerKeyPath', '-')} ({'READY: ' + str(ak_doc['unitCount']) + ' units / ' + str(ak_doc['totalExercises']) + ' ex' if ak_doc else 'NOT EXTRACTED YET'})")
    print(f"Render Dir:      {book['renderDir']} ({len(render_manifest)} rendered page(s) in manifest)")
    print(f"Audio MP3s:      {book.get('audioDir', '-')} ({mp3_count} file(s))")
    print(f"CD Transcripts:  {book['cdTranscriptsPath']} ({'READY: ' + str(len(cd_doc.get('tracks', []))) + ' tracks' if cd_doc else 'NOT EXTRACTED YET'})")
    print(f"CD Pages:        {book.get('cdTranscriptPages', [])}")
    print()

    if book["status"] != "ready":
        print(f"Book '{level_id}' is marked '{book['status']}'.")
        if book["status"] == "needs_toc":
            print(f"Next step when tokens are available: ./scripts/digitize_level.sh {level_id} --extract-toc")
        return 0

    plans = compute_unit_plans(level_id)
    header = f"{'Unit':<8} {'Mod':<7} {'Pages':<10} {'PNG':<7} {'Text':<6} {'CD':<4} {'AK':<4} {'JSON':<9} {'Title (FR)'}"
    print(header)
    print("-" * len(header))

    ready_json = 0
    for p in plans:
        page_range = f"{p.book_pages[0]}-{p.book_pages[-1]}" if len(p.book_pages) > 1 else f"{p.book_pages[0]}"
        rendered_cnt = sum(
            1 for pdf_p in p.pdf_pages
            if pdf_p in render_manifest and (render_dir / render_manifest[pdf_p]["imagePath"]).is_file()
        )
        png_status = f"{rendered_cnt}/{len(p.pdf_pages)}"
        text_cnt = sum(1 for pdf_p in p.pdf_pages if render_manifest.get(pdf_p, {}).get("hasTextLayer"))
        text_status = f"{text_cnt}/{len(p.pdf_pages)}" if rendered_cnt else "-"
        cd_cnt = len(transcripts_for_unit(cd_doc, p.unit_number))
        cd_status = str(cd_cnt) if cd_doc else "?"
        ak_unit = answer_key_for_unit(ak_doc, p.unit_number)
        ak_status = str(len(ak_unit.get("exercises", []))) if ak_unit else "-"
        if p.output_path.is_file():
            json_status = "LIVE" if p.is_available else "DRAFT"
            ready_json += 1
        else:
            json_status = "pending"
        print(f"{p.unit_id:<8} {p.module_id:<7} {page_range:<10} {png_status:<7} {text_status:<6} {cd_status:<4} {ak_status:<4} {json_status:<9} {p.title_fr}")

    print()
    print(f"Summary: {ready_json}/{len(plans)} units have JSON files; {len(plans) - ready_json} remaining to digitize.")
    return 0


def cmd_extract_toc(
    level_id: str,
    model: str,
    fallback_models: list[str],
    dpi: int,
    force_render: bool,
    dry_run: bool,
) -> int:
    """
    Bootstraps A2/B1/B2 books_config.json (page ranges) & level.json (unitsIndex)
    by inspecting the Sommaire/TOC pages of the textbook PDF via Gemini Vision.
    """
    book = get_book_config(level_id)
    toc_pages = [int(p) for p in book.get("tocPages", [2, 3])]
    page_offset = int(book.get("pageOffset", 0))
    pdf_pages = [p + page_offset for p in toc_pages]
    manifest = ensure_pages_rendered(level_id, pdf_pages, dpi=dpi, force=force_render)
    render_dir = REPO_ROOT / book["renderDir"]
    image_paths = [render_dir / manifest[p]["imagePath"] for p in pdf_pages]
    ak_doc = load_answer_key(level_id)
    expected_units = ak_doc.get("unitCount") if ak_doc else book.get("answerKeyUnitCount")

    prompt = (
        f"Read the Sommaire / Table des matières pages {toc_pages} of '{book['bookTitle']}' ({level_id.upper()}).\n"
        f"Expected total number of Unités (from official Corrigés): {expected_units}.\n"
        f"Total pages in PDF: {book.get('totalPdfPages', 'unknown')}.\n"
        "Extract every Unité (unitNumber, titleFr, concise titleVi, starting printed sourcePage, logical moduleOrder 1..5) "
        "plus the page lists for Bilan, Auto-évaluation, Phonétique/IPA, Tableaux des conjugaisons, and Transcription du CD audio."
    )

    if dry_run:
        total_kb = sum(p.stat().st_size for p in image_paths if p.is_file()) // 1024
        print(f"[DRY-RUN] Extract TOC for {level_id.upper()} ({book['bookTitle']})")
        print(f"  Model:           {model}")
        print(f"  TOC pages:       {toc_pages} ({total_kb} KB)")
        print(f"  Expected units:  {expected_units}")
        print(f"  Config target:   {CONFIG_PATH.relative_to(REPO_ROOT)}")
        print(f"  Manifest target: {book['levelManifestPath']}")
        return 0

    from schemas import ExtractedBookTOC

    client = get_gemini_client()
    raw_json, usage, used_model = call_gemini_structured(
        client=client,
        model=model,
        system_instruction="You are an expert French textbook editor extracting the Table des matières (Sommaire) accurately.",
        prompt_text=prompt,
        image_paths=image_paths,
        schema_dict=ExtractedBookTOC.model_json_schema(),
        temperature=0.0,
        fallback_models=fallback_models,
        thinking_level="low",
    )
    toc = ExtractedBookTOC.model_validate_json(raw_json)

    # Update books_config.json
    cfg = load_books_config()
    bcfg = cfg["books"][level_id.lower()]
    bcfg["status"] = "ready"
    bcfg["lastUnitEndPage"] = toc.lastUnitEndPage
    bcfg["bilanPages"] = toc.bilanPages
    bcfg["autoEvaluationPages"] = toc.autoEvaluationPages
    bcfg["ipaPages"] = toc.ipaPages
    bcfg["conjugationPages"] = toc.conjugationPages
    bcfg["cdTranscriptPages"] = toc.cdTranscriptPages
    save_json(CONFIG_PATH, cfg)

    # Update data/levels/<lvl>/level.json unitsIndex while preserving existing spiral/module links where matching
    lvl_path = REPO_ROOT / book["levelManifestPath"]
    lvl_doc = load_json(lvl_path)
    existing_by_num = {int(u["unitNumber"]): u for u in lvl_doc.get("unitsIndex", []) if "unitNumber" in u}
    existing_mods = {int(m["order"]): m["id"] for m in lvl_doc.get("modules", []) if "order" in m}

    new_units_index: list[dict[str, Any]] = []
    for u in sorted(toc.units, key=lambda x: x.unitNumber):
        uid = f"{level_id.lower()}_u{u.unitNumber:02d}"
        mod_id = existing_mods.get(u.moduleOrder, f"{level_id.lower()}_m{u.moduleOrder:02d}")
        prev = existing_by_num.get(u.unitNumber, {})
        new_units_index.append(
            {
                "id": uid,
                "unitNumber": u.unitNumber,
                "levelId": level_id.lower(),
                "moduleId": mod_id,
                "titleFr": u.titleFr.strip(),
                "titleVi": u.titleVi.strip(),
                "sourcePage": u.sourcePage,
                "conceptIds": prev.get("conceptIds", []),
                "prerequisiteUnitIds": prev.get("prerequisiteUnitIds", []),
                "nextInSpiralUnitIds": prev.get("nextInSpiralUnitIds", []),
                "isAvailable": bool(prev.get("isAvailable", False)),
            }
        )
    lvl_doc["unitsIndex"] = new_units_index
    save_json(lvl_path, lvl_doc)
    print(f"PASS [TOC {level_id.upper()}]: Extracted {len(new_units_index)} units via {used_model} (usage={usage}) and marked book 'ready'.")
    return 0


def cmd_extract_transcripts(
    level_id: str,
    model: str,
    fallback_models: list[str],
    dpi: int,
    force_render: bool,
    dry_run: bool,
    verify: bool = True,
    verify_model: str | None = None,
    auto_fix_verify: bool = True,
) -> int:
    book = get_book_config(level_id)
    if book["status"] != "ready":
        raise RuntimeError(f"Level '{level_id}' book is not ready yet (status={book['status']}).")

    cd_book_pages = [int(p) for p in book.get("cdTranscriptPages", [])]
    if not cd_book_pages:
        raise RuntimeError(f"No cdTranscriptPages configured for level '{level_id}'.")

    page_offset = int(book.get("pageOffset", 0))
    pdf_pages = [p + page_offset for p in cd_book_pages]
    manifest = ensure_pages_rendered(level_id, pdf_pages, dpi=dpi, force=force_render)
    render_dir = REPO_ROOT / book["renderDir"]
    image_paths = [render_dir / manifest[p]["imagePath"] for p in pdf_pages]

    out_path = REPO_ROOT / book["cdTranscriptsPath"]
    prompt = (
        f"Extract all 'Transcription du CD audio' entries from {book['bookTitle']}.\n"
        f"Attached page images correspond in exact order to book pages: {cd_book_pages}.\n"
        "Merge any exercise whose items split across two columns or across page breaks into one entry."
    )

    if dry_run:
        total_kb = sum(p.stat().st_size for p in image_paths if p.is_file()) // 1024
        v_model = verify_model or load_books_config().get("verifyModel", "gemini-3.6-flash")
        print(f"[DRY-RUN] Extract CD Transcripts for {level_id.upper()}")
        print(f"  Model:        {model}")
        print(f"  Pass-2 QA:    {'ON (' + v_model + ')' if verify else 'SKIPPED (--skip-verify)'}")
        print(f"  Book pages:   {cd_book_pages}")
        print(f"  Image files:  {[p.name for p in image_paths]} ({total_kb} KB total)")
        print(f"  Output path:  {out_path.relative_to(REPO_ROOT)}")
        return 0

    from schemas import ExtractedCDTranscripts

    client = get_gemini_client()
    print(f"-> Calling Gemini ({model}) to extract CD transcripts from pages {cd_book_pages}...")
    t0 = time.time()
    raw_json, usage, used_model = call_gemini_structured(
        client=client,
        model=model,
        system_instruction=TRANSCRIPT_SYSTEM_INSTRUCTION,
        prompt_text=prompt,
        image_paths=image_paths,
        schema_dict=ExtractedCDTranscripts.model_json_schema(),
        temperature=0.0,
        fallback_models=fallback_models,
    )
    parsed = ExtractedCDTranscripts.model_validate_json(raw_json)
    new_tracks = [t.model_dump(exclude_none=True) for t in parsed.tracks]
    if out_path.is_file():
        from verify_unit import preserve_transcript_audio_metadata

        existing = load_cd_transcripts(level_id) or {}
        payload = preserve_transcript_audio_metadata(existing, new_tracks)
        payload["sourcePages"] = cd_book_pages
    else:
        payload = {
            "schemaVersion": "1.0.0",
            "levelId": level_id.lower(),
            "bookTitle": book["bookTitle"],
            "sourcePages": cd_book_pages,
            "tracks": new_tracks,
        }
    save_json(out_path, payload)
    dt = time.time() - t0
    print(f"PASS: Extracted {len(parsed.tracks)} audio exercise tracks with {used_model} to {out_path.relative_to(REPO_ROOT)} in {dt:.1f}s (usage={usage})")

    if verify:
        from verify_unit import verify_cd_transcripts

        v_model = verify_model or load_books_config().get("verifyModel", "gemini-3.6-flash")
        v_ok, _ = verify_cd_transcripts(
            level_id=level_id,
            verify_model=v_model,
            fallback_models=fallback_models,
            dpi=dpi,
            auto_fix=auto_fix_verify,
            save_report=True,
            dry_run=False,
            client=client,
        )
        if not v_ok:
            print(f"FAIL [Pass-2 Verify Transcripts] for {level_id.upper()}.")
            return 1
    return 0


def select_unit_plans(
    plans: list[UnitPlan],
    units_arg: str | None,
    module_arg: str | None,
    all_missing: bool,
) -> list[UnitPlan]:
    by_id = {p.unit_id: p for p in plans}
    if units_arg:
        selected: list[UnitPlan] = []
        for token in units_arg.split(","):
            tok = token.strip().lower()
            if not tok:
                continue
            if tok.isdigit():
                # Allow shorthand e.g. --units 3,4 -> a1_u03, a1_u04
                lvl = plans[0].level_id
                tok = f"{lvl}_u{int(tok):02d}"
            if tok not in by_id:
                raise ValueError(f"Unknown unit '{tok}'. Valid IDs: {plans[0].unit_id}..{plans[-1].unit_id}")
            selected.append(by_id[tok])
        return selected
    if module_arg:
        mod = module_arg.strip().lower()
        matched = [p for p in plans if p.module_id.lower() == mod]
        if not matched:
            raise ValueError(f"No units found for module '{module_arg}'.")
        return matched
    if all_missing:
        return [p for p in plans if not p.output_path.is_file()]
    raise ValueError("Specify --units, --module, --all-missing, --extract-transcripts, or --inspect-book.")


def cmd_validate_only(level_id: str, selected: list[UnitPlan]) -> int:
    failures = 0
    for plan in selected:
        if not plan.output_path.is_file():
            print(f"SKIP: {plan.unit_id} (file does not exist: {plan.output_path.relative_to(REPO_ROOT)})")
            continue
        data = json.loads(plan.output_path.read_text(encoding="utf-8"))
        py_issues = validate_unit_dict(data, expected_id=plan.unit_id)
        if py_issues:
            print(f"FAIL [Python] {plan.unit_id}:")
            for iss in py_issues:
                print(f"  - {iss}")
            failures += 1
            continue
        ok, out = run_swift_validator(plan.output_path)
        if not ok:
            print(f"FAIL [Swift] {plan.unit_id}:\n{out}")
            failures += 1
        else:
            print(f"PASS: {plan.unit_id} ({len(data.get('exercises', []))} exercises)")
    return 1 if failures else 0


def cmd_digitize_units(
    level_id: str,
    selected: list[UnitPlan],
    model: str,
    fallback_models: list[str],
    dpi: int,
    force_render: bool,
    overwrite: bool,
    include_transcript_images: bool,
    max_retries: int,
    register: bool,
    dry_run: bool,
    verify: bool = True,
    verify_model: str | None = None,
    auto_fix_verify: bool = True,
) -> int:
    book = get_book_config(level_id)
    if book["status"] != "ready":
        raise RuntimeError(f"Level '{level_id}' book is not ready yet (status={book['status']}).")

    render_dir = REPO_ROOT / book["renderDir"]
    page_offset = int(book.get("pageOffset", 0))
    cd_doc = load_cd_transcripts(level_id)
    ak_doc = load_answer_key(level_id)
    cd_book_pages = [int(p) for p in book.get("cdTranscriptPages", [])]

    attach_cd_imgs = include_transcript_images or (cd_doc is None and bool(cd_book_pages))

    # Pre-render all needed PDF pages in one fast PDFKit batch!
    needed_pdf_pages: set[int] = set()
    for plan in selected:
        if plan.output_path.is_file() and not overwrite and not dry_run:
            continue
        needed_pdf_pages.update(plan.pdf_pages)
    if attach_cd_imgs and needed_pdf_pages:
        needed_pdf_pages.update(p + page_offset for p in cd_book_pages)

    render_manifest = (
        ensure_pages_rendered(level_id, sorted(needed_pdf_pages), dpi=dpi, force=force_render)
        if needed_pdf_pages
        else load_render_manifest(level_id)
    )

    if dry_run:
        for plan in selected:
            unit_tracks = transcripts_for_unit(cd_doc, plan.unit_number)
            unit_ak = answer_key_for_unit(ak_doc, plan.unit_number)
            img_paths = [render_dir / render_manifest[p]["imagePath"] for p in plan.pdf_pages]
            t_pages_attached: list[int] = []
            if attach_cd_imgs and not unit_tracks:
                t_pages_attached = cd_book_pages
                img_paths += [render_dir / render_manifest[p + page_offset]["imagePath"] for p in cd_book_pages]
            total_kb = sum(p.stat().st_size for p in img_paths if p.is_file()) // 1024
            prompt = build_unit_prompt(plan, render_dir, render_manifest, unit_tracks, t_pages_attached, unit_ak)
            print(f"[DRY-RUN] {plan.unit_id} — {plan.title_fr}")
            print(f"  Book pages:       {plan.book_pages} (PDF {plan.pdf_pages})")
            print(f"  Images attached:  {[p.name for p in img_paths]} ({total_kb} KB total)")
            print(f"  CD context:       {len(unit_tracks)} pre-extracted track(s); attached transcript imgs={t_pages_attached}")
            print(f"  Official Corrigé: {len(unit_ak.get('exercises', [])) if unit_ak else 0} exercise(s) from answer_key.json")
            print(f"  Pass-2 QA:        {'ON (' + (verify_model or load_books_config().get('verifyModel', 'gemini-3.6-flash')) + ')' if verify else 'SKIPPED (--skip-verify)'}")
            print(f"  Prompt length:    {len(prompt)} chars")
            print(f"  Output target:    {plan.output_path.relative_to(REPO_ROOT)} (exists={plan.output_path.is_file()})")
        return 0

    from schemas import ExtractedUnit, normalize_extracted_unit

    client = get_gemini_client()
    schema_dict = ExtractedUnit.model_json_schema()

    succeeded: list[str] = []
    failed: list[str] = []

    for plan in selected:
        if plan.output_path.is_file() and not overwrite:
            print(f"SKIP: {plan.unit_id} already exists ({plan.output_path.relative_to(REPO_ROOT)}). Use --overwrite to regenerate.")
            continue

        unit_tracks = transcripts_for_unit(cd_doc, plan.unit_number)
        unit_ak = answer_key_for_unit(ak_doc, plan.unit_number)
        img_paths = [render_dir / render_manifest[p]["imagePath"] for p in plan.pdf_pages]
        t_pages_attached: list[int] = []
        if attach_cd_imgs and not unit_tracks:
            t_pages_attached = cd_book_pages
            img_paths += [render_dir / render_manifest[p + page_offset]["imagePath"] for p in cd_book_pages]

        base_prompt = build_unit_prompt(plan, render_dir, render_manifest, unit_tracks, t_pages_attached, unit_ak)
        prompt = base_prompt
        transcript_pages_used = sorted({int(t["sourcePage"]) for t in unit_tracks if "sourcePage" in t})

        unit_doc: dict[str, Any] | None = None
        last_candidate: dict[str, Any] | None = None
        last_errors: list[str] = []

        for attempt in range(1, max_retries + 2):
            print(f"-> [{plan.unit_id}] Attempt {attempt}/{max_retries + 1} with {model} ({len(img_paths)} image(s))...", flush=True)
            t0 = time.time()
            try:
                raw_json, usage, used_model = call_gemini_structured(
                    client=client,
                    model=model,
                    system_instruction=UNIT_SYSTEM_INSTRUCTION,
                    prompt_text=prompt,
                    image_paths=img_paths,
                    schema_dict=schema_dict,
                    temperature=0.1,
                    fallback_models=fallback_models,
                    timeout_seconds=150.0,
                    thinking_level="low",
                )
                extracted = ExtractedUnit.model_validate_json(raw_json)
                candidate = normalize_extracted_unit(
                    extracted=extracted,
                    plan=plan,
                    transcript_pages_used=transcript_pages_used,
                )
                # Auto-inject real CD audio file & aligned item timestamps from cd_transcripts.json if present
                tracks_by_ex = {int(t["exerciseNumber"]): t for t in unit_tracks if "exerciseNumber" in t}
                for ex in candidate.get("exercises", []):
                    t_match = tracks_by_ex.get(int(ex["exerciseNumber"]))
                    if not t_match:
                        continue
                    if t_match.get("trackNumber"):
                        ex["hasAudio"] = True
                        ex["cdTrackNumber"] = int(t_match["trackNumber"])
                    if t_match.get("audioFile"):
                        ex["audioFile"] = t_match["audioFile"]
                    timings = {int(ti["itemIndex"]): ti for ti in t_match.get("itemTimings", [])}
                    items = ex.get("payload", {}).get("items", [])
                    if isinstance(items, list) and timings:
                        for i_idx, it in enumerate(items, start=1):
                            ti = timings.get(i_idx)
                            if ti:
                                it["audioStartSec"] = ti["startSec"]
                                it["audioEndSec"] = ti["endSec"]
                                if not it.get("audioTranscriptFr") and ti.get("textFr"):
                                    it["audioTranscriptFr"] = ti["textFr"]
                last_candidate = candidate
                py_issues = validate_unit_dict(candidate, expected_id=plan.unit_id)
                ak_findings = verify_unit_against_answer_key(candidate, unit_ak)
                ak_critical = [
                    f"[Corrigés mismatch] {f['targetPath']}: expected {f['bookEvidence']!r}, got {f['currentValue']!r}"
                    for f in ak_findings
                    if f.get("severity") == "critical"
                ]
                all_issues = py_issues + ak_critical
                dt = time.time() - t0
                if not all_issues:
                    unit_doc = candidate
                    print(
                        f"   Parsed & validated {plan.unit_id} with {used_model} "
                        f"({len(candidate['exercises'])} exercises, ak_notes={len(ak_findings)}) in {dt:.1f}s (usage={usage})",
                        flush=True,
                    )
                    break
                last_errors = all_issues
                print(f"   WARN: {len(all_issues)} validation issue(s) on attempt {attempt}: {all_issues[:3]}", flush=True)
                prompt = (
                    base_prompt
                    + "\n\nYour previous JSON had the following validation / official Corrigés errors that MUST be fixed:\n"
                    + "\n".join(f"- {e}" for e in all_issues)
                    + "\n\nPrevious JSON output:\n"
                    + raw_json
                )
            except Exception as exc:
                last_errors = [str(exc)]
                print(f"   ERROR on attempt {attempt}: {exc}", flush=True)

        if unit_doc is None:
            if last_candidate is not None:
                draft_path = plan.output_path.with_suffix(".draft.json")
                save_json(draft_path, last_candidate)
                print(f"   Saved unvalidated draft to {draft_path.relative_to(REPO_ROOT)} for manual repair.", flush=True)
            print(f"FAIL: Could not produce valid JSON for {plan.unit_id}. Last errors: {last_errors}", flush=True)
            failed.append(plan.unit_id)
            continue

        save_json(plan.output_path, unit_doc)

        ok, swift_out = run_swift_validator(plan.output_path)
        if not ok:
            print(f"FAIL [Swift GrammaireValidator] for {plan.unit_id}:\n{swift_out}")
            failed.append(plan.unit_id)
            continue
        print(f"PASS [Swift]: {swift_out.splitlines()[-1]}")

        if verify:
            from verify_unit import verify_single_unit

            v_model = verify_model or load_books_config().get("verifyModel", "gemini-3.6-flash")
            v_ok, _ = verify_single_unit(
                plan=plan,
                level_id=level_id,
                verify_model=v_model,
                fallback_models=fallback_models,
                dpi=dpi,
                auto_fix=auto_fix_verify,
                save_report=True,
                dry_run=False,
                client=client,
            )
            if not v_ok:
                print(f"FAIL [Pass-2 Verify] for {plan.unit_id}; skipping registration until resolved.")
                failed.append(plan.unit_id)
                continue

        if register:
            register_unit_in_manifests(level_id, plan.unit_id)
            print(f"   Registered {plan.unit_id} in level.json & catalog.json")
        succeeded.append(plan.unit_id)

    if register and succeeded:
        print("-> Syncing resources to iOS App Bundle & running full multi-level GrammaireValidator...")
        run_sync_resources()
        ok, full_out = run_swift_validator(None)
        if not ok:
            print(f"FAIL [Full Validator]:\n{full_out}")
            return 1
        print(full_out.splitlines()[-1])

    print(f"\nBatch summary: {len(succeeded)} succeeded ({succeeded}), {len(failed)} failed ({failed}).")
    return 1 if failed else 0


def parse_args() -> argparse.Namespace:
    cfg = load_books_config()
    p = argparse.ArgumentParser(
        description="Digitize Grammaire Active PDF books into validated unit.schema.json v2.0.0 files."
    )
    p.add_argument("--level", default="a1", choices=["a1", "a2", "b1", "b2"], help="Target CEFR level (default: a1)")
    p.add_argument("--inspect-book", action="store_true", help="Inspect book config, page mapping, and digitization status")
    p.add_argument("--extract-toc", action="store_true", help="Bootstrap A2/B1/B2 Sommaire (unitsIndex + appendix page ranges) into level.json & books_config.json")
    p.add_argument("--extract-transcripts", action="store_true", help="OCR Transcription du CD audio pages into cd_transcripts.json")
    p.add_argument("--units", help="Comma-separated unit IDs or numbers, e.g. 'a1_u03,a1_u04' or '3,4'")
    p.add_argument("--module", help="Digitize all units in a module, e.g. 'a1_m01'")
    p.add_argument("--all-missing", action="store_true", help="Select all units that do not yet have a JSON file")
    p.add_argument("--validate-only", action="store_true", help="Run Python + Swift deep validation without calling Gemini")
    p.add_argument("--dry-run", action="store_true", help="Render pages and print request summary without calling Gemini API")
    p.add_argument("--model", default=cfg.get("defaultModel", "gemini-3.8-flash"), help="Gemini model ID (default: gemini-3.8-flash)")
    p.add_argument(
        "--fallback-models",
        default=",".join(cfg.get("fallbackModels", ["gemini-3.5-flash-lite", "gemini-3.1-flash-lite"])),
        help="Comma-separated fallback models if primary returns 503/timeout/429",
    )
    p.add_argument("--dpi", type=int, default=int(cfg.get("defaultDpi", 200)), help="PDFKit render DPI (default: 200)")
    p.add_argument("--force-render", action="store_true", help="Re-render cached PDF page PNGs")
    p.add_argument("--overwrite", action="store_true", help="Overwrite existing unit JSON files")
    p.add_argument("--include-transcript-images", action="store_true", help="Always attach CD transcript PNGs directly")
    p.add_argument("--max-retries", type=int, default=2, help="Max self-repair retries when validation fails (default: 2)")
    p.add_argument("--verify", action="store_true", help="Explicitly enable Pass-2 independent QA verification (enabled by default)")
    p.add_argument("--skip-verify", action="store_true", help="Skip Pass-2 independent Vision + Grammar QA verification (fast draft mode only)")
    p.add_argument("--verify-model", default=cfg.get("verifyModel", "gemini-3.6-flash"), help="Independent model used for Pass-2 verify")
    p.add_argument("--no-auto-fix", action="store_true", help="Report Pass-2 verify findings without auto-fixing")
    p.add_argument("--register", action="store_true", help="Mark validated units available in level.json & catalog.json, sync bundle, and run full GrammaireValidator")
    return p.parse_args()


def main() -> int:
    args = parse_args()
    fallback_models = [m.strip() for m in args.fallback_models.split(",") if m.strip()]
    should_verify = not args.skip_verify
    try:
        if args.inspect_book:
            return cmd_inspect_book(args.level)
        if args.extract_toc:
            return cmd_extract_toc(
                level_id=args.level,
                model=args.model,
                fallback_models=fallback_models,
                dpi=args.dpi,
                force_render=args.force_render,
                dry_run=args.dry_run,
            )
        if args.extract_transcripts:
            return cmd_extract_transcripts(
                level_id=args.level,
                model=args.model,
                fallback_models=fallback_models,
                dpi=args.dpi,
                force_render=args.force_render,
                dry_run=args.dry_run,
                verify=should_verify,
                verify_model=args.verify_model,
                auto_fix_verify=not args.no_auto_fix,
            )

        plans = compute_unit_plans(args.level)
        selected = select_unit_plans(plans, args.units, args.module, args.all_missing)
        if not selected:
            print("No matching units to process.")
            return 0

        if args.validate_only:
            return cmd_validate_only(args.level, selected)

        return cmd_digitize_units(
            level_id=args.level,
            selected=selected,
            model=args.model,
            fallback_models=fallback_models,
            dpi=args.dpi,
            force_render=args.force_render,
            overwrite=args.overwrite,
            include_transcript_images=args.include_transcript_images,
            max_retries=args.max_retries,
            register=args.register,
            dry_run=args.dry_run,
            verify=should_verify,
            verify_model=args.verify_model,
            auto_fix_verify=not args.no_auto_fix,
        )
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
