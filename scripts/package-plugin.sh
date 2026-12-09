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
# 直接 cp 盖过去并不可靠：第 8 次运行证明，打包后的 Info.plist 里仍然没有
# Gnoix 键——编出的 framework 顶层 Info.plist 是指向
# Versions/Current/Resources/Info.plist 的符号链接，cp 跟着链接写到了别处，
# zip 进包的仍是默认 plist。所以先 rm 掉链接本身（rm 只删链接不跟链接），
# 再把我们的 Resources/Info.plist 以普通文件拷进去；Versions 下的
# Resources/Info.plist 也同样处理，保证无论读哪条路径都是对的。
STAGED_FW="build/staging/AntunesPlugin.framework"
rm -f "$STAGED_FW/Info.plist"
cp Resources/Info.plist "$STAGED_FW/Info.plist"
for resdir in "$STAGED_FW"/Versions/*/Resources; do
  [ -d "$resdir" ] || continue
  rm -f "$resdir/Info.plist"
  cp Resources/Info.plist "$resdir/Info.plist"
done
# 打包前先验 staged 的 plist，失败就地打印诊断，不再等到校验步骤才暴露。
if command -v plutil >/dev/null 2>&1; then
  for key in GnoixPluginID GnoixPluginName GnoixPluginEntryClass GnoixPluginAPIVersion; do
    val="$(plutil -extract "$key" raw "$STAGED_FW/Info.plist" 2>/dev/null || true)"
    [ -n "$val" ] || { echo "staged Info.plist missing $key" >&2; ls -la "$STAGED_FW" "$STAGED_FW/Versions" 2>/dev/null; exit 1; }
  done
  echo "staged Info.plist OK: GnoixPluginID=$(plutil -extract GnoixPluginID raw "$STAGED_FW/Info.plist")"
fi
cp manifest.json build/staging/
# 顶层就是 manifest.json + AntunesPlugin.framework/，不要多一层目录。
( cd build/staging && zip -qr -X "../$(basename "$OUT")" manifest.json AntunesPlugin.framework )
# 上面 zip 写在了 build/ 里；如果 OUT 不在 build/，再挪过去。
if [ "$(dirname "$OUT")" != "build" ]; then
  cp "build/$(basename "$OUT")" "$OUT"
fi

echo "packaged: $OUT"
./scripts/validate-plugin.sh "$OUT"
