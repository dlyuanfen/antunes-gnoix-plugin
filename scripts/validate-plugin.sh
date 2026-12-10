#!/bin/sh
# 校验一个 .gnoixplugin：manifest 与 Info.plist 一致、framework 是 arm64 真机库、
# 入口符号存在。macOS 上用 plutil / lipo / nm；Linux 上只做 zip + JSON 结构检查。
set -eu
PLUGIN="${1:-build/Antunes.gnoixplugin}"
[ -f "$PLUGIN" ] || { echo "not found: $PLUGIN" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM
unzip -q "$PLUGIN" -d "$TMP"

# 1. manifest.json
python3 - "$TMP/manifest.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
need = {"id": "antunes", "name": "Antunes", "apiVersion": 1,
        "entryClass": "AntunesPluginEntry",
        "binaryPath": "AntunesPlugin.framework/AntunesPlugin"}
for k, v in need.items():
    assert m.get(k) == v, f"manifest {k}: expected {v!r}, got {m.get(k)!r}"
assert m.get("version"), "manifest version missing"
print("manifest.json OK:", m["id"], m["version"])
PY

# 2. Info.plist 与 manifest 一致（macOS 才有 plutil；Linux 跳过此步）
if command -v plutil >/dev/null 2>&1; then
  PLIST="$TMP/AntunesPlugin.framework/Info.plist"
  [ -f "$PLIST" ] || { echo "Info.plist missing" >&2; exit 1; }
  for key in GnoixPluginID GnoixPluginName GnoixPluginEntryClass; do
    echo "  $key = $(plutil -extract "$key" raw "$PLIST")"
  done
  [ "$(plutil -extract GnoixPluginAPIVersion raw "$PLIST")" = "1" ] || { echo "apiVersion mismatch" >&2; exit 1; }
  [ "$(plutil -extract GnoixPluginID raw "$PLIST")" = "antunes" ] || { echo "plugin id mismatch" >&2; exit 1; }
  echo "Info.plist OK"
else
  echo "plutil not found (not macOS) — skipped Info.plist check"
fi

# 3. 二进制是 arm64 Mach-O 且含入口符号（macOS 才有 lipo/nm；Linux 跳过）
BIN="$TMP/AntunesPlugin.framework/AntunesPlugin"
[ -f "$BIN" ] || { echo "binary missing: $BIN" >&2; exit 1; }
if command -v lipo >/dev/null 2>&1; then
  lipo -info "$BIN" | grep -q "arm64" || { echo "binary is not arm64" >&2; exit 1; }
  echo "binary arch OK: $(lipo -info "$BIN")"
fi
if command -v nm >/dev/null 2>&1; then
  nm -gU "$BIN" 2>/dev/null | grep -q "AntunesPluginEntry" || \
    strings "$BIN" | grep -q "AntunesPluginEntry" || \
    { echo "entry symbol AntunesPluginEntry not found" >&2; exit 1; }
  echo "entry symbol OK"
fi

# 4. 汽水验证资源必须在 framework 里（QishuiBundle.patch 的回归检查）：
#    KumoneCore 静态链进本 framework，SwiftPM 不嵌 Kumone_KumoneCore.bundle，
#    所以 Bundle.module 在插件里会 fatalError；React 与听歌模式图标改由
#    framework bundle 提供（project.yml 里 AntunesPlugin target 的 resources）。
#    缺了构建必须在这里失败，而不是发一个汽水登录就闪退的包。
python3 - "$TMP/AntunesPlugin.framework" <<'PY'
import base64, hashlib, os, sys
fw = sys.argv[1]
pins = {
    "react.production.min": "Ipu/TQ50iCCVZBUsZyNJfxrDk0E2yhaEIz0vqI+kFG8=",
    "react-dom.production.min": "nbMykgB6tsOFJ7OdVmPpdqMFVk4ZsqWocT6issAPUF0=",
}
for name, pin in pins.items():
    found = None
    for cand in (f"QishuiVerificationAssets/{name}.js", f"{name}.js"):
        p = os.path.join(fw, cand)
        if os.path.isfile(p):
            found = p
            break
    assert found, f"Qishui verification asset missing: {name}.js"
    digest = base64.b64encode(hashlib.sha256(open(found, "rb").read()).digest()).decode()
    assert digest == pin, f"Qishui asset {name}.js sha256 mismatch"
icons = []
for sub in ("QishuiModeIcons", ""):
    d = os.path.join(fw, sub)
    if os.path.isdir(d):
        icons = [f for f in os.listdir(d) if f.endswith(".png")]
        if icons:
            break
assert icons, "QishuiModeIcons missing from framework"
print(f"Qishui assets OK: 2 React JS (sha256 pinned), {len(icons)} mode icons")
PY

echo "OK: $PLUGIN"
