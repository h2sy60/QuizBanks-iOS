#!/bin/bash
# Verify the built app bundle: identity, version (printed, not pinned),
# and the three bundled question banks. Called from CI so future changes
# to these checks only need a normal code push, not a workflow edit.
set -euo pipefail
APP="build/Products/QuizBanks.app"
test -d "$APP" || { echo "app not found at $APP"; find build -name "*.app" -type d; exit 1; }
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")" = "com.h2sy60.quizbanks"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleDisplayName' "$APP/Info.plist")" = "题海拾光"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Info.plist")"
echo "version $VERSION build $BUILD"
test -n "$VERSION"
test -n "$BUILD"
for bank in bank-solid-waste bank-env-chemistry bank-modern-history; do
  test -f "$APP/$bank.json" || { echo "$bank.json missing from app bundle"; exit 1; }
done
python3 - "$APP" << 'PY'
import json, sys
from pathlib import Path
app = Path(sys.argv[1])
expected = {"bank-solid-waste": (409, 4), "bank-env-chemistry": (103, 14),
            "bank-modern-history": (211, 0)}
for name, (count, images) in expected.items():
    bank = json.loads((app / f"{name}.json").read_text(encoding="utf-8"))
    assert len(bank["questions"]) == count, (name, len(bank["questions"]))
    assert len(bank["images"]) == images, (name, len(bank["images"]))
    print(name, count, "questions,", images, "images OK")
PY
