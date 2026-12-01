#!/usr/bin/env bash
# Zip the native iOS project for hand-off. Never includes keys, keystores, node_modules, or build products.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$ROOT/publish"
OUT="$OUT_DIR/wonder-ios-native-1.1-src.zip"
python3 - "$ROOT" "$OUT" << 'PY'
import fnmatch, hashlib, sys, zipfile
from pathlib import Path

root = Path(sys.argv[1]).resolve()
out = Path(sys.argv[2]).resolve()
out.parent.mkdir(parents=True, exist_ok=True)
if out.exists():
    out.unlink()

exclude_dirs = {
    ".git", "publish", "node_modules", "test-results", "playwright-report",
    "build", "Payload", "DerivedData", "shots", "keys", "secrets",
    "WonderAssistant.xcodeproj", "WonderAssistant.xcworkspace",
    ".lint-venv", ".venv", "xcuserdata",
}
exclude_globs = [
    ".env", ".env.*", "*.ipa", "*.jks", "*.keystore", "*.p12", "*.pfx",
    "*.mobileprovision", "*.pem", "*.key", ".DS_Store", "*.xcarchive",
    "*.xcuserstate",
]

def skipped(path: Path) -> bool:
    rel_parts = path.relative_to(root).parts
    if any(part in exclude_dirs for part in rel_parts):
        return True
    name = path.name
    rel = str(path.relative_to(root))
    for pat in exclude_globs:
        if fnmatch.fnmatch(name, pat) or fnmatch.fnmatch(rel, pat):
            return True
    return False

# Refuse if a keystore somehow sits in the kept tree.
dangerous = []
kept = []
for p in root.rglob("*"):
    if not p.is_file() or skipped(p):
        continue
    low = p.name.lower()
    if low.endswith((".jks", ".keystore", ".p12", ".pfx", ".mobileprovision", ".pem")):
        dangerous.append(p)
        continue
    kept.append(p)

if dangerous:
    print("package.sh: refusing to zip a keystore or provisioning profile", file=sys.stderr)
    for p in dangerous:
        print(" ", p, file=sys.stderr)
    sys.exit(1)

with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for p in sorted(kept):
        arc = Path("wonder-ios-native") / p.relative_to(root)
        zf.write(p, arcname=str(arc))

digest = hashlib.sha256(out.read_bytes()).hexdigest()
(out.parent / "wonder-ios-native-1.1-src.zip.sha256").write_text(f"{digest}  wonder-ios-native-1.1-src.zip\n")
print(f"{digest}  wonder-ios-native-1.1-src.zip")
print(f"size: {out.stat().st_size} bytes")
print(f"files: {len(kept)}")
PY
ls -lh "$OUT"
echo "---- zip listing (first 80) ----"
python3 - "$OUT" << 'PY'
import zipfile, sys
from collections import Counter
z = zipfile.ZipFile(sys.argv[1])
names = z.namelist()
for n in names[:80]:
    print(n)
if len(names) > 80:
    print(f"... and {len(names)-80} more")
print("total entries:", len(names))
# sanity
bad = [n for n in names if n.endswith(('.jks','.keystore','.p12','.ipa','.pem')) or 'node_modules/' in n]
print("forbidden entries:", bad or "none")
PY
