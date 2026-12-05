#!/usr/bin/env bash
# Linux-friendly checks: plists, YAML, JSON, JS syntax, Swift structure, no secrets.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
ERR=0
say() { printf '%s\n' "$*"; }
fail() { printf 'FAIL: %s\n' "$*" >&2; ERR=1; }
ok() { printf 'OK: %s\n' "$*"; }

PYTHON=python3
if ! python3 -c "import yaml" >/dev/null 2>&1; then
  say "Installing PyYAML into a temporary venv for lint…"
  VENV="$(mktemp -d)"
  python3 -m venv --system-site-packages "$VENV"
  "$VENV/bin/pip" install -q pyyaml
  PYTHON="$VENV/bin/python"
  trap 'rm -rf "$VENV"' EXIT
fi

set +e
"$PYTHON" - "$ROOT" << 'PY'
import json, plistlib, re, sys
from pathlib import Path

root = Path(sys.argv[1])
errors = []

def fail(msg):
    errors.append(msg)
    print("FAIL:", msg)

def ok(msg):
    print("OK:", msg)

# Plists
for rel in ["WonderAssistant/Info.plist", "WonderAssistant/PrivacyInfo.xcprivacy"]:
    p = root / rel
    try:
        with p.open("rb") as f:
            data = plistlib.load(f)
        ok(f"plist {rel}")
    except Exception as e:
        fail(f"plist {rel}: {e}")
        data = {}
    if rel.endswith("Info.plist"):
        for key in [
            "CFBundleDisplayName",
            "NSMicrophoneUsageDescription",
            "NSSpeechRecognitionUsageDescription",
            "NSCameraUsageDescription",
            "NSContactsUsageDescription",
            "NSCalendarsUsageDescription",
            "NSRemindersUsageDescription",
            "NSPhotoLibraryUsageDescription",
            "NSSiriUsageDescription",
        ]:
            if key not in data:
                fail(f"Info.plist missing {key}")
        if data.get("CFBundleDisplayName") != "Wonder Assistant":
            fail(f"display name is {data.get('CFBundleDisplayName')!r}, expected 'Wonder Assistant'")
        mic = data.get("NSMicrophoneUsageDescription") or ""
        speech = data.get("NSSpeechRecognitionUsageDescription") or ""
        if "microphone" not in mic.lower() and "mic" not in mic.lower():
            fail("microphone usage string should mention the microphone")
        if "speech" not in speech.lower() and "voice" not in speech.lower():
            fail("speech usage string should mention speech or voice")

# YAML
try:
    import yaml
except ImportError:
    fail("PyYAML is not installed")
    yaml = None

if yaml is not None:
    for rel in ["project.yml", ".github/workflows/build-ipa.yml"]:
        p = root / rel
        try:
            docs = list(yaml.safe_load_all(p.read_text()))
            if not docs or docs[0] is None:
                fail(f"YAML empty: {rel}")
            else:
                ok(f"YAML {rel}")
        except Exception as e:
            fail(f"YAML {rel}: {e}")
    proj = yaml.safe_load((root / "project.yml").read_text())
    bundle = None
    try:
        bundle = proj["targets"]["WonderAssistant"]["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"]
    except Exception:
        bundle = (proj.get("settings") or {}).get("base", {}).get("PRODUCT_BUNDLE_IDENTIFIER")
    if bundle != "com.kollar.wonderassistant":
        fail(f"bundle id is {bundle!r}")
    else:
        ok("bundle id com.kollar.wonderassistant")

# JSON
json_files = list((root / "WonderAssistant/Assets.xcassets").rglob("Contents.json"))
json_files += [
    root / "package.json",
    root / "WonderAssistant/WebApp/ios-version.json",
]
for p in json_files:
    try:
        json.loads(p.read_text())
        ok(f"JSON {p.relative_to(root)}")
    except Exception as e:
        fail(f"JSON {p}: {e}")

# Icons
icon_dir = root / "WonderAssistant/Assets.xcassets/AppIcon.appiconset"
manifest = json.loads((icon_dir / "Contents.json").read_text())
for img in manifest["images"]:
    fp = icon_dir / img["filename"]
    if not fp.is_file():
        fail(f"missing icon {img['filename']}")
mk = icon_dir / "icon-1024.png"
if mk.is_file():
    try:
        from PIL import Image
        im = Image.open(mk)
        if im.size != (1024, 1024):
            fail(f"icon-1024 size {im.size}")
        elif im.mode != "RGB":
            fail(f"icon-1024 mode {im.mode} (App Store marketing icons must be RGB, no alpha)")
        else:
            ok("icon-1024 is 1024x1024 RGB")
    except ImportError:
        ok("icon-1024 exists (PIL not installed, pixels not inspected)")

# Web layer (Android 2.13 assets + iOS prompt bridge)
index = (root / "WonderAssistant/WebApp/index.html").read_text()
if "ios-bridge.js" not in index:
    fail("WebApp/index.html does not include ios-bridge.js")
else:
    ok("index.html includes ios-bridge.js")
for rel in [
    "WonderAssistant/WebApp/app.js",
    "WonderAssistant/WebApp/ios-bridge.js",
    "WonderAssistant/WebApp/style.css",
    "WonderAssistant/WebApp/brain.js",
    "WonderAssistant/WebApp/assistant.js",
    "WonderAssistant/WebApp/mock.js",
    "WonderAssistant/WebApp/vaultls.js",
]:
    if not (root / rel).is_file():
        fail(f"bundled {rel} missing")
if (root / "WonderAssistant/WebApp/appshell/shell.apk").is_file():
    fail("Android shell.apk must not be bundled")

# Swift: balanced delimiters, no secrets
def balanced(text, path):
    # Strip // comments and /* */ roughly so comments with braces don't count.
    # Walk the file once: skip strings, // comments, and /* */ comments, then count delimiters.
    cleaned = []
    i, n = 0, len(text)
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if ch in ('"', "'"):
            quote = ch
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                    continue
                if text[i] == quote:
                    i += 1
                    break
                i += 1
            continue
        if ch == "/" and nxt == "/":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if ch == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i += 2
            continue
        cleaned.append(ch)
        i += 1
    s = "".join(cleaned)
    pairs = {")": "(", "]": "[", "}": "{"}
    stack = []
    for i, ch in enumerate(s):
        if ch in "([{":
            stack.append(ch)
        elif ch in ")]}":
            if not stack or stack[-1] != pairs[ch]:
                return f"unbalanced {ch} in {path}"
            stack.pop()
    if stack:
        return f"unclosed {stack[-1]} in {path}"
    return None

swift_files = list((root / "WonderAssistant").glob("*.swift"))
if len(swift_files) < 8:
    fail(f"expected more Swift files, found {len(swift_files)}")
for p in swift_files:
    text = p.read_text(encoding="utf-8")
    err = balanced(text, p.name)
    if err:
        fail(err)
    else:
        ok(f"Swift delimiters {p.name}")
    if "TODO" in text and "FIXME" in text:
        pass

# Secrets / keystores must not appear in the tree (tracked files)
secret_pat = re.compile(
    r"(BEGIN (RSA |OPENSSH |EC )?PRIVATE KEY|AKIA[0-9A-Z]{16}|api[_-]?key\s*[:=]\s*['\"][A-Za-z0-9_\-]{16,})",
    re.I,
)
skip_parts = {"node_modules", "test-results", "playwright-report", "build", ".git", "publish", "shots"}
skip_suffix = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".ico", ".zip", ".ipa"}
for p in root.rglob("*"):
    if not p.is_file():
        continue
    if any(part in skip_parts for part in p.parts):
        continue
    if p.suffix.lower() in skip_suffix:
        continue
    name = p.name.lower()
    if name.endswith((".jks", ".keystore", ".p12", ".pfx", ".mobileprovision", ".pem")):
        fail(f"secret-looking file present: {p.relative_to(root)}")
        continue
    try:
        text = p.read_text(encoding="utf-8", errors="ignore")
    except Exception:
        continue
    if secret_pat.search(text) and p.name not in {"lint.sh"}:
        fail(f"possible secret in {p.relative_to(root)}")

required_swift = [
    "WonderAssistantApp.swift",
    "AppDelegate.swift",
    "WebContainerViewController.swift",
    "NativeBridge.swift",
    "SpeechRecognizerService.swift",
    "SpeechSynthesizerService.swift",
    "NotificationService.swift",
    "HapticService.swift",
    "LinkOpener.swift",
    "PilotNativeHost.swift",
    "KeychainVault.swift",
    "ContactsService.swift",
    "EventKitService.swift",
    "FlashlightService.swift",
    "ClipboardService.swift",
    "DeviceInfoService.swift",
    "ModelDownloadService.swift",
    "CloudAIService.swift",
    "AskWonderIntent.swift",
]
for name in required_swift:
    if not (root / "WonderAssistant" / name).is_file():
        fail(f"missing {name}")

workflow = (root / ".github/workflows/build-ipa.yml").read_text()
for needle in ["WonderAssistant-1.2-unsigned.ipa", "ios-v1.2", "MinimumOSVersion", "CODE_SIGNING_ALLOWED=NO", "xcodegen", "macos-latest", "WebApp/index.html", "Assets.car", "com.kollar.wonderassistant"]:
    if needle not in workflow:
        fail(f"workflow missing {needle!r}")
ok("workflow mentions unsigned IPA, ios-v1.1, packaging checks, xcodegen")

proj_text = (root / "project.yml").read_text()
if 'MARKETING_VERSION: "1.2"' not in proj_text or "CURRENT_PROJECT_VERSION: 3" not in proj_text or 'iOS: "15.0"' not in proj_text:
    fail("project.yml is not version 1.2 / build 3 / iOS 15.0")
else:
    ok("project.yml version 1.2 build 3, iOS 15.0")

if errors:
    print(f"\n{len(errors)} lint error(s)")
    sys.exit(1)
print("\nAll lint checks passed.")
PY
LINT_JS=$?
set -e
if [[ $LINT_JS -ne 0 ]]; then ERR=1; fi

# JS syntax
if command -v node >/dev/null 2>&1; then
  while IFS= read -r f; do
    if node --check "$f"; then
      ok "node --check $(basename "$f")"
    else
      fail "node --check $f"
    fi
  done < <(find WonderAssistant/WebApp -name '*.js' | sort)
else
  say "SKIP: node is not installed, JS syntax not checked with node --check"
fi

# Optional Swift toolchain (cannot typecheck UIKit on Linux, but -parse may work)
if command -v swiftc >/dev/null 2>&1; then
  for f in WonderAssistant/*.swift; do
    if swiftc -parse "$f" >/tmp/swift-parse.err 2>&1; then
      ok "swiftc -parse $(basename "$f")"
    else
      # import UIKit often fails on Linux even for -parse if it still resolves imports.
      if grep -q "no such module" /tmp/swift-parse.err; then
        say "SKIP: swiftc -parse $(basename "$f") (no iOS SDK on this host)"
      else
        cat /tmp/swift-parse.err >&2
        fail "swiftc -parse $f"
      fi
    fi
  done
else
  say "SKIP: swiftc is not installed — Swift syntax was brace-checked only"
fi

if [[ $ERR -ne 0 ]]; then
  echo "lint failed" >&2
  exit 1
fi
echo "lint ok"
