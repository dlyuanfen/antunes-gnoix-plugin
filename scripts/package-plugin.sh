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
# 保险：打包用的 Info.plist 必须是我们自己的那份。第 7/8/9 次运行的教训：
# Resources/Info.plist 会在生成工程时被 XcodeGen 按 project.yml 的
# info.properties 整个重写——如果 properties 里漏了 Gnoix 键，源文件本身
# 就是默认 plist，再怎么 rm 再 cp 也救不回来。
# 所以先验源文件：四个 Gnoix 键必须都在，缺了就地报错并打印诊断。
if command -v plutil >/dev/null 2>&1; then
  for key in GnoixPluginID GnoixPluginName GnoixPluginEntryClass GnoixPluginAPIVersion; do
    val="$(plutil -extract "$key" raw Resources/Info.plist 2>/dev/null || true)"
    [ -n "$val" ] || { echo "source Info.plist missing $key (XcodeGen regenerated it — check project.yml info.properties)" >&2; ls -l Resources/Info.plist; plutil -p Resources/Info.plist 2>/dev/null || true; exit 1; }
  done
  echo "source Info.plist OK: GnoixPluginID=$(plutil -extract GnoixPluginID raw Resources/Info.plist)"
fi
# 再把源文件以普通文件拷进 staged framework。注意：编出的 framework 顶层
# Info.plist 可能是符号链接（指向 Versions/Current/Resources/Info.plist），
# 直接 cp 会跟着链接写到别处，所以先 rm 掉链接本身（rm 只删链接不跟链接）；
# Versions 下的 Resources/Info.plist 也同样处理，保证无论读哪条路径都是对的。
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
# 汽水资源必须进 framework：run #36（1.0.4）证明 XcodeGen 没有把 project.yml
# 里 AntunesPlugin target 的 resources 拷进编出的 framework（构建日志里只有
# Kumone_KumoneCore.bundle 的 CpResource，没有 AntunesPlugin 的），于是
# validate-plugin.sh 在打包校验里拦住了包。所以打包时直接从仓库把这两组
# 资源拷进 staged framework（子目录布局，与 QishuiBundle.patch 的 framework
# bundle 查找一致）；缺了就地报错，绝不发缺资源的包。
for assetdir in QishuiVerificationAssets QishuiModeIcons; do
  [ -d "Resources/$assetdir" ] || { echo "missing asset dir: Resources/$assetdir" >&2; exit 1; }
  rm -rf "$STAGED_FW/$assetdir"
  cp -R "Resources/$assetdir" "$STAGED_FW/"
  echo "staged Qishui asset: $assetdir ($(find "$STAGED_FW/$assetdir" -type f | wc -l | tr -d ' ') files)"
done
cp manifest.json build/staging/
# 顶层就是 manifest.json + AntunesPlugin.framework/，不要多一层目录。
( cd build/staging && zip -qr -X "../$(basename "$OUT")" manifest.json AntunesPlugin.framework )
# 上面 zip 写在了 build/ 里；如果 OUT 不在 build/，再挪过去。
if [ "$(dirname "$OUT")" != "build" ]; then
  cp "build/$(basename "$OUT")" "$OUT"
fi

echo "packaged: $OUT"
./scripts/validate-plugin.sh "$OUT"
