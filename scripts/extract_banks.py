#!/usr/bin/env python3
"""Extract the three HTML quiz systems into normalized bank JSON.

Usage:
    python3 scripts/extract_banks.py [--input-dir DIR] [--output-dir DIR]

Defaults: input ~/workspace/user/files (409.html / 103.html / 211.html),
output QuizBanks/Resources/. Images stay as data:image base64 strings
inside the JSON so the repository contains text files only.
"""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

TYPE_MAP = {"mcq": "single", "single": "single", "multi": "multi",
            "tf": "tf", "fill": "fill", "term": "term", "short": "short"}

BANKS = [
    {
        "file": "409.html", "id": "solid-waste",
        "title": "固体废弃物资源化工程", "subtitle": "409 题 · 10 章",
        "out": "bank-solid-waste.json",
        "examPlans": [{
            "id": "mock", "title": "全真模拟", "minutes": 90, "totalScore": 100,
            "sections": [
                {"id": "single", "label": "选择题", "type": "single", "count": 20, "pointsEach": 1.5},
                {"id": "fill", "label": "填空题", "type": "fill", "count": 10, "pointsEach": 2},
                {"id": "tf", "label": "判断题", "type": "tf", "count": 15, "pointsEach": 1},
                {"id": "short", "label": "简答题", "type": "short", "count": 5, "pointsEach": 7},
            ],
        }],
    },
    {
        "file": "103.html", "id": "env-chemistry",
        "title": "环境化学", "subtitle": "103 题 · 5 专题",
        "out": "bank-env-chemistry.json",
        "examPlans": [{
            "id": "mock", "title": "全真模拟", "minutes": 90, "totalScore": 100,
            "sections": [
                {"id": "single", "label": "选择题", "type": "single", "count": 15, "pointsEach": 2},
                # 15 blanks total, 1 point per blank (HTML pickFillExactBlanks)
                {"id": "fill", "label": "填空题", "type": "fill", "count": 0,
                 "pointsEach": 1, "fillBlankTarget": 15, "pointsPerBlank": True},
                {"id": "tf", "label": "判断题", "type": "tf", "count": 10, "pointsEach": 1},
                {"id": "term", "label": "名词解释", "type": "term", "count": 5, "pointsEach": 3},
                {"id": "short", "label": "简答题", "type": "short", "count": 4, "pointsEach": 5},
                # Essay: one long-answer short question (answer >= 260 chars in HTML)
                {"id": "essay", "label": "论述题", "type": "short", "count": 1,
                 "pointsEach": 10, "preferLongAnswer": True},
            ],
        }],
    },
    {
        "file": "211.html", "id": "modern-history",
        "title": "中国近现代史纲要", "subtitle": "211 题 · 4 个历史时期 · 时间轴",
        "out": "bank-modern-history.json",
        "examPlans": [
            {
                "id": "mock", "title": "80 题全真模拟", "minutes": 60, "totalScore": 100,
                "sections": [
                    {"id": "single", "label": "单选题", "type": "single", "count": 40, "pointsEach": 1},
                    {"id": "multi", "label": "多选题", "type": "multi", "count": 20, "pointsEach": 2},
                    {"id": "tf", "label": "判断题", "type": "tf", "count": 20, "pointsEach": 1},
                ],
            },
            {
                "id": "quick", "title": "极速 20 题小测", "minutes": 15, "totalScore": 100,
                "sections": [
                    {"id": "single", "label": "单选题", "type": "single", "count": 10, "pointsEach": 4},
                    {"id": "multi", "label": "多选题", "type": "multi", "count": 5, "pointsEach": 8},
                    {"id": "tf", "label": "判断题", "type": "tf", "count": 5, "pointsEach": 4},
                ],
            },
        ],
    },
]


def extract_literal(html: str, var: str):
    """Return the parsed JSON value of `const VAR = [...]` / `{...}`."""
    m = re.search(r"(?:const|let|var)\s+" + var + r"\s*=\s*", html)
    if not m:
        return None
    i = m.end()
    while html[i] in " \n\t":
        i += 1
    start, depth, in_str, esc = i, 0, False, False
    for j in range(i, len(html)):
        c = html[j]
        if in_str:
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
        else:
            if c == '"':
                in_str = True
            elif c in "[{":
                depth += 1
            elif c in "]}":
                depth -= 1
                if depth == 0:
                    return json.loads(html[start:j + 1])
    raise ValueError(f"unterminated literal {var}")


def normalize_question(q: dict) -> dict:
    qtype = TYPE_MAP[q["type"]]
    answer = q.get("answer")
    out = {
        "id": q["id"],
        "origNum": q.get("orig_num"),
        "type": qtype,
        "topic": q.get("topic") or q.get("era") or "未分类",
        "question": q["question"],
        "options": q.get("options") or [],
        "answerKeys": [],
        "answerBool": None,
        "answerText": None,
        "fillAnswers": q.get("answers") or [],
        "explanation": q.get("explanation") or None,
        "keypoints": q.get("keypoints") or [],
        "questionImages": q.get("q_imgs") or [],
        "answerImages": q.get("ans_imgs") or [],
        "explanationImages": q.get("exp_imgs") or [],
    }
    if qtype == "single":
        out["answerKeys"] = [answer]
    elif qtype == "multi":
        out["answerKeys"] = list(answer)
    elif qtype == "tf":
        out["answerBool"] = bool(answer)
    elif qtype in ("term", "short"):
        out["answerText"] = answer
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--input-dir", default=str(Path.home() / "workspace/user/files"))
    ap.add_argument("--output-dir", default=str(ROOT / "QuizBanks/Resources"))
    args = ap.parse_args()
    in_dir, out_dir = Path(args.input_dir), Path(args.output_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    for spec in BANKS:
        html = (in_dir / spec["file"]).read_text(encoding="utf-8")
        questions = [normalize_question(q) for q in extract_literal(html, "QUESTIONS")]
        topics = extract_literal(html, "TOPICS") or extract_literal(html, "ERAS") or []
        if not topics:
            topics = list(dict.fromkeys(q["topic"] for q in questions))
        bank = {
            "schemaVersion": 1,
            "id": spec["id"],
            "title": spec["title"],
            "subtitle": spec["subtitle"],
            "topics": topics,
            "examPlans": spec["examPlans"],
            "timeline": extract_literal(html, "TIMELINE") or [],
            "images": extract_literal(html, "IMAGES") or {},
            "questions": questions,
        }
        path = out_dir / spec["out"]
        path.write_text(json.dumps(bank, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"{spec['id']}: {len(questions)} questions, "
              f"{len(bank['images'])} images, {len(bank['timeline'])} timeline -> {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
