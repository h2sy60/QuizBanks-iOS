#!/usr/bin/env python3
"""Validate bundled bank JSON against the Swift Codable model contract.

Checks counts/type distribution/image counts for the three built-in banks,
answer validity per type, image references, keypoints, exam-plan totals,
and that every field has the JSON type Models.swift decodes.
"""
import base64
import json
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "QuizBanks/Resources"

EXPECTED = {
    "bank-solid-waste.json": {
        "count": 409, "images": 4, "timeline": 0,
        "types": {"single": 155, "fill": 54, "tf": 143, "short": 57}},
    "bank-env-chemistry.json": {
        "count": 103, "images": 14, "timeline": 0,
        "types": {"single": 25, "fill": 21, "tf": 10, "term": 28, "short": 19}},
    "bank-modern-history.json": {
        "count": 211, "images": 0, "timeline": 40,
        "types": {"single": 107, "multi": 36, "tf": 68}},
}
TYPES = {"single", "multi", "tf", "fill", "term", "short"}
errors: list[str] = []


def check(cond: bool, msg: str) -> None:
    if not cond:
        errors.append(msg)


def plan_total(plan: dict) -> float:
    total = 0.0
    for s in plan["sections"]:
        if s.get("pointsPerBlank"):
            total += s["fillBlankTarget"] * s["pointsEach"]
        else:
            total += s["count"] * s["pointsEach"]
    return total


for filename, exp in EXPECTED.items():
    path = RES / filename
    check(path.exists(), f"{filename} missing")
    if not path.exists():
        continue
    bank = json.loads(path.read_text(encoding="utf-8"))
    qs = bank["questions"]
    dist = dict(Counter(q["type"] for q in qs))
    print(f"{bank['id']}: {len(qs)} questions {dist}, "
          f"{len(bank['images'])} images, {len(bank['timeline'])} timeline, "
          f"{len(bank['topics'])} topics")
    check(len(qs) == exp["count"], f"{filename} count {len(qs)} != {exp['count']}")
    check(dist == exp["types"], f"{filename} types {dist} != {exp['types']}")
    check(len(bank["images"]) == exp["images"], f"{filename} images")
    check(len(bank["timeline"]) == exp["timeline"], f"{filename} timeline")
    check(len({q["id"] for q in qs}) == len(qs), f"{filename} duplicate ids")
    check(bank["schemaVersion"] == 1 and isinstance(bank["id"], str), f"{filename} header")

    for name, uri in bank["images"].items():
        check(isinstance(uri, str) and uri.startswith("data:image/"),
              f"{filename} image {name} not data URI")
        try:
            base64.b64decode(uri.split(",", 1)[1], validate=True)
        except Exception:
            errors.append(f"{filename} image {name} bad base64")

    for q in qs:
        tag = f"{filename} q{q['id']}"
        check(q["type"] in TYPES, f"{tag} type")
        check(isinstance(q["question"], str) and q["question"], f"{tag} question")
        check(q["topic"] in bank["topics"], f"{tag} topic {q['topic']!r} not in topics")
        keys = [o["key"] for o in q["options"]]
        if q["type"] in ("single", "multi"):
            check(len(keys) >= 2, f"{tag} options")
            check(bool(q["answerKeys"]) and all(k in keys for k in q["answerKeys"]),
                  f"{tag} answerKeys {q['answerKeys']} vs {keys}")
            if q["type"] == "single":
                check(len(q["answerKeys"]) == 1, f"{tag} single answer count")
        if q["type"] == "tf":
            check(isinstance(q["answerBool"], bool), f"{tag} answerBool")
        if q["type"] == "fill":
            check(bool(q["fillAnswers"]) and all(isinstance(a, str) and a for a in q["fillAnswers"]),
                  f"{tag} fillAnswers")
        if q["type"] in ("term", "short"):
            check(isinstance(q["answerText"], str) and bool(q["answerText"]), f"{tag} answerText")
            check(bool(q["keypoints"]), f"{tag} keypoints empty")
            for kp in q["keypoints"]:
                check(isinstance(kp["label"], str) and bool(kp["match"]), f"{tag} keypoint shape")
        for field in ("questionImages", "answerImages", "explanationImages"):
            for ref in q[field]:
                check(ref in bank["images"], f"{tag} {field} ref {ref} missing")

    for plan in bank["examPlans"]:
        total = plan_total(plan)
        print(f"  plan {plan['id']}: {plan['minutes']} min, total {total:g}/{plan['totalScore']}")
        check(abs(total - plan["totalScore"]) < 1e-9, f"{filename} plan {plan['id']} total {total}")
        for s in plan["sections"]:
            pool = [q for q in qs if q["type"] == s["type"]]
            if s.get("fillBlankTarget"):
                blanks = sum(len(q["fillAnswers"]) for q in pool)
                check(blanks >= s["fillBlankTarget"], f"{filename} fill pool blanks")
            else:
                check(len(pool) >= s["count"], f"{filename} section {s['id']} pool {len(pool)}")

    qids = {q["id"] for q in qs}
    for node in bank["timeline"]:
        check(node["qId"] in qids, f"{filename} timeline qId {node['qId']}")

if errors:
    print("\nFAILED:")
    for e in errors:
        print(" -", e)
    sys.exit(1)
print("\nAll bank data valid.")
