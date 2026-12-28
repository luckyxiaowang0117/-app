#!/usr/bin/env bash
set -euo pipefail

# 生成带完整 Entitlements（Ad-hoc 嵌入，无需开发者证书）的 IPA：NodeStats-unsigned.ipa
# 供万能签 / 轻松签 / TrollStore 等工具重签或直装，确保主 App 与小组件保留 App Group 权限。
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT_DIR/NodeStats.xcodeproj"
SCHEME="NodeStats"
BUILD_DIR="$ROOT_DIR/build"
ARCHIVE_PATH="$BUILD_DIR/NodeStats.xcarchive"
PAYLOAD_DIR="$BUILD_DIR/Payload"
APP_PATH="$PAYLOAD_DIR/NodeStats.app"
WIDGET_PATH="$APP_PATH/PlugIns/NodeStatsWidgetExtension.appex"
APP_ENTITLEMENTS="$ROOT_DIR/NodeStats/NodeStats.entitlements"
WIDGET_ENTITLEMENTS="$ROOT_DIR/NodeStatsWidget/NodeStatsWidget.entitlements"
IPA_PATH="$ROOT_DIR/NodeStats-unsigned.ipa"

rm -rf "$BUILD_DIR" "$IPA_PATH"
mkdir -p "$BUILD_DIR"

echo "==> 开始 Archive（无证书构建）..."
xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  AD_HOC_CODE_SIGNING_ALLOWED=NO

echo "==> 复制 Payload 并以 Ad-hoc 嵌入 Entitlements..."
mkdir -p "$PAYLOAD_DIR"
cp -R "$ARCHIVE_PATH/Products/Applications/NodeStats.app" "$PAYLOAD_DIR/"

# 先签扩展，再签主 App（顺序不可颠倒）
codesign --force --sign - --entitlements "$WIDGET_ENTITLEMENTS" "$WIDGET_PATH"
codesign --force --sign - --entitlements "$APP_ENTITLEMENTS" "$APP_PATH"

echo "==> 校验 Entitlements..."
echo "--- Widget Extension ---"
codesign -d --entitlements - "$WIDGET_PATH" 2>&1
echo "--- Main App ---"
codesign -d --entitlements - "$APP_PATH" 2>&1

echo "==> 打包 IPA..."
(cd "$BUILD_DIR" && zip -qry "$IPA_PATH" Payload)

echo "==> 完成！产物路径：$IPA_PATH"
ls -lh "$IPA_PATH"
