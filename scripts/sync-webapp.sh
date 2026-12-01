#!/usr/bin/env bash
# Copy the Wonder Assistant iPhone web app into the native bundle and attach the native bridge.
# Usage: scripts/sync-webapp.sh [source-dir]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:-/workspace/wonder-ios/phonepilot/ios}"
DEST="$ROOT/WonderAssistant/WebApp"
BRIDGE_SRC="$ROOT/scripts/native-bridge.js"

if [[ ! -f "$SRC/index.html" ]]; then
  echo "sync-webapp: no index.html in $SRC" >&2
  exit 1
fi
if [[ ! -f "$BRIDGE_SRC" ]]; then
  echo "sync-webapp: missing $BRIDGE_SRC" >&2
  exit 1
fi

mkdir -p "$DEST"
# Refresh the web layer but keep nothing stale behind.
# rsync if available, else cp.
if command -v rsync >/dev/null 2>&1; then
  rsync -a --delete --exclude 'js/native-bridge.js' "$SRC/" "$DEST/"
else
  find "$DEST" -mindepth 1 -path "$DEST/js/native-bridge.js" -prune -o -exec rm -rf {} + 2>/dev/null || true
  cp -R "$SRC/." "$DEST/"
fi

mkdir -p "$DEST/js"
cp "$BRIDGE_SRC" "$DEST/js/native-bridge.js"

# Insert the bridge as the first script so polyfills exist before voice.js / talk.js / app.js.
python3 - "$DEST/index.html" << 'PY'
import sys
from pathlib import Path
p = Path(sys.argv[1])
t = p.read_text(encoding='utf-8')
tag = '<script src="js/native-bridge.js"></script>\n'
if 'js/native-bridge.js' not in t:
    # After charset so the first script still runs before voice.js / talk.js.
    needle = '<meta charset="utf-8">'
    if needle in t:
        t = t.replace(needle, needle + '\n' + tag.rstrip(), 1)
    elif '<head>' in t:
        t = t.replace('<head>', '<head>\n' + tag.rstrip(), 1)
    else:
        t = tag + t
    p.write_text(t, encoding='utf-8')
    print('patched', p, 'with native-bridge.js')
else:
    print('index.html already includes native-bridge.js')
PY

# Version stamp for the native shell (web layer version stays as shipped).
if [[ -f "$DEST/version.json" ]]; then
  python3 - "$DEST/version.json" << 'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text())
data["nativeShell"] = "1.0"
data["nativeBundleId"] = "com.kollar.wonderassistant"
p.write_text(json.dumps(data, indent=2) + "\n")
print("stamped nativeShell in version.json")
PY
fi

echo "Web app synced to $DEST"
find "$DEST" -type f | sort
