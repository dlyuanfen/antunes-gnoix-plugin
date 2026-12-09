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

xcodegen generate --spec project.yml
echo "generated: AntunesPlugin.xcodeproj"
