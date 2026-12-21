-- Grammaire Active (A1–B2) — Multi-Level Normalized Database Schema v2.0
-- Supports seamless expansion across CEFR A1, A2, B1, and B2 + Spiral Grammar Concept Graph.

PRAGMA foreign_keys = ON;

-- ============================================================================
-- 1. MULTI-LEVEL CEFR & SPIRAL CONCEPT GRAPH
-- ============================================================================

CREATE TABLE cefr_levels (
    id              TEXT PRIMARY KEY CHECK (id IN ('a1', 'a2', 'b1', 'b2')),
    code            TEXT NOT NULL UNIQUE CHECK (code IN ('A1', 'A2', 'B1', 'B2')),
    order_index     INTEGER NOT NULL UNIQUE,
    book_title      TEXT NOT NULL,
    subtitle_vi     TEXT NOT NULL,
    accent_hex      TEXT NOT NULL,
    total_units     INTEGER NOT NULL DEFAULT 0,
    is_installed    INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE grammar_concepts (
    id              TEXT PRIMARY KEY,          -- e.g. 'concept_articles', 'concept_tenses'
    order_index     INTEGER NOT NULL UNIQUE,
    title_fr        TEXT NOT NULL,
    title_vi        TEXT NOT NULL,
    icon_symbol     TEXT NOT NULL,             -- SF Symbol name
    description_vi  TEXT NOT NULL
);

CREATE TABLE modules (
    id              TEXT PRIMARY KEY,          -- e.g. 'a1_m01', 'a2_m01'
    level_id        TEXT NOT NULL REFERENCES cefr_levels(id) ON DELETE CASCADE,
    order_index     INTEGER NOT NULL,
    title_fr        TEXT NOT NULL,
    title_vi        TEXT NOT NULL,
    description_vi  TEXT NOT NULL,
    accent_hex      TEXT NOT NULL,
    UNIQUE (level_id, order_index)
);

CREATE TABLE units (
    id                  TEXT PRIMARY KEY,      -- e.g. 'a1_u01', 'a2_u04', 'b1_u10'
    level_id            TEXT NOT NULL REFERENCES cefr_levels(id) ON DELETE CASCADE,
    module_id           TEXT NOT NULL REFERENCES modules(id) ON DELETE CASCADE,
    unit_number         INTEGER NOT NULL,
    title_fr            TEXT NOT NULL,
    title_vi            TEXT NOT NULL,
    subtitle_vi         TEXT,
    source_pages_json   TEXT NOT NULL,
    estimated_minutes   INTEGER NOT NULL DEFAULT 10,
    is_available        INTEGER NOT NULL DEFAULT 0,
    lesson_json         TEXT,
    UNIQUE (level_id, unit_number)
);

-- Many-to-many link between units and cross-level grammar concepts
CREATE TABLE unit_concepts (
    unit_id         TEXT NOT NULL REFERENCES units(id) ON DELETE CASCADE,
    concept_id      TEXT NOT NULL REFERENCES grammar_concepts(id) ON DELETE CASCADE,
    PRIMARY KEY (unit_id, concept_id)
);

-- Directed prerequisite / spiral progression graph (e.g. a1_u02 -> a2_u02 -> b1_u03)
CREATE TABLE unit_prerequisites (
    unit_id                 TEXT NOT NULL REFERENCES units(id) ON DELETE CASCADE,
    prerequisite_unit_id    TEXT NOT NULL REFERENCES units(id) ON DELETE CASCADE,
    PRIMARY KEY (unit_id, prerequisite_unit_id)
);

CREATE TABLE exercises (
    id                  TEXT PRIMARY KEY,      -- e.g. 'a1_u01_ex02'
    unit_id             TEXT NOT NULL REFERENCES units(id) ON DELETE CASCADE,
    exercise_number     INTEGER NOT NULL,
    exercise_type       TEXT NOT NULL CHECK (exercise_type IN (
                            'matching_pairs',
                            'inline_choice',
                            'fill_in_blank',
                            'dialogue_fill_blank',
                            'word_order',
                            'crossword_grid',
                            'image_prompt_fill',
                            'listening_fill_blank',
                            'categorize',
                            'sentence_transform',
                            'listening_liaison',
                            'listening_cloze_passage',
                            'error_correction',
                            'connector_cloze',
                            'free_writing'
                        )),
    instruction_fr      TEXT NOT NULL,
    instruction_vi      TEXT NOT NULL,
    grammar_tag         TEXT NOT NULL,
    difficulty          INTEGER NOT NULL DEFAULT 1 CHECK (difficulty BETWEEN 1 AND 4),
    source_page         INTEGER NOT NULL,
    has_audio           INTEGER NOT NULL DEFAULT 0,
    cd_track_number     INTEGER,
    max_points          INTEGER NOT NULL DEFAULT 10,
    example_json        TEXT,
    payload_json        TEXT NOT NULL,
    UNIQUE (unit_id, exercise_number)
);

CREATE TABLE exercise_items (
    id                  TEXT PRIMARY KEY,
    exercise_id         TEXT NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
    item_order          INTEGER NOT NULL,
    prompt_fr           TEXT NOT NULL,
    accepted_answers    TEXT NOT NULL,
    explanation_vi      TEXT NOT NULL,
    audio_transcript_fr TEXT,
    visual_cue          TEXT,
    metadata_json       TEXT,
    UNIQUE (exercise_id, item_order)
);

-- ============================================================================
-- 2. MULTI-LEVEL REFERENCE TOOLBOX & AUTO-ÉVALUATION
-- ============================================================================

CREATE TABLE auto_evaluation_criteria (
    id                  TEXT PRIMARY KEY,      -- e.g. 'a1_ae_01', 'a2_ae_01'
    level_id            TEXT NOT NULL REFERENCES cefr_levels(id) ON DELETE CASCADE,
    order_index         INTEGER NOT NULL,
    statement_fr        TEXT NOT NULL,
    statement_vi        TEXT NOT NULL,
    linked_unit_ids     TEXT NOT NULL,
    UNIQUE (level_id, order_index)
);

CREATE TABLE verb_conjugations (
    infinitive          TEXT PRIMARY KEY,
    verb_group          INTEGER NOT NULL,
    min_level_id        TEXT NOT NULL DEFAULT 'a1' REFERENCES cefr_levels(id),
    meaning_vi          TEXT NOT NULL,
    tenses_json         TEXT NOT NULL,         -- {"present":..., "passe_compose":..., "imparfait":..., "subjonctif":...}
    imperatif_json      TEXT,
    notes_vi            TEXT
);

-- ============================================================================
-- 3. USER PROGRESS & LEVEL-TAGGED SRS (Mirrored in SwiftData)
-- ============================================================================

CREATE TABLE user_unit_progress (
    unit_id             TEXT PRIMARY KEY REFERENCES units(id) ON DELETE CASCADE,
    level_id            TEXT NOT NULL REFERENCES cefr_levels(id) ON DELETE CASCADE,
    theory_completed    INTEGER NOT NULL DEFAULT 0,
    completed_exercises INTEGER NOT NULL DEFAULT 0,
    total_exercises     INTEGER NOT NULL DEFAULT 0,
    best_accuracy       REAL NOT NULL DEFAULT 0.0,
    xp_earned           INTEGER NOT NULL DEFAULT 0,
    last_studied_at     TEXT
);

CREATE TABLE exercise_attempts (
    id                  TEXT PRIMARY KEY,
    level_id            TEXT NOT NULL REFERENCES cefr_levels(id) ON DELETE CASCADE,
    unit_id             TEXT NOT NULL REFERENCES units(id) ON DELETE CASCADE,
    exercise_id         TEXT NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
    item_id             TEXT,
    grammar_tag         TEXT NOT NULL,
    user_answer         TEXT NOT NULL,
    grade_status        TEXT NOT NULL CHECK (grade_status IN ('correct', 'accent_warning', 'incorrect')),
    attempted_at        TEXT NOT NULL
);

CREATE TABLE srs_cards (
    item_id             TEXT PRIMARY KEY,
    level_id            TEXT NOT NULL REFERENCES cefr_levels(id) ON DELETE CASCADE,
    unit_id             TEXT NOT NULL REFERENCES units(id) ON DELETE CASCADE,
    exercise_id         TEXT NOT NULL,
    grammar_tag         TEXT NOT NULL,
    ease_factor         REAL NOT NULL DEFAULT 2.5,
    interval_days       INTEGER NOT NULL DEFAULT 1,
    repetitions         INTEGER NOT NULL DEFAULT 0,
    lapses              INTEGER NOT NULL DEFAULT 0,
    next_review_at      TEXT NOT NULL,
    last_reviewed_at    TEXT
);

CREATE TABLE user_auto_evaluations (
    criterion_id        TEXT PRIMARY KEY REFERENCES auto_evaluation_criteria(id) ON DELETE CASCADE,
    level_id            TEXT NOT NULL REFERENCES cefr_levels(id) ON DELETE CASCADE,
    level_status        TEXT NOT NULL DEFAULT 'pas_encore'
                        CHECK (level_status IN ('pas_encore', 'souvent', 'toujours')),
    updated_at          TEXT NOT NULL
);

CREATE INDEX idx_units_level ON units(level_id, unit_number);
CREATE INDEX idx_unit_concepts_concept ON unit_concepts(concept_id);
CREATE INDEX idx_progress_level_recent ON user_unit_progress(level_id, last_studied_at DESC);
CREATE INDEX idx_srs_level_due ON srs_cards(level_id, next_review_at);
