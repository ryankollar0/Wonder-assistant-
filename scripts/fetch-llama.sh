#!/usr/bin/env bash
# Download the official llama.cpp Apple xcframework and drop its dSYMs.
# The device slice is linked from project.yml. No API key is involved.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TAG="${LLAMA_TAG:-b12900}"
DEST="$ROOT/Vendor/llama.xcframework"
if [[ -f "$DEST/Info.plist" && -d "$DEST/ios-arm64/llama.framework" ]]; then
  echo "llama.xcframework already present ($TAG)"
  exit 0
fi
mkdir -p "$ROOT/Vendor"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
URL="https://github.com/ggml-org/llama.cpp/releases/download/${TAG}/llama-${TAG}-xcframework.zip"
echo "Fetching $URL"
curl -fL --retry 3 --retry-delay 2 -o "$TMP/llama.zip" "$URL"
unzip -q "$TMP/llama.zip" -d "$TMP/out"
SRC="$(find "$TMP/out" -name llama.xcframework -type d | head -n 1)"
if [[ -z "$SRC" ]]; then
  echo "llama.xcframework was not in the archive" >&2
  exit 1
fi
rm -rf "$SRC"/*/dSYMs
rm -rf "$DEST"
mv "$SRC" "$DEST"
# Xcode rejects an xcframework whose Info.plist still names deleted dSYMs.
PLIST="$DEST/Info.plist"
for i in 0 1 2 3 4; do
  /usr/libexec/PlistBuddy -c "Delete :AvailableLibraries:${i}:DebugSymbolsPath" "$PLIST" 2>/dev/null || true
done
echo "Installed $DEST"
