#!/usr/bin/env bash
# 在本地 macOS 上构建未签名 iOS IPA（无需 Apple 开发者账号）
# 用法：bash tools/build_ios_unsigned.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GODOT="${GODOT:-godot}"
APP_NAME="TunShiTianDi2"
PRESET="iOS 1.0.1"
OUT_DIR="$ROOT/build/release_export/ios"
XCODE_DIR="$ROOT/build/ios_xcode"

echo "==> 检查环境"
command -v "$GODOT" >/dev/null || { echo "未找到 $GODOT，请设置 GODOT 环境变量"; exit 1; }
command -v xcodebuild >/dev/null || { echo "需要安装 Xcode 及命令行工具"; exit 1; }
"$GODOT" --version

mkdir -p "$XCODE_DIR" "$OUT_DIR"

echo "==> 调整 iOS 预设为仅导出工程（占位 Team ID）"
python3 - "$ROOT/export_presets.cfg" <<'PY'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
t = p.read_text(encoding="utf-8")
for key, val in [
    ("application/export_project_only", "true"),
    ("application/app_store_team_id", '"AAAAAAAAAA"'),
    ("application/code_sign_identity_release", '""'),
    ("application/code_sign_identity_debug", '""'),
    ("application/provisioning_profile_uuid_release", '""'),
    ("application/provisioning_profile_uuid_debug", '""'),
    ("application/provisioning_profile_specifier_release", '""'),
    ("application/provisioning_profile_specifier_debug", '""'),
    ("application/export_method_release", "0"),
    ("application/export_method_debug", "1"),
    ("application/bundle_identifier", '"com.quantumlinks.tunshitiandi2"'),
]:
    pattern = re.compile(r'^(' + re.escape(key) + r'=).*$', re.M)
    assert pattern.search(t), f"缺少选项: {key}"
    t = pattern.sub(lambda m: m.group(1) + val, t, count=1)
p.write_text(t, encoding="utf-8")
PY

echo "==> 导出 Xcode 工程"
"$GODOT" --headless --path . --export-release "$PRESET" "$XCODE_DIR/$APP_NAME.ipa"

echo "==> 无签名归档"
ARCHIVE="$XCODE_DIR/$APP_NAME.xcarchive"
BUILD_LOG="$XCODE_DIR/xcodebuild.log"
set +e
xcodebuild archive \
  -project "$XCODE_DIR/$APP_NAME.xcodeproj" \
  -scheme "$APP_NAME" \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="" \
  DEVELOPMENT_TEAM="" \
  PROVISIONING_PROFILE="" \
  PROVISIONING_PROFILE_SPECIFIER="" \
  ONLY_ACTIVE_ARCH=NO 2>&1 | tee "$BUILD_LOG"
XCODE_STATUS=${PIPESTATUS[0]}
set -e
if [[ "$XCODE_STATUS" -ne 0 ]]; then
  echo "xcodebuild archive 失败，退出码 $XCODE_STATUS"
  # 把关键错误行输出为 GitHub Actions 注解，方便在无日志下载权限时定位
  {
    grep -nE "error:|fatal error:|The following build commands failed|ARCHIVE FAILED|BUILD FAILED|Command .* failed with a nonzero exit code" "$BUILD_LOG" || true
  } | head -n 20 | while IFS= read -r line; do
    line="${line//$'\r'/}"
    echo "::error::xcodebuild: ${line:0:800}"
  done
  echo "----- xcodebuild 日志末尾 -----"
  tail -n 40 "$BUILD_LOG"
  exit "$XCODE_STATUS"
fi

APP_PATH="$ARCHIVE/Products/Applications/$APP_NAME.app"
test -d "$APP_PATH"
test -f "$APP_PATH/$APP_NAME"

rm -rf "$APP_PATH/_CodeSignature" "$APP_PATH/CodeResources"
find "$APP_PATH/Frameworks" -name "_CodeSignature" -type d -exec rm -rf {} + 2>/dev/null || true

echo "==> 打包 IPA"
mkdir -p "$OUT_DIR/Payload"
cp -R "$APP_PATH" "$OUT_DIR/Payload/"
(
  cd "$OUT_DIR"
  zip -qry "$OUT_DIR/$APP_NAME-unsigned.ipa" Payload
)
rm -rf "$OUT_DIR/Payload"

shasum -a 256 "$OUT_DIR/$APP_NAME-unsigned.ipa" | tee "$OUT_DIR/$APP_NAME-unsigned.ipa.sha256"
echo "==> 完成：$OUT_DIR/$APP_NAME-unsigned.ipa"
