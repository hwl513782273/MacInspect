#!/bin/bash
# MacInspect 构建脚本:编译 universal 二进制并组装 .app
set -euo pipefail
cd "$(dirname "$0")"

NAME="MacInspect"
VERSION="1.2.5"
DIST="$(pwd)/dist"
SDK="$(xcrun --show-sdk-path)"
WORK="$(mktemp -d /tmp/macinspect_build.XXXXXX)"

echo "==> 编译 $NAME v$VERSION (最低 macOS 11.0, arm64 + x86_64)"
for arch in arm64 x86_64; do
  mkdir -p "$WORK/$arch"
  echo "    - 编译 $arch ..."
  swiftc -swift-version 5 -O \
    -target "${arch}-apple-macos11.0" \
    -sdk "$SDK" \
    Sources/*.swift \
    -o "$WORK/$arch/MacInspect"
done

echo "==> 合并 universal 二进制"
mkdir -p "$WORK/universal"
lipo -create "$WORK/arm64/MacInspect" "$WORK/x86_64/MacInspect" -output "$WORK/universal/MacInspect"
file "$WORK/universal/MacInspect" | head -1

# 若 dist 中已存在同名 .app,生成带时间戳的新版本号,避免覆盖旧产物
APP="$DIST/${NAME}_v${VERSION}.app"
if [ -e "$APP" ]; then
  TS=$(date +%Y%m%d_%H%M%S)
  APP="$DIST/${NAME}_v${VERSION}_${TS}.app"
  echo "==> 检测到已存在同名产物,输出到: $(basename "$APP")"
fi

echo "==> 组装 .app"
mkdir -p "$APP/Contents/MacOS"
cp "$WORK/universal/MacInspect" "$APP/Contents/MacOS/MacInspect"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>zh_CN</string>
	<key>CFBundleDisplayName</key>
	<string>MacInspect 验机助手</string>
	<key>CFBundleExecutable</key>
	<string>MacInspect</string>
	<key>CFBundleIdentifier</key>
	<string>com.banqiu.MacInspect</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>MacInspect</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>LSMinimumSystemVersion</key>
	<string>11.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSHumanReadableCopyright</key>
	<string>Copyright © 2026 banqiu. Released under the MIT License.</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.utilities</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIconName</key>
	<string>AppIcon</string>
	<key>NSMicrophoneUsageDescription</key>
	<string>麦克风测试需要使用麦克风来检测音频输入是否正常。</string>
	<key>NSCameraUsageDescription</key>
	<string>摄像头测试需要使用摄像头来显示实时预览画面。</string>
</dict>
</plist>
EOF

echo "==> 嵌入图标"
mkdir -p "$APP/Contents/Resources"
ICON_SRC="$DIST/MacInspect_v1.0.12.app/Contents/Resources/AppIcon.icns"
if [ ! -f "$ICON_SRC" ]; then
  ICON_SRC="$(find "$DIST" -name "AppIcon.icns" | head -1)"
fi
if [ -n "$ICON_SRC" ] && [ -f "$ICON_SRC" ]; then
  cp "$ICON_SRC" "$APP/Contents/Resources/AppIcon.icns"
  echo "   图标: $(basename "$ICON_SRC") ($(du -h "$APP/Contents/Resources/AppIcon.icns" | cut -f1))"
else
  echo "   ⚠️ 未找到图标源文件"
fi

echo "==> 嵌入 110 型号完整参数库"
if [ -f "Sources/MacSpecs.json" ]; then
  cp "Sources/MacSpecs.json" "$APP/Contents/Resources/MacSpecs.json"
  echo "   参数库: MacSpecs.json ($(du -h "$APP/Contents/Resources/MacSpecs.json" | cut -f1))"
else
  echo "   ⚠️ 未找到 Sources/MacSpecs.json"
fi

echo "==> ad-hoc 签名"
codesign --force --deep -s - "$APP" 2>/dev/null || echo "    (签名跳过)"

echo "==> 打包标准 DMG(应用名 MacInspect.app + /Applications 软链接,用户拖拽即装)"
DMG_STAGE="$(mktemp -d /tmp/macinspect_dmg.XXXXXX)"
# 复制为不带版本尾缀的应用名,保持内部 .app 名称为 MacInspect.app
cp -R "$APP" "$DMG_STAGE/MacInspect.app"
ln -s /Applications "$DMG_STAGE/Applications"
# DMG 文件名:优先 MacInspect_v<版本>.dmg,已存在则加时间戳(保留历史产物)
DMG_PATH="$DIST/${NAME}_v${VERSION}.dmg"
if [ -e "$DMG_PATH" ]; then
  TS=$(date +%Y%m%d_%H%M%S)
  DMG_PATH="$DIST/${NAME}_v${VERSION}_${TS}.dmg"
fi
hdiutil create -volname "MacInspect" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_PATH" 2>&1 | tail -1
rm -rf "$DMG_STAGE"
echo "   DMG: $DMG_PATH"

echo ""
echo "✅ 构建完成: $APP"
echo "   架构: $(file "$APP/Contents/MacOS/MacInspect" | sed 's/.*: //')"
echo "   最低系统: macOS 11.0"
