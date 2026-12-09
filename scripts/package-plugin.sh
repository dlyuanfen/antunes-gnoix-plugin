#!/bin/sh
# 把编好的 AntunesPlugin.framework 打成 .gnoixplugin（zip）。
# 用法：./scripts/package-plugin.sh [framework 路径] [输出路径]
# 默认按 xcodebuild 的 DerivedData 布局找。
set -eu
cd "$(dirname "$0")/.."

FRAMEWORK="${1:-build/xcodebuild/Build/Products/Release-iphoneos/AntunesPlugin.framework}"
OUT="${2:-build/Antunes.gnoixplugin}"

[ -d "$FRAMEWORK" ] || { echo "framework not found: $FRAMEWORK" >&2; exit 1; }
[ -f "$FRAMEWORK/AntunesPlugin" ] || { echo "framework binary missing in $FRAMEWORK" >&2; exit 1; }

rm -rf build/staging
mkdir -p build/staging "$(dirname "$OUT")"
cp -R "$FRAMEWORK" build/staging/
# 保险：Xcode 有时会忽略 project.yml 里的 info.path，给 framework 生成一个
# 默认 Info.plist（第 7 次运行就是这么失败的：包里缺 GnoixPluginID 等键）。
# 这里直接把我们的 Resources/Info.plist 盖过去，保证进包的一定是对的。
cp Resources/Info.plist build/staging/AntunesPlugin.framework/Info.plist
cp manifest.json build/staging/
# 顶层就是 manifest.json + AntunesPlugin.framework/，不要多一层目录。
( cd build/staging && zip -qr -X "../$(basename "$OUT")" manifest.json AntunesPlugin.framework )
# 上面 zip 写在了 build/ 里；如果 OUT 不在 build/，再挪过去。
if [ "$(dirname "$OUT")" != "build" ]; then
  cp "build/$(basename "$OUT")" "$OUT"
fi

echo "packaged: $OUT"
./scripts/validate-plugin.sh "$OUT"
