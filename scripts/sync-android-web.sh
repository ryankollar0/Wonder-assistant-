#!/usr/bin/env bash
# Copy Android 2.13 WebView assets into the iOS app bundle so the UI matches.
# Excludes Android-only binaries (shell.apk, wake-word ONNX, keys).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:-/workspace/phonepilot/assets}"
DEST="$ROOT/WonderAssistant/WebApp"
BRIDGE="$ROOT/scripts/ios-bridge.js"

if [[ ! -f "$SRC/index.html" || ! -f "$SRC/app.js" ]]; then
  echo "sync-android-web: Android assets not found in $SRC" >&2
  exit 1
fi
if [[ ! -f "$BRIDGE" ]]; then
  echo "sync-android-web: missing $BRIDGE" >&2
  exit 1
fi

rm -rf "$DEST"
mkdir -p "$DEST"

# Copy everything except Android-only / secret-looking files.
python3 - "$SRC" "$DEST" << 'PY'
import os, shutil, sys
from pathlib import Path
src, dest = Path(sys.argv[1]), Path(sys.argv[2])
skip_names = {"shell.apk", ".DS_Store"}
skip_suffix = {".apk", ".jks", ".keystore", ".p12", ".pem"}
skip_dirs = {"kws", "appshell", "keys", "secrets"}
for p in src.rglob("*"):
    if not p.is_file():
        continue
    rel = p.relative_to(src)
    if any(part in skip_dirs for part in rel.parts):
        continue
    if p.name in skip_names or p.suffix.lower() in skip_suffix:
        continue
    out = dest / rel
    out.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(p, out)
    print("copied", rel)
PY

cp "$BRIDGE" "$DEST/ios-bridge.js"

python3 - "$DEST/index.html" << 'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
t = p.read_text(encoding="utf-8")
tag = '<script src="ios-bridge.js"></script>\n'
if "ios-bridge.js" not in t:
    # Must run before vaultls.js (PPVault) and mock.js (PilotNative).
    needle = '<script src="vaultls.js"></script>'
    if needle in t:
        t = t.replace(needle, tag + needle, 1)
    else:
        t = t.replace("</head>", tag + "</head>", 1)
    p.write_text(t, encoding="utf-8")
    print("patched index.html with ios-bridge.js")
else:
    print("index.html already includes ios-bridge.js")
PY

# Stamp a small iOS version sidecar (does not change Android files in phonepilot)
python3 - "$DEST" << 'PY'
import json
from pathlib import Path
p = Path(__sys_argv[1]) if False else Path(__import__('sys').argv[1])
(p / "ios-version.json").write_text(json.dumps({
    "name": "Wonder Assistant",
    "platform": "ios-native",
    "version": "1.1",
    "versionCode": 2,
    "androidParity": "2.13",
    "androidVersionCode": 24,
    "notes": "1.1: same WebView UI as Android 2.13, with iOS native bridges and honest substitutions for things Apple forbids."
}, indent=2) + "\n")
print("wrote ios-version.json")
PY

echo "Android web assets synced to $DEST"
find "$DEST" -type f | wc -l
