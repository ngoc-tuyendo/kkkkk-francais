#!/usr/bin/env python3
"""Offline unit & integration tests for the Grammaire Active digitization pipeline."""

from __future__ import annotations

import copy
import json
import sys
import unittest
from pathlib import Path

PIPELINE_DIR = Path(__file__).resolve().parent
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

from book_utils import REPO_ROOT, compute_unit_plans, load_json, validate_unit_dict  # noqa: E402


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

    def test_existing_a1_units_pass_python_validator(self) -> None:
        for uid in ("a1_u01", "a1_u02"):
            path = REPO_ROOT / "data" / "levels" / "a1" / "units" / f"{uid}.json"
            doc = load_json(path)
            issues = validate_unit_dict(doc, expected_id=uid)
            self.assertEqual(issues, [], f"{uid} failed validation: {issues}")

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


if __name__ == "__main__":
    unittest.main()
