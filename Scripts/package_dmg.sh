#!/bin/bash
# 将 Clipstash.app 打包为可分发的 .dmg 镜像（含 Applications 快捷方式、自定义卷标图标、签名与校验）
#
# 用法：
#   ./Scripts/package_dmg.sh [--arch universal|arm64|x86_64] [--skip-build]
#
# 可选环境变量（有 Apple Developer ID 时）：
#   SIGN_IDENTITY   如 "Developer ID Application: Your Name (TEAMID)"（默认 "-" ad-hoc）
#   NOTARY_PROFILE  已配置的 notarytool keychain profile 名称（设置后自动提交公证并 staple）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
DIST="$ROOT/dist"
ARCH="universal"
SKIP_BUILD=0
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --skip-build) SKIP_BUILD=1 ;;
    --arch)
      shift
      ARCH="${1:-}"
      ;;
    --universal) ARCH="universal" ;;
    --arm64) ARCH="arm64" ;;
    --x86_64) ARCH="x86_64" ;;
    *)
      echo "未知参数: $1" >&2
      exit 1
      ;;
  esac
  shift
done

if [ -f "$ROOT/VERSION" ]; then
  VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
else
  VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
fi

if [ "$SKIP_BUILD" = "0" ]; then
  SIGN_IDENTITY="$SIGN_IDENTITY" "$ROOT/Scripts/build.sh" --arch "$ARCH"
fi

APP="$BUILD/Clipstash.app"
if [ ! -d "$APP" ]; then
  echo "错误：未找到 $APP，请先执行 ./Scripts/build.sh" >&2
  exit 1
fi

DMG_NAME="Clipstash-${VERSION}-${ARCH}.dmg"
DMG_PATH="$DIST/$DMG_NAME"
SHA_PATH="${DMG_PATH}.sha256"
STAGE="$BUILD/dmg_stage"
RW_DMG="$BUILD/Clipstash-rw.dmg"
MOUNT_DIR="$BUILD/dmg_mount"

cleanup() {
  if [ -d "$MOUNT_DIR" ]; then
    hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null || hdiutil detach "$MOUNT_DIR" -force -quiet 2>/dev/null || true
    rmdir "$MOUNT_DIR" 2>/dev/null || true
  fi
  rm -rf "$STAGE" "$RW_DMG"
}
trap cleanup EXIT

echo "==> 准备 DMG 暂存目录"
rm -rf "$STAGE" "$RW_DMG" "$DMG_PATH" "$SHA_PATH"
mkdir -p "$STAGE" "$DIST" "$MOUNT_DIR"

cp -R "$APP" "$STAGE/Clipstash.app"
ln -s /Applications "$STAGE/Applications"

# 设置卷标图标（与 AppIcon 一致）
if [ -f "$APP/Contents/Resources/AppIcon.icns" ]; then
  cp "$APP/Contents/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"
fi

echo "==> 生成临时可写镜像"
hdiutil create \
  -srcfolder "$STAGE" \
  -volname "Clipstash ${VERSION}" \
  -fs HFS+ \
  -format UDRW \
  -ov "$RW_DMG" >/dev/null

# 挂载以激活自定义卷标图标（无需触发 Finder GUI 权限）
if command -v SetFile >/dev/null 2>&1 && [ -f "$STAGE/.VolumeIcon.icns" ]; then
  hdiutil attach "$RW_DMG" -mountpoint "$MOUNT_DIR" -nobrowse -quiet
  SetFile -c icnC "$MOUNT_DIR/.VolumeIcon.icns" 2>/dev/null || true
  SetFile -a C "$MOUNT_DIR" 2>/dev/null || true
  sync
  hdiutil detach "$MOUNT_DIR" -quiet
fi

echo "==> 压缩为只读分发镜像：$DMG_NAME"
hdiutil convert "$RW_DMG" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -o "$DMG_PATH" >/dev/null

if [ "$SIGN_IDENTITY" != "-" ]; then
  echo "==> 对 DMG 进行代码签名（${SIGN_IDENTITY}）"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"
  codesign --verify --verbose=2 "$DMG_PATH"
fi

if [ -n "$NOTARY_PROFILE" ] && [ "$SIGN_IDENTITY" != "-" ]; then
  echo "==> 提交 Apple 公证（profile: ${NOTARY_PROFILE}）"
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
fi

echo "==> 生成 SHA256 校验文件"
(cd "$DIST" && shasum -a 256 "$DMG_NAME" > "${DMG_NAME}.sha256")

echo "==> 端到端挂载验收 DMG"
hdiutil attach "$DMG_PATH" -mountpoint "$MOUNT_DIR" -nobrowse -readonly -quiet
codesign --verify --deep --strict --verbose=2 "$MOUNT_DIR/Clipstash.app"
lipo -info "$MOUNT_DIR/Clipstash.app/Contents/MacOS/Clipstash"
test -L "$MOUNT_DIR/Applications"
"$MOUNT_DIR/Clipstash.app/Contents/Resources/pasteless" version
hdiutil detach "$MOUNT_DIR" -quiet

SIZE_HUMAN="$(du -h "$DMG_PATH" | awk '{print $1}')"
echo ""
echo "打包完成："
echo "  镜像    $DMG_PATH ($SIZE_HUMAN)"
echo "  校验    $(cat "$SHA_PATH")"
if [ "$SIGN_IDENTITY" = "-" ]; then
  echo "  签名    ad-hoc（无 Developer ID 证书，首次打开需右键打开或执行 xattr -cr /Applications/Clipstash.app）"
else
  echo "  签名    $SIGN_IDENTITY"
fi
