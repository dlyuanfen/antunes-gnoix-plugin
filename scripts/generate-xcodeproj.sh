#!/bin/sh
# 生成 AntunesPlugin.xcodeproj（macOS 上跑）。
# 需要 XcodeGen：没装就用 Homebrew 装；装不上就报错，别静默跳过。
set -eu
cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    echo "xcodegen not found, installing via brew..."
    brew install xcodegen
  else
    echo "xcodegen is required but not installed, and brew is not available." >&2
    echo "Install it first: brew install xcodegen" >&2
    exit 1
  fi
fi

# 校验平级目录，别等 xcodebuild 才报错。
for d in ../Antunes ../Gnoix; do
  [ -d "$d" ] || { echo "missing checkout (expected beside this repo): $d" >&2; exit 1; }
done
[ -f ../Antunes/Package.swift ] || { echo "../Antunes doesn't look like the Antunes checkout" >&2; exit 1; }
[ -d ../Gnoix/PluginKit ] || { echo "../Gnoix/PluginKit not found" >&2; exit 1; }

# BeatNet 模型不进仓库，生成工程前从平级 Antunes checkout 拷过来。
if [ ! -f Resources/BeatNet/BeatNetBDA.mlpackage/Data/com.apple.CoreML/weight.bin ]; then
  mkdir -p Resources
  cp -R ../Antunes/Sources/Kumone/Resources/BeatNet Resources/BeatNet
fi

xcodegen generate --spec project.yml
echo "generated: AntunesPlugin.xcodeproj"

# 第 7–9 次运行的教训：xcodegen 会按 project.yml 的 info.properties
# 重写 Resources/Info.plist；如果 properties 里漏了 Gnoix 键，这里就地
# 报错，别等到打包才暴露。
if command -v plutil >/dev/null 2>&1; then
  for key in GnoixPluginID GnoixPluginName GnoixPluginEntryClass GnoixPluginAPIVersion; do
    val="$(plutil -extract "$key" raw Resources/Info.plist 2>/dev/null || true)"
    [ -n "$val" ] || { echo "generated Info.plist missing $key — check project.yml info.properties" >&2; exit 1; }
  done
  echo "generated Info.plist OK: GnoixPluginID=$(plutil -extract GnoixPluginID raw Resources/Info.plist)"
fi
