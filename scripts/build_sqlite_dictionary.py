#!/usr/bin/env python3
"""
Builds data/reference/dictionary_fr_vi.sqlite (Offline Layer 1 Dictionary) by combining:
  1. Kaikki.org Vietnamese Wiktionary extract (vi-extract.jsonl.gz) -> ~45k+ French entries with Vietnamese glosses & IPA
  2. Lexique 3.83 (Lexique383.zip) -> exact gender (m./f.), h-muet detection via phonetics, corpus frequency, and 90k+ inflected forms -> lemma mapping
  3. Curated A1 core dictionary (data/reference/dictionary_a1.json) -> 267 high-priority A1 entries

Output: data/reference/dictionary_fr_vi.sqlite (indexed + FTS5, ~5-15 MB, <3ms lookup on iOS/macOS via native SQLite3)
"""

from __future__ import annotations

import csv
import gzip
import json
import re
import sqlite3
import time
import unicodedata
import zipfile
from collections import defaultdict
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[1]
RAW_DIR = REPO_ROOT / "build" / "dict_raw"
KAIKKI_GZ = RAW_DIR / "vi-extract.jsonl.gz"
LEXIQUE_ZIP = RAW_DIR / "Lexique383.zip"
CURATED_A1_JSON = REPO_ROOT / "data" / "reference" / "dictionary_a1.json"
OUT_SQLITE = REPO_ROOT / "data" / "reference" / "dictionary_fr_vi.sqlite"

VOWEL_START_CHARS = set("aeiouyàâäéèêëîïôöùûüœæ")
# Lexique3 phonetic symbols for French vowels (oral + nasal)
LEXIQUE_VOWEL_PHONS = set("aeiouyE29O@§51°")

POS_MAP = {
    "noun": "nom",
    "verb": "verbe",
    "adj": "adjectif",
    "adv": "adverbe",
    "pron": "pronom",
    "prep": "préposition",
    "conj": "conjonction",
    "det": "déterminant",
    "article": "article",
    "intj": "interjection",
    "num": "numéral",
    "phrase": "expression",
    "proverb": "expression",
    "name": "nom propre",
}

CGRAM_TO_POS = {
    "NOM": "nom",
    "VER": "verbe",
    "AUX": "verbe",
    "ADJ": "adjectif",
    "ADV": "adverbe",
    "PRO": "pronom",
    "PRE": "préposition",
    "CON": "conjonction",
    "ART": "article",
    "ONO": "interjection",
}


def normalize_text(text: str) -> str:
    s = text.replace("’", "'").replace("‘", "'").replace("đ", "d").replace("Đ", "d")
    s = unicodedata.normalize("NFD", s)
    s = "".join(ch for ch in s if unicodedata.category(ch) != "Mn")
    return s.lower().strip()


def infer_article(headword: str, gender: str | None, phon: str | None = None) -> str | None:
    if not gender:
        return None
    hw = headword.strip()
    if not hw or " " in hw:
        return None
    low = hw.lower()
    first = low[0]
    if first in VOWEL_START_CHARS:
        return "l'"
    if first == "h" and phon and phon[0] in LEXIQUE_VOWEL_PHONS:
        return "l'"
    if gender == "f.":
        return "la"
    if gender == "m.":
        return "le"
    return "le/la"


def clean_gloss(g: str) -> str:
    g = re.sub(r"\s+", " ", g).strip()
    g = g.rstrip(".")
    return g


def load_lexique3() -> tuple[dict[str, dict[str, Any]], dict[str, list[tuple[str, str, str]]]]:
    """
    Returns:
      - lemma_meta[lemma_lower] = {gender, phon, freq, pos, forms: set}
      - inflections_by_lemma[lemma_norm] = [(form_display, form_norm, info), ...]
    """
    print("-> Reading Lexique383.zip...")
    lemma_meta: dict[str, dict[str, Any]] = {}
    inflections_by_lemma: dict[str, dict[str, tuple[str, str]]] = defaultdict(dict)

    with zipfile.ZipFile(LEXIQUE_ZIP) as zf:
        tsv_candidates = [n for n in zf.namelist() if n.endswith("Lexique383.tsv") and not n.startswith("__MACOSX")]
        if not tsv_candidates:
            raise FileNotFoundError("Lexique383.tsv not found inside Lexique383.zip")
        with zf.open(tsv_candidates[0]) as raw_f:
            reader = csv.DictReader((line.decode("utf-8", errors="replace") for line in raw_f), delimiter="\t")
            for row in reader:
                ortho = (row.get("ortho") or "").strip()
                lemme = (row.get("lemme") or "").strip()
                if not ortho or not lemme:
                    continue
                cgram = (row.get("cgram") or "").split(":")[0].strip()
                genre = (row.get("genre") or "").strip()
                nombre = (row.get("nombre") or "").strip()
                phon = (row.get("phon") or "").strip()
                infover = (row.get("infover") or "").strip().rstrip(";")
                islem = row.get("islem") == "1"
                try:
                    freq = max(
                        float(row.get("freqlemfilms2") or 0),
                        float(row.get("freqlemlivres") or 0),
                    )
                except ValueError:
                    freq = 0.0

                lem_key = lemme.lower()
                meta = lemma_meta.get(lem_key)
                if meta is None:
                    meta = {
                        "gender": None,
                        "phon": phon if islem else None,
                        "freq": freq,
                        "pos": CGRAM_TO_POS.get(cgram),
                        "sample_forms": [],
                    }
                    lemma_meta[lem_key] = meta
                else:
                    if freq > meta["freq"]:
                        meta["freq"] = freq
                    if islem and phon and not meta["phon"]:
                        meta["phon"] = phon

                if cgram == "NOM" and genre in {"m", "f"}:
                    g_label = f"{genre}."
                    if meta["gender"] is None:
                        meta["gender"] = g_label
                    elif meta["gender"] != g_label and meta["gender"] != "m./f.":
                        meta["gender"] = "m./f."

                # Record inflected form -> lemma mapping
                if ortho.lower() != lemme.lower():
                    f_norm = normalize_text(ortho)
                    l_norm = normalize_text(lemme)
                    if f_norm and l_norm and f_norm != l_norm:
                        info_parts = []
                        if infover:
                            info_parts.append(infover.split(";")[0])
                        else:
                            if genre in {"m", "f"}:
                                info_parts.append(f"{genre}.")
                            if nombre == "p":
                                info_parts.append("pl.")
                        info = " ".join(info_parts)
                        if f_norm not in inflections_by_lemma[l_norm]:
                            inflections_by_lemma[l_norm][f_norm] = (ortho, info)

    compact_infl: dict[str, list[tuple[str, str, str]]] = {
        lem: [(disp, fn, info) for fn, (disp, info) in forms.items()]
        for lem, forms in inflections_by_lemma.items()
    }
    print(f"   Lexique383 loaded: {len(lemma_meta):,} lemmas, {sum(len(v) for v in compact_infl.values()):,} inflections")
    return lemma_meta, compact_infl


def parse_kaikki_fr(lemma_meta: dict[str, dict[str, Any]]) -> list[dict[str, Any]]:
    print("-> Streaming Kaikki vi-extract.jsonl.gz for French entries...")
    # Group multiple senses by (headword_lower, pos) so entries stay clean and concise
    grouped: dict[tuple[str, str], dict[str, Any]] = {}
    raw_fr_seen = 0
    skipped_empty = 0

    with gzip.open(KAIKKI_GZ, "rt", encoding="utf-8") as f:
        for line in f:
            obj = json.loads(line)
            if obj.get("lang_code") != "fr":
                continue
            raw_fr_seen += 1

            word = (obj.get("word") or "").strip()
            if not word or len(word) > 80:
                continue

            raw_pos = (obj.get("pos") or "noun").lower()
            pos = POS_MAP.get(raw_pos, raw_pos)

            # Collect Vietnamese glosses
            glosses: list[str] = []
            example_fr: str | None = None
            example_vi: str | None = None

            for sense in obj.get("senses", []):
                sense_tags = set(sense.get("tags") or [])
                if "form-of" in sense_tags and not sense.get("glosses"):
                    continue
                for g in sense.get("glosses", []):
                    cg = clean_gloss(g)
                    if not cg or cg.lower().startswith("như ") and len(glosses) >= 2:
                        continue
                    if cg not in glosses:
                        glosses.append(cg)
                if example_fr is None:
                    for ex in sense.get("examples", []):
                        txt = (ex.get("text") or "").strip()
                        if txt and len(txt) <= 120:
                            example_fr = txt
                            tr = (ex.get("translation") or "").strip()
                            if tr:
                                example_vi = tr
                            break

            if not glosses:
                skipped_empty += 1
                continue

            # Extract IPA
            ipa: str | None = None
            for snd in obj.get("sounds", []):
                raw_ipa = (snd.get("ipa") or "").strip()
                if raw_ipa:
                    if not (raw_ipa.startswith("/") or raw_ipa.startswith("[")):
                        raw_ipa = f"[{raw_ipa}]"
                    ipa = raw_ipa
                    break

            # Extract gender from Kaikki tags or Lexique383
            tags = set(obj.get("tags") or [])
            gender: str | None = None
            if pos == "nom":
                if "masculine" in tags and "feminine" in tags:
                    gender = "m./f."
                elif "masculine" in tags:
                    gender = "m."
                elif "feminine" in tags:
                    gender = "f."

            lex = lemma_meta.get(word.lower())
            if pos == "nom" and gender is None and lex and lex.get("gender"):
                gender = lex["gender"]

            article = infer_article(word, gender, lex.get("phon") if lex else None) if pos == "nom" else None
            freq = float(lex["freq"]) if lex else 0.0

            # Forms note from Kaikki forms
            forms_list: list[str] = []
            for fm in obj.get("forms", []):
                f_str = (fm.get("form") or "").strip()
                f_tags = set(fm.get("tags") or [])
                if not f_str or f_str.lower() == word.lower():
                    continue
                if "plural" in f_tags and len(forms_list) < 3:
                    forms_list.append(f"pl. {f_str}")
                elif "feminine" in f_tags and len(forms_list) < 3:
                    forms_list.append(f"f. {f_str}")
                elif len(forms_list) < 2 and len(f_str) <= 30:
                    forms_list.append(f_str)
            forms_note = " · ".join(dict.fromkeys(forms_list)) if forms_list else None

            key = (word.lower(), pos)
            existing = grouped.get(key)
            meaning_vi = "; ".join(glosses[:4])
            if len(meaning_vi) > 260:
                meaning_vi = meaning_vi[:257].rstrip(" ;,") + "..."

            if existing is None:
                grouped[key] = {
                    "headword": word,
                    "article": article,
                    "gender": gender,
                    "pos": pos,
                    "ipa": ipa,
                    "meaning_vi": meaning_vi,
                    "forms_note": forms_note,
                    "example_fr": example_fr,
                    "example_vi": example_vi,
                    "source": "wiktionary",
                    "freq": freq,
                    "priority": 0,
                }
            else:
                # Merge additional glosses/IPA/gender if missing
                if not existing["ipa"] and ipa:
                    existing["ipa"] = ipa
                if not existing["gender"] and gender:
                    existing["gender"] = gender
                    existing["article"] = article
                if not existing["example_fr"] and example_fr:
                    existing["example_fr"] = example_fr
                    existing["example_vi"] = example_vi
                if len(existing["meaning_vi"]) < 140 and meaning_vi not in existing["meaning_vi"]:
                    merged = f"{existing['meaning_vi']}; {meaning_vi}"
                    existing["meaning_vi"] = merged[:260]

    print(f"   Kaikki parsed: {raw_fr_seen:,} raw fr rows -> {len(grouped):,} unique (word, pos) entries (skipped {skipped_empty:,} empty-gloss)")
    return list(grouped.values())


def load_curated_a1(lemma_meta: dict[str, dict[str, Any]]) -> list[dict[str, Any]]:
    doc = json.loads(CURATED_A1_JSON.read_text(encoding="utf-8"))
    out: list[dict[str, Any]] = []
    for e in doc.get("entries", []):
        hw = e["headword"]
        lex = lemma_meta.get(hw.lower())
        freq = max(float(lex["freq"]) if lex else 0.0, 50.0)
        out.append(
            {
                "id": e["id"],
                "headword": hw,
                "article": e.get("article"),
                "gender": e.get("gender"),
                "pos": e.get("partOfSpeech", "nom"),
                "ipa": e.get("ipa"),
                "meaning_vi": e["meaningVi"],
                "forms_note": e.get("formsNote"),
                "example_fr": e.get("exampleFr"),
                "example_vi": e.get("exampleVi"),
                "source": "offline",
                "freq": freq,
                "priority": 100,
            }
        )
    print(f"   Curated A1 loaded: {len(out)} high-priority entries")
    return out


def build_sqlite(
    curated: list[dict[str, Any]],
    kaikki: list[dict[str, Any]],
    inflections_by_lemma: dict[str, list[tuple[str, str, str]]],
) -> None:
    if OUT_SQLITE.exists():
        OUT_SQLITE.unlink()
    OUT_SQLITE.parent.mkdir(parents=True, exist_ok=True)

    # Deduplicate: curated A1 takes precedence for identical (headword_norm, pos)
    curated_keys = {(normalize_text(e["headword"]), e["pos"]) for e in curated}
    all_entries: list[dict[str, Any]] = list(curated)

    idx_counter = 1
    for e in kaikki:
        k = (normalize_text(e["headword"]), e["pos"])
        if k in curated_keys:
            continue
        e["id"] = f"wk_{idx_counter:06d}"
        idx_counter += 1
        all_entries.append(e)

    known_lemmas = {normalize_text(e["headword"]) for e in all_entries}

    conn = sqlite3.connect(str(OUT_SQLITE))
    cur = conn.cursor()
    cur.executescript(
        """
        PRAGMA journal_mode = OFF;
        PRAGMA synchronous = OFF;
        PRAGMA page_size = 4096;

        CREATE TABLE entries (
            id TEXT PRIMARY KEY,
            headword TEXT NOT NULL,
            headword_norm TEXT NOT NULL,
            article TEXT,
            gender TEXT,
            pos TEXT NOT NULL,
            ipa TEXT,
            meaning_vi TEXT NOT NULL,
            meaning_vi_norm TEXT NOT NULL,
            forms_note TEXT,
            example_fr TEXT,
            example_vi TEXT,
            source TEXT NOT NULL,
            freq REAL NOT NULL DEFAULT 0.0,
            priority INTEGER NOT NULL DEFAULT 0
        );

        CREATE TABLE inflections (
            form_norm TEXT NOT NULL,
            form_display TEXT NOT NULL,
            lemma_norm TEXT NOT NULL,
            info TEXT
        );

        CREATE VIRTUAL TABLE entries_fts USING fts5(
            headword_norm,
            meaning_vi_norm,
            forms_note,
            content='entries',
            content_rowid='rowid',
            tokenize='unicode61'
        );
        """
    )

    cur.executemany(
        """
        INSERT INTO entries (
            id, headword, headword_norm, article, gender, pos, ipa,
            meaning_vi, meaning_vi_norm, forms_note, example_fr, example_vi,
            source, freq, priority
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """,
        [
            (
                e["id"],
                e["headword"],
                normalize_text(e["headword"]),
                e.get("article"),
                e.get("gender"),
                e["pos"],
                e.get("ipa"),
                e["meaning_vi"],
                normalize_text(e["meaning_vi"]),
                e.get("forms_note"),
                e.get("example_fr"),
                e.get("example_vi"),
                e["source"],
                e["freq"],
                e["priority"],
            )
            for e in all_entries
        ],
    )

    # Insert Lexique383 inflections that point to lemmas actually present in `entries`
    infl_rows: list[tuple[str, str, str, str]] = []
    seen_infl: set[tuple[str, str]] = set()
    for lem_norm in known_lemmas:
        for disp, f_norm, info in inflections_by_lemma.get(lem_norm, []):
            pair = (f_norm, lem_norm)
            if pair in seen_infl:
                continue
            seen_infl.add(pair)
            infl_rows.append((f_norm, disp, lem_norm, info))

    cur.executemany(
        "INSERT INTO inflections (form_norm, form_display, lemma_norm, info) VALUES (?, ?, ?, ?)",
        infl_rows,
    )

    # Populate FTS5 index & B-tree indexes
    cur.executescript(
        """
        INSERT INTO entries_fts(entries_fts) VALUES('rebuild');
        CREATE INDEX idx_entries_hw_norm ON entries(headword_norm);
        CREATE INDEX idx_entries_prio_freq ON entries(priority DESC, freq DESC);
        CREATE INDEX idx_inflections_form ON inflections(form_norm);
        ANALYZE;
        VACUUM;
        """
    )
    conn.commit()
    conn.close()

    size_mb = OUT_SQLITE.stat().st_size / (1024 * 1024)
    print(f"PASS: Built {OUT_SQLITE.relative_to(REPO_ROOT)}")
    print(f"   Total entries:     {len(all_entries):,} ({len(curated)} curated A1 + {len(all_entries) - len(curated):,} Kaikki/Lexique)")
    print(f"   Total inflections: {len(infl_rows):,} (Lexique 3.83 conjugated/plural/feminine -> lemma)")
    print(f"   SQLite file size:  {size_mb:.2f} MB")


def main() -> None:
    t0 = time.time()
    lemma_meta, infl_by_lemma = load_lexique3()
    kaikki_entries = parse_kaikki_fr(lemma_meta)
    curated_entries = load_curated_a1(lemma_meta)
    build_sqlite(curated_entries, kaikki_entries, infl_by_lemma)
    print(f"Done in {time.time() - t0:.1f}s")


if __name__ == "__main__":
    main()
