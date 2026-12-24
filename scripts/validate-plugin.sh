#!/bin/sh
# 校验一个 .gnoixplugin：manifest 与 Info.plist 一致、framework 是 arm64 真机库、
# 入口符号存在。macOS 上用 plutil / lipo / nm；Linux 上只做 zip + JSON 结构检查。
set -eu
PLUGIN="${1:-build/imusic.gnoixplugin}"
[ -f "$PLUGIN" ] || { echo "not found: $PLUGIN" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM
unzip -q "$PLUGIN" -d "$TMP"

# 1. manifest.json
python3 - "$TMP/manifest.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
need = {"id": "antunes", "name": "imusic", "apiVersion": 1,
        "entryClass": "AntunesPluginEntry",
        "binaryPath": "AntunesPlugin.framework/AntunesPlugin"}
for k, v in need.items():
    assert m.get(k) == v, f"manifest {k}: expected {v!r}, got {m.get(k)!r}"
assert m.get("version") == "1.15.0", f"manifest version: expected 1.15.0, got {m.get('version')!r}"
assert m.get("updateURL") == "https://raw.githubusercontent.com/dlyuanfen/imusic/main/update.json", \
    f"manifest updateURL mismatch: {m.get('updateURL')!r}"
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
  # 内部版本号必须与 manifest 一致，否则应用内更新会反复弹（1.14.0 教训）
  [ "$(plutil -extract CFBundleShortVersionString raw "$PLIST")" = "1.15.0" ] || { echo "Info.plist version mismatch: $(plutil -extract CFBundleShortVersionString raw "$PLIST")" >&2; exit 1; }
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

# 4. 汽水资源必须在 framework 根目录的两个文件夹里（缺了登录验证/模式图标就没了；
#    xcodegen 忽略 resources: 键、folder 引用漏写时这里 hard-fail，别靠人工核对）
JS_COUNT="$(ls "$TMP/AntunesPlugin.framework/QishuiVerificationAssets"/*.js 2>/dev/null | wc -l | tr -d ' ')"
PNG_COUNT="$(ls "$TMP/AntunesPlugin.framework/QishuiModeIcons"/*.png 2>/dev/null | wc -l | tr -d ' ')"
[ "$JS_COUNT" = "2" ] || { echo "QishuiVerificationAssets JS count: expected 2, got $JS_COUNT" >&2; exit 1; }
[ "$PNG_COUNT" = "48" ] || { echo "QishuiModeIcons PNG count: expected 48, got $PNG_COUNT" >&2; exit 1; }
echo "Qishui resources OK: 2 JS + 48 PNG"

# 5. BeatNet 模型必须在 framework 根目录的 BeatNet/ 里（上游 3.8 自动混音
#    靠它做节拍分析；缺了 AutoMix 会报 model_missing，BeatNetFix.patch
#    改从 framework 根目录多路查找，这里 hard-fail 别靠人工核对）
[ -f "$TMP/AntunesPlugin.framework/BeatNet/BeatNetBDA.mlpackage/Data/com.apple.CoreML/model.mlmodel" ] || { echo "BeatNet model.mlmodel missing from framework" >&2; exit 1; }
[ -f "$TMP/AntunesPlugin.framework/BeatNet/BeatNetBDA.mlpackage/Data/com.apple.CoreML/weights/weight.bin" ] || { echo "BeatNet weight.bin missing from framework" >&2; exit 1; }
echo "BeatNet resources OK: model.mlmodel + weight.bin"

echo "OK: $PLUGIN"
