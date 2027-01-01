"""Pydantic v2 extraction schemas for Gemini Structured Output + deterministic normalizer."""

from __future__ import annotations

from typing import Any, Literal, Optional
from pydantic import BaseModel, Field

from book_utils import (
    FILL_LIKE_TYPES,
    INLINE_CHOICE_TYPES,
    PLACEHOLDER_TYPES,
    UnitPlan,
    summarize_verification_report,
)


# MARK: - Book TOC & Appendix Discovery Schema (A2–B2 bootstrap)

class ExtractedTOCUnit(BaseModel):
    unitNumber: int = Field(description="Printed Unité number (1, 2, 3...).")
    titleFr: str = Field(description="Exact French unit title printed in the Sommaire / Table des matières.")
    titleVi: str = Field(description="Concise Vietnamese translation of the unit title.")
    sourcePage: int = Field(description="Printed starting book page number for this unit.")
    moduleOrder: int = Field(ge=1, le=8, description="Suggested logical module group number (1..5).")


class ExtractedBookTOC(BaseModel):
    units: list[ExtractedTOCUnit] = Field(description="Ordered list of every Unité from the Sommaire.")
    lastUnitEndPage: int = Field(description="Last printed book page of the final Unité (just before Bilan).")
    bilanPages: list[int] = Field(default_factory=list, description="Printed book page numbers for Bilan.")
    autoEvaluationPages: list[int] = Field(default_factory=list, description="Printed page numbers for Auto-évaluation.")
    ipaPages: list[int] = Field(default_factory=list, description="Printed page numbers for Phonétique / Sons du français.")
    conjugationPages: list[int] = Field(default_factory=list, description="Printed page numbers for Tableaux des conjugaisons.")
    cdTranscriptPages: list[int] = Field(default_factory=list, description="Printed page numbers for Transcription du CD audio.")


# MARK: - CD Audio Transcripts Schema (Pages 92-95 of A1)

class ExtractedCDTrack(BaseModel):
    trackNumber: Optional[int] = Field(
        default=None,
        description="Sequential CD track number if printed, otherwise null.",
    )
    unitNumber: int = Field(description="Unit number printed above the section, e.g., 1 for UNITÉ 1.")
    exerciseNumber: int = Field(description="Exercise number printed under the unit, e.g., 6 for Ex 6.")
    sourcePage: int = Field(description="Book page number of the transcript (e.g., 92, 93, 94, 95).")
    items: list[str] = Field(
        description="Ordered list of spoken French sentences, dialogues, paragraphs, or word items for this exercise."
    )


class ExtractedCDTranscripts(BaseModel):
    tracks: list[ExtractedCDTrack] = Field(
        description="All audio exercise transcripts across the provided Transcription du CD audio pages, merging items that continue across columns or pages."
    )


# MARK: - Grammar Lesson Schemas

class ExtractedGrammarTable(BaseModel):
    titleFr: str = Field(description="French table heading (e.g. 'Conjugaison au présent').")
    titleVi: str = Field(description="Concise Vietnamese translation of the table heading.")
    headers: list[str] = Field(description="Column header labels.")
    rows: list[list[str]] = Field(description="Table rows; every row must have the exact same length as headers.")


class ExtractedGrammarExample(BaseModel):
    fr: str = Field(description="French example sentence or phrase.")
    vi: str = Field(description="Natural Vietnamese translation.")
    highlight: Optional[str] = Field(default=None, description="Key grammar word/morpheme to highlight.")


class ExtractedGrammarRule(BaseModel):
    kind: Literal["rule", "attention", "tip_vi", "register_b2"] = Field(
        description="'rule' for main grammar rules, 'attention' for Attention! boxes, 'tip_vi' for practical tips tailored to Vietnamese learners."
    )
    titleFr: Optional[str] = Field(default=None, description="Short French title for the rule card.")
    titleVi: Optional[str] = Field(default=None, description="Short Vietnamese title for the rule card.")
    bodyFr: str = Field(description="Concise French rule text faithful to the textbook.")
    bodyVi: str = Field(description="Clear Vietnamese explanation for Vietnamese learners.")
    examples: list[ExtractedGrammarExample] = Field(default_factory=list)


class ExtractedGrammarLesson(BaseModel):
    summaryVi: str = Field(description="1-2 sentence Vietnamese overview of what this unit teaches.")
    tables: list[ExtractedGrammarTable] = Field(default_factory=list)
    rules: list[ExtractedGrammarRule] = Field(default_factory=list)


# MARK: - Typed Exercise Payloads (flat optional fields avoid complex anyOf unions in JSON Schema)

class ExtractedMatchingPair(BaseModel):
    left: str
    right: str
    explanationVi: str


class ExtractedMatchingPairsPayload(BaseModel):
    pairs: list[ExtractedMatchingPair]


class ExtractedInlineChoiceItem(BaseModel):
    beforeBlank: str = Field(description="Text before the choice pill (may be empty).")
    options: list[str] = Field(description="At least 2 choices presented inline.")
    correctOption: str = Field(description="Must be an exact string from options.")
    afterBlank: str = Field(description="Text after the choice pill (may be empty).")
    explanationVi: str


class ExtractedInlineChoicePayload(BaseModel):
    items: list[ExtractedInlineChoiceItem]


class ExtractedBlankSpec(BaseModel):
    accepted: list[str] = Field(
        description="Accepted French answer(s) for this blank, first entry is canonical. Include capitalization or equivalent variants where appropriate."
    )


class ExtractedFillInBlankItem(BaseModel):
    template: str = Field(
        description="Sentence or dialogue with exact '___' marker for each blank. Number of '___' MUST equal len(blanks)."
    )
    blanks: list[ExtractedBlankSpec]
    explanationVi: str
    audioTranscriptFr: Optional[str] = Field(
        default=None,
        description="Full spoken French transcript from Transcription du CD if this exercise has audio.",
    )
    visualCue: Optional[str] = Field(
        default=None,
        description="Emoji or concise visual symbol representing the textbook illustration (for image_prompt_fill).",
    )
    visualCaptionVi: Optional[str] = Field(
        default=None,
        description="Short Vietnamese description of the textbook illustration (for image_prompt_fill).",
    )


class ExtractedFillInBlankPayload(BaseModel):
    items: list[ExtractedFillInBlankItem]


class ExtractedWordOrderItem(BaseModel):
    tokens: list[str] = Field(description="Scrambled word tokens as printed in the book.")
    acceptedSentences: list[str] = Field(description="Valid correctly ordered French sentence(s).")
    audioTranscriptFr: Optional[str] = None
    explanationVi: str


class ExtractedWordOrderPayload(BaseModel):
    items: list[ExtractedWordOrderItem]


class ExtractedCrosswordWord(BaseModel):
    direction: Literal["across", "down"]
    row: int = Field(description="0-based start row.")
    col: int = Field(description="0-based start column.")
    answer: str = Field(description="UPPERCASE French word including accents if printed (e.g. ÊTES).")
    clueVi: str = Field(description="Short clue in Vietnamese or French-Vietnamese.")


class ExtractedPrefilledCell(BaseModel):
    row: int
    col: int
    letter: str = Field(description="Single UPPERCASE prefilled letter matching the word at (row, col).")


class ExtractedCrosswordGridPayload(BaseModel):
    rows: int
    cols: int
    words: list[ExtractedCrosswordWord]
    prefilledCells: list[ExtractedPrefilledCell] = Field(default_factory=list)


class ExtractedCategory(BaseModel):
    id: str = Field(description="Short category key e.g. 'cat_masc', 'cat_fem', 'cat_A', 'cat_B'.")
    titleFr: str
    subtitleVi: str


class ExtractedCategorizeItem(BaseModel):
    text: str
    categoryId: str = Field(description="Must match one of categories[*].id.")
    explanationVi: str


class ExtractedCategorizePayload(BaseModel):
    categories: list[ExtractedCategory]
    items: list[ExtractedCategorizeItem]


class ExtractedPlaceholderPayload(BaseModel):
    promptsFr: list[str] = Field(
        default_factory=list,
        description="Source French sentences/prompts for exercises whose interactive UI is scheduled for Phase 2 (listening_liaison, listening_cloze_passage, free_writing).",
    )
    referenceAnswersFr: list[str] = Field(
        default_factory=list,
        description="Reference French solution(s) or full CD transcript sentences.",
    )
    rubricVi: Optional[str] = Field(
        default=None,
        description="Short Vietnamese self-check checklist or liaison/cloze explanation.",
    )


class ExtractedExerciseExample(BaseModel):
    promptFr: Optional[str] = None
    answerFr: Optional[str] = None
    noteVi: Optional[str] = None


ExerciseTypeLiteral = Literal[
    "matching_pairs",
    "inline_choice",
    "fill_in_blank",
    "dialogue_fill_blank",
    "word_order",
    "crossword_grid",
    "image_prompt_fill",
    "listening_fill_blank",
    "categorize",
    "sentence_transform",
    "listening_liaison",
    "listening_cloze_passage",
    "error_correction",
    "connector_cloze",
    "free_writing",
    "label_diagram",
]


class ExtractedExercise(BaseModel):
    exerciseNumber: int = Field(description="Exercise number printed in the textbook (1, 2, 3...).")
    type: ExerciseTypeLiteral
    instructionFr: str = Field(description="Exact French instruction printed in the book.")
    instructionVi: str = Field(description="Clear Vietnamese translation of the instruction.")
    sourcePage: int = Field(description="Printed book page number where this exercise starts.")
    grammarTag: str = Field(description="Short snake_case tag e.g. 'feminine_adjectives', 'er_verbs_present'.")
    difficulty: int = Field(ge=1, le=4, description="1 (basic) to 4 (challenging).")
    points: Optional[int] = Field(default=None, description="Suggested points (typically equal to item/blank count).")
    hasAudio: bool = Field(default=False, description="True if the book shows a CD/headphone icon for this exercise.")
    cdTrackNumber: Optional[int] = Field(default=None, description="Printed CD track number if visible.")
    example: Optional[ExtractedExerciseExample] = None

    # Populate ONLY the payload matching `type`:
    matchingPairsPayload: Optional[ExtractedMatchingPairsPayload] = None
    inlineChoicePayload: Optional[ExtractedInlineChoicePayload] = None
    fillInBlankPayload: Optional[ExtractedFillInBlankPayload] = None
    wordOrderPayload: Optional[ExtractedWordOrderPayload] = None
    crosswordGridPayload: Optional[ExtractedCrosswordGridPayload] = None
    categorizePayload: Optional[ExtractedCategorizePayload] = None
    placeholderPayload: Optional[ExtractedPlaceholderPayload] = None


class ExtractedUnit(BaseModel):
    subtitleVi: str = Field(description="Concise 1-sentence Vietnamese subtitle describing the unit's learning goal.")
    estimatedMinutes: int = Field(ge=5, le=45, description="Estimated study duration in minutes (typically 10-18).")
    grammarLesson: ExtractedGrammarLesson
    exercises: list[ExtractedExercise]


# MARK: - Pass-2 Independent Vision + Grammar Verification Schema

class VerificationFinding(BaseModel):
    severity: Literal["critical", "major", "minor"] = Field(
        description=(
            "'critical' = wrong French grammar answer, wrong correctOption/categoryId, missing exercise/item, "
            "or broken OCR changing meaning; 'major' = missing valid accepted variant (e.g. elision/pronoun/gender) "
            "or inaccurate Vietnamese explanation/audio mismatch; 'minor' = tiny punctuation/typo/formatting polish."
        )
    )
    axis: Literal[
        "ocr_fidelity",
        "grammar_answer",
        "accepted_variants",
        "audio_alignment",
        "vietnamese_pedagogy",
    ]
    targetPath: str = Field(
        description="JSON path or exercise/item ID where the issue occurs, e.g. 'a1_u12_ex03_i05.blanks[0].accepted'."
    )
    bookEvidence: str = Field(
        description="Exact French text, answer, or transcript observed directly on the textbook scan."
    )
    currentValue: str = Field(description="What the current unit JSON contains.")
    suggestedFix: str = Field(description="Exact concrete fix to align the JSON with the textbook and French grammar.")


class VerificationReport(BaseModel):
    unitId: str
    verdict: Literal["pass", "needs_fix"] = Field(
        description="'pass' ONLY when there are 0 critical and 0 major findings; otherwise 'needs_fix'."
    )
    checkedExercises: int = Field(ge=0, description="Total number of exercises independently audited against the scans.")
    summary: str = Field(description="Concise 1-3 sentence audit summary.")
    findings: list[VerificationFinding] = Field(default_factory=list)


class TranscriptVerificationFinding(BaseModel):
    severity: Literal["critical", "major", "minor"] = Field(
        description=(
            "'critical' = missing/extra track or item, wrong unitNumber/exerciseNumber mapping, or broken OCR changing meaning; "
            "'major' = diacritic/spelling/wording error in French transcript or split-column merge error; "
            "'minor' = tiny punctuation/spacing polish."
        )
    )
    axis: Literal[
        "ocr_fidelity",
        "missing_or_extra_item",
        "track_mapping",
        "column_page_merge",
    ]
    targetPath: str = Field(
        description="Track and item reference, e.g. 'unit=2 ex=5 items[2]' or 'unit=7 ex=4'."
    )
    bookEvidence: str = Field(description="Exact French text observed directly on the scanned Transcription du CD page.")
    currentValue: str = Field(description="What the current cd_transcripts.json contains.")
    suggestedFix: str = Field(description="Exact concrete fix to match the textbook scan.")


class TranscriptVerificationReport(BaseModel):
    levelId: str
    verdict: Literal["pass", "needs_fix"] = Field(
        description="'pass' ONLY when there are 0 critical and 0 major findings; otherwise 'needs_fix'."
    )
    checkedTracks: int = Field(ge=0, description="Total number of audio exercise tracks independently audited.")
    summary: str = Field(description="Concise 1-3 sentence audit summary.")
    findings: list[TranscriptVerificationFinding] = Field(default_factory=list)


# MARK: - Deterministic Normalizer -> unit.schema.json v2.0.0

def _clean_str(val: str) -> str:
    return val.strip()


def _expand_elision_variants(accepted: list[str]) -> list[str]:
    """Ensure l' answers also accept curly apostrophe l’ (matching a1_u02 style)."""
    out: list[str] = []
    for ans in accepted:
        cleaned = ans.strip()
        if not cleaned:
            continue
        if cleaned not in out:
            out.append(cleaned)
        if "'" in cleaned:
            curly = cleaned.replace("'", "’")
            if curly not in out and cleaned in {"l'", "d'", "j'", "n'", "c'", "s'", "m'", "t'", "qu'"}:
                out.append(curly)
    return out


def normalize_extracted_unit(
    extracted: ExtractedUnit,
    plan: UnitPlan,
    transcript_pages_used: list[int] | None = None,
) -> dict[str, Any]:
    """Converts LLM ExtractedUnit + authoritative level.json metadata into unit.schema.json v2.0.0."""
    uid = plan.unit_id

    source_pages = list(plan.book_pages)
    if transcript_pages_used:
        for tp in transcript_pages_used:
            if tp not in source_pages:
                source_pages.append(tp)
    source_pages.sort()

    tables_out: list[dict[str, Any]] = []
    for idx, tbl in enumerate(extracted.grammarLesson.tables, start=1):
        tables_out.append(
            {
                "id": f"{uid}_tbl_{idx:02d}",
                "titleFr": _clean_str(tbl.titleFr),
                "titleVi": _clean_str(tbl.titleVi),
                "headers": [_clean_str(h) for h in tbl.headers],
                "rows": [[_clean_str(cell) for cell in row] for row in tbl.rows],
            }
        )

    rules_out: list[dict[str, Any]] = []
    for idx, rule in enumerate(extracted.grammarLesson.rules, start=1):
        r_dict: dict[str, Any] = {
            "id": f"{uid}_rule_{idx:02d}",
            "kind": rule.kind,
            "bodyFr": _clean_str(rule.bodyFr),
            "bodyVi": _clean_str(rule.bodyVi),
        }
        if rule.titleFr:
            r_dict["titleFr"] = _clean_str(rule.titleFr)
        if rule.titleVi:
            r_dict["titleVi"] = _clean_str(rule.titleVi)
        if rule.examples:
            ex_list = []
            for ex in rule.examples:
                e_obj: dict[str, Any] = {"fr": _clean_str(ex.fr), "vi": _clean_str(ex.vi)}
                if ex.highlight:
                    e_obj["highlight"] = _clean_str(ex.highlight)
                ex_list.append(e_obj)
            r_dict["examples"] = ex_list
        rules_out.append(r_dict)

    exercises_out: list[dict[str, Any]] = []
    for ex in sorted(extracted.exercises, key=lambda e: e.exerciseNumber):
        ex_id = f"{uid}_ex{ex.exerciseNumber:02d}"
        ex_type = ex.type
        payload_out: dict[str, Any] = {}

        if ex_type == "matching_pairs" and ex.matchingPairsPayload:
            payload_out = {
                "pairs": [
                    {
                        "id": f"{ex_id}_p{i}",
                        "left": _clean_str(p.left),
                        "right": _clean_str(p.right),
                        "explanationVi": _clean_str(p.explanationVi),
                    }
                    for i, p in enumerate(ex.matchingPairsPayload.pairs, start=1)
                ]
            }
        elif ex_type in INLINE_CHOICE_TYPES and ex.inlineChoicePayload:
            payload_out = {
                "items": [
                    {
                        "id": f"{ex_id}_i{i:02d}",
                        "beforeBlank": _clean_str(it.beforeBlank),
                        "options": [_clean_str(o) for o in it.options],
                        "correctOption": _clean_str(it.correctOption),
                        "afterBlank": _clean_str(it.afterBlank),
                        "explanationVi": _clean_str(it.explanationVi),
                    }
                    for i, it in enumerate(ex.inlineChoicePayload.items, start=1)
                ]
            }
        elif ex_type in FILL_LIKE_TYPES and ex.fillInBlankPayload:
            items_out = []
            for i, it in enumerate(ex.fillInBlankPayload.items, start=1):
                item_obj: dict[str, Any] = {
                    "id": f"{ex_id}_i{i:02d}",
                    "template": _clean_str(it.template),
                    "blanks": [
                        {"accepted": _expand_elision_variants(b.accepted)}
                        for b in it.blanks
                    ],
                    "explanationVi": _clean_str(it.explanationVi),
                }
                if it.audioTranscriptFr:
                    item_obj["audioTranscriptFr"] = _clean_str(it.audioTranscriptFr)
                if it.visualCue:
                    item_obj["visualCue"] = _clean_str(it.visualCue)
                if it.visualCaptionVi:
                    item_obj["visualCaptionVi"] = _clean_str(it.visualCaptionVi)
                items_out.append(item_obj)
            payload_out = {"items": items_out}
        elif ex_type == "word_order" and ex.wordOrderPayload:
            items_out = []
            for i, it in enumerate(ex.wordOrderPayload.items, start=1):
                item_obj = {
                    "id": f"{ex_id}_i{i:02d}",
                    "tokens": [_clean_str(t) for t in it.tokens],
                    "acceptedSentences": [_clean_str(s) for s in it.acceptedSentences],
                    "explanationVi": _clean_str(it.explanationVi),
                }
                if it.audioTranscriptFr:
                    item_obj["audioTranscriptFr"] = _clean_str(it.audioTranscriptFr)
                items_out.append(item_obj)
            payload_out = {"items": items_out}
        elif ex_type == "crossword_grid" and ex.crosswordGridPayload:
            cw = ex.crosswordGridPayload
            payload_out = {
                "rows": cw.rows,
                "cols": cw.cols,
                "words": [
                    {
                        "id": f"w{i}",
                        "direction": w.direction,
                        "row": w.row,
                        "col": w.col,
                        "answer": _clean_str(w.answer).upper(),
                        "clueVi": _clean_str(w.clueVi),
                    }
                    for i, w in enumerate(cw.words, start=1)
                ],
                "prefilledCells": [
                    {
                        "row": c.row,
                        "col": c.col,
                        "letter": _clean_str(c.letter).upper(),
                    }
                    for c in cw.prefilledCells
                ],
            }
        elif ex_type == "categorize" and ex.categorizePayload:
            cat = ex.categorizePayload
            payload_out = {
                "categories": [
                    {
                        "id": _clean_str(c.id),
                        "titleFr": _clean_str(c.titleFr),
                        "subtitleVi": _clean_str(c.subtitleVi),
                    }
                    for c in cat.categories
                ],
                "items": [
                    {
                        "id": f"{ex_id}_i{i:02d}",
                        "text": _clean_str(it.text),
                        "categoryId": _clean_str(it.categoryId),
                        "explanationVi": _clean_str(it.explanationVi),
                    }
                    for i, it in enumerate(cat.items, start=1)
                ],
            }
        elif ex_type in PLACEHOLDER_TYPES:
            if ex.placeholderPayload:
                payload_out = ex.placeholderPayload.model_dump(exclude_none=True)
            else:
                payload_out = {}

        ex_obj: dict[str, Any] = {
            "id": ex_id,
            "exerciseNumber": ex.exerciseNumber,
            "type": ex_type,
            "instructionFr": _clean_str(ex.instructionFr),
            "instructionVi": _clean_str(ex.instructionVi),
            "sourcePage": ex.sourcePage,
            "grammarTag": _clean_str(ex.grammarTag),
            "difficulty": ex.difficulty,
            "hasAudio": bool(ex.hasAudio),
            "payload": payload_out,
        }
        if ex.points is not None and ex.points >= 1:
            ex_obj["points"] = ex.points
        if ex.cdTrackNumber is not None:
            ex_obj["cdTrackNumber"] = ex.cdTrackNumber
        if ex.example is not None:
            ex_dict = ex.example.model_dump(exclude_none=True)
            if ex_dict:
                ex_obj["example"] = {k: _clean_str(v) for k, v in ex_dict.items()}

        exercises_out.append(ex_obj)

    unit_doc: dict[str, Any] = {
        "schemaVersion": "2.0.0",
        "id": plan.unit_id,
        "unitNumber": plan.unit_number,
        "moduleId": plan.module_id,
        "titleFr": plan.title_fr,
        "titleVi": plan.title_vi,
        "subtitleVi": _clean_str(extracted.subtitleVi),
        "cefrLevel": plan.cefr_level,
        "sourcePages": source_pages,
        "estimatedMinutes": extracted.estimatedMinutes,
        "conceptIds": plan.concept_ids,
        "prerequisiteUnitIds": plan.prerequisite_unit_ids,
        "nextInSpiralUnitIds": plan.next_in_spiral_unit_ids,
        "autoEvaluationIds": plan.auto_evaluation_ids,
        "grammarLesson": {
            "summaryVi": _clean_str(extracted.grammarLesson.summaryVi),
            "tables": tables_out,
            "rules": rules_out,
        },
        "exercises": exercises_out,
    }
    return unit_doc
