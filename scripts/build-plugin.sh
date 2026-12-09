#!/bin/sh
# 在 macOS 本机上编出成品：生成工程 → 编 framework → 打 .gnoixplugin。
# 前置：Xcode 26+、已按 README 第 1-2 步准备好 Antunes / Gnoix checkout、
#      已打 KumoneCore 补丁。没 Mac 就别跑这个，去走 GitHub Actions（README §成品）。
set -eu
cd "$(dirname "$0")/.."

./scripts/generate-xcodeproj.sh

xcodebuild \
  -project AntunesPlugin.xcodeproj \
  -scheme AntunesPlugin \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/xcodebuild \
  BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
  CODE_SIGNING_ALLOWED=NO \
  build

./scripts/package-plugin.sh
