#!/usr/bin/env bash
set -euo pipefail

# 生成未签名 IPA：NodeStats-unsigned.ipa（供万能签等工具自签）
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT_DIR/NodeStats.xcodeproj"
SCHEME="NodeStats"
BUILD_DIR="$ROOT_DIR/build"
ARCHIVE_PATH="$BUILD_DIR/NodeStats.xcarchive"
PAYLOAD_DIR="$BUILD_DIR/Payload"
IPA_PATH="$ROOT_DIR/NodeStats-unsigned.ipa"

rm -rf "$BUILD_DIR" "$IPA_PATH"
mkdir -p "$BUILD_DIR"

echo "==> 开始 Archive（关闭签名）..."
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

echo "==> 打包 Payload..."
mkdir -p "$PAYLOAD_DIR"
cp -R "$ARCHIVE_PATH/Products/Applications/NodeStats.app" "$PAYLOAD_DIR/"
(cd "$BUILD_DIR" && zip -qry "$IPA_PATH" Payload)

echo "==> 完成！产物路径：$IPA_PATH"
ls -lh "$IPA_PATH"
