#!/usr/bin/env python3
"""Offline unit & integration tests for the Grammaire Active digitization pipeline."""

from __future__ import annotations

import copy
import json
import sys
import unittest
from pathlib import Path

PIPELINE_DIR = Path(__file__).resolve().parent
SCRIPTS_DIR = PIPELINE_DIR.parent
for _d in (PIPELINE_DIR, SCRIPTS_DIR):
    if str(_d) not in sys.path:
        sys.path.insert(0, str(_d))

from book_utils import (  # noqa: E402
    REPO_ROOT,
    answer_key_for_unit,
    compute_unit_plans,
    load_answer_key,
    load_cd_transcripts,
    load_json,
    summarize_verification_report,
    validate_unit_dict,
    verify_cd_transcripts_timings,
    verify_unit_against_answer_key,
)
from verify_unit import preserve_audio_metadata, preserve_transcript_audio_metadata  # noqa: E402


class PipelineTests(unittest.TestCase):
    def test_a1_unit_page_coverage_is_exact(self) -> None:
        plans = compute_unit_plans("a1")
        self.assertEqual(len(plans), 34)
        self.assertEqual(plans[0].unit_id, "a1_u01")
        self.assertEqual(plans[0].book_pages, [3, 4])
        self.assertEqual(plans[1].book_pages, [5, 6])
        self.assertEqual(plans[2].book_pages, [7, 8, 9])
        self.assertEqual(plans[7].book_pages, [19, 20, 21, 22])
        self.assertEqual(plans[-1].unit_id, "a1_u34")
        self.assertEqual(plans[-1].book_pages, [80, 81])

        all_pages: list[int] = []
        for p in plans:
            all_pages.extend(p.book_pages)
        self.assertEqual(all_pages, list(range(3, 82)))

    def test_all_existing_a1_units_pass_python_validator(self) -> None:
        units_dir = REPO_ROOT / "data" / "levels" / "a1" / "units"
        unit_files = sorted(units_dir.glob("a1_u*.json"))
        self.assertGreaterEqual(len(unit_files), 13)
        for path in unit_files:
            uid = path.stem
            doc = load_json(path)
            issues = validate_unit_dict(doc, expected_id=uid)
            self.assertEqual(issues, [], f"{uid} failed validation: {issues}")

    def test_verification_report_summary_and_audio_preservation(self) -> None:
        clean = {"unitId": "a1_u07", "verdict": "pass", "findings": [{"severity": "minor"}]}
        self.assertEqual(summarize_verification_report(clean), (False, 0, 0, 1))

        blocking = {
            "unitId": "a1_u07",
            "verdict": "needs_fix",
            "findings": [{"severity": "critical"}, {"severity": "major"}, {"severity": "minor"}],
        }
        self.assertEqual(summarize_verification_report(blocking), (True, 1, 1, 1))

        orig = {
            "exercises": [
                {
                    "exerciseNumber": 3,
                    "hasAudio": True,
                    "cdTrackNumber": 8,
                    "audioFile": "a1_cd_08.mp3",
                    "payload": {
                        "items": [
                            {"id": "i1", "audioStartSec": 8.84, "audioEndSec": 9.8, "audioTranscriptFr": "Grand"}
                        ]
                    },
                }
            ]
        }
        repaired = {
            "exercises": [
                {
                    "exerciseNumber": 3,
                    "hasAudio": True,
                    "payload": {"items": [{"id": "i1"}]},
                }
            ]
        }
        merged = preserve_audio_metadata(orig, repaired)
        ex = merged["exercises"][0]
        self.assertEqual(ex["audioFile"], "a1_cd_08.mp3")
        self.assertEqual(ex["cdTrackNumber"], 8)
        self.assertEqual(ex["payload"]["items"][0]["audioStartSec"], 8.84)
        self.assertEqual(ex["payload"]["items"][0]["audioEndSec"], 9.8)

    def test_validator_catches_broken_payload_invariants(self) -> None:
        u1 = load_json(REPO_ROOT / "data" / "levels" / "a1" / "units" / "a1_u01.json")

        # 1. Mismatched ___ blank count
        broken_blank = copy.deepcopy(u1)
        broken_blank["exercises"][2]["payload"]["items"][0]["template"] = "Je ___ ___ anglais."
        issues = validate_unit_dict(broken_blank, expected_id="a1_u01")
        self.assertTrue(any("___" in i for i in issues), issues)

        # 2. Inline choice correctOption not in options
        broken_choice = copy.deepcopy(u1)
        broken_choice["exercises"][1]["payload"]["items"][0]["correctOption"] = "sont"
        issues = validate_unit_dict(broken_choice, expected_id="a1_u01")
        self.assertTrue(any("correctOption" in i for i in issues), issues)

        # 3. Conflicting crossword intersection
        broken_cw = copy.deepcopy(u1)
        broken_cw["exercises"][6]["payload"]["words"][0]["answer"] = "XXXXXX"
        issues = validate_unit_dict(broken_cw, expected_id="a1_u01")
        self.assertTrue(any("intersection conflict" in i for i in issues), issues)

        # 4. Categorize unknown categoryId
        u2 = load_json(REPO_ROOT / "data" / "levels" / "a1" / "units" / "a1_u02.json")
        broken_cat = copy.deepcopy(u2)
        broken_cat["exercises"][5]["payload"]["items"][0]["categoryId"] = "cat_Z"
        issues = validate_unit_dict(broken_cat, expected_id="a1_u02")
        self.assertTrue(any("categoryId" in i for i in issues), issues)

    def test_transcript_audio_metadata_preservation(self) -> None:
        orig = {
            "schemaVersion": "1.0.0",
            "levelId": "a1",
            "ipaAudio": {"trackNumber": 43, "audioFile": "a1_cd_43.mp3"},
            "tracks": [
                {
                    "unitNumber": 1,
                    "exerciseNumber": 6,
                    "sourcePage": 92,
                    "trackNumber": 1,
                    "sourceFile": "01 Traccia 1.mp3",
                    "audioFile": "a1_cd_01.mp3",
                    "durationSec": 32.6,
                    "items": ["Ils sont grands et fort."],
                    "itemTimings": [
                        {"itemIndex": 1, "textFr": "Ils sont grands et fort.", "startSec": 7.74, "endSec": 9.6}
                    ],
                }
            ],
        }
        repaired_tracks = [
            {
                "unitNumber": 1,
                "exerciseNumber": 6,
                "sourcePage": 92,
                "items": ["Ils sont grands et forts."],
            }
        ]
        merged = preserve_transcript_audio_metadata(orig, repaired_tracks)
        self.assertEqual(merged["ipaAudio"]["audioFile"], "a1_cd_43.mp3")
        t = merged["tracks"][0]
        self.assertEqual(t["audioFile"], "a1_cd_01.mp3")
        self.assertEqual(t["durationSec"], 32.6)
        self.assertEqual(t["itemTimings"][0]["startSec"], 7.74)
        self.assertEqual(t["itemTimings"][0]["textFr"], "Ils sont grands et forts.")

    def test_all_four_answer_keys_loaded_and_deterministic_checker(self) -> None:
        expected_counts = {"a1": 34, "a2": 31, "b1": 38, "b2": 36}
        for lvl, expected_u in expected_counts.items():
            ak = load_answer_key(lvl)
            self.assertIsNotNone(ak, f"Missing answer_key.json for {lvl}")
            self.assertEqual(ak["unitCount"], expected_u, f"{lvl} unit count mismatch")
            self.assertGreater(ak["totalExercises"], 150)

        # Deterministic Answer Key checker catches a deliberately wrong inline_choice answer
        u1 = load_json(REPO_ROOT / "data" / "levels" / "a1" / "units" / "a1_u01.json")
        ak_u1 = answer_key_for_unit(load_answer_key("a1"), 1)
        self.assertIsNotNone(ak_u1)
        clean_findings = verify_unit_against_answer_key(u1, ak_u1)
        self.assertEqual([f for f in clean_findings if f["severity"] == "critical"], [])

        broken = copy.deepcopy(u1)
        broken["exercises"][1]["payload"]["items"][0]["correctOption"] = "suis"  # should be 'est'
        bad_findings = verify_unit_against_answer_key(broken, ak_u1)
        self.assertTrue(any(f["severity"] == "critical" and f["axis"] == "answer_key_mismatch" for f in bad_findings))

    def test_a1_cd_transcript_timings_are_valid(self) -> None:
        cd = load_cd_transcripts("a1")
        self.assertIsNotNone(cd)
        issues = verify_cd_transcripts_timings(cd)
        self.assertEqual(issues, [], f"CD timing issues: {issues}")


if __name__ == "__main__":
    unittest.main()
