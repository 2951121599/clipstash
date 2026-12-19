#!/bin/bash
# 编译 Clipstash.app 与 pasteless 命令行（默认构建 Universal Binary：arm64 + x86_64）
#
# 用法：
#   ./Scripts/build.sh [--arch universal|arm64|x86_64] [--install] [--clean]
#
# 环境变量：
#   SIGN_IDENTITY  代码签名身份，默认为 "-"（ad-hoc 签名）。
#                  若有 Apple Developer ID，可传：
#                  SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./Scripts/build.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/Clipstash.app"
ARCH="universal"
INSTALL=0
CLEAN=0
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
MIN_MACOS="14.0"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --install) INSTALL=1 ;;
    --clean) CLEAN=1 ;;
    --universal) ARCH="universal" ;;
    --arm64) ARCH="arm64" ;;
    --x86_64) ARCH="x86_64" ;;
    --arch)
      shift
      ARCH="${1:-}"
      ;;
    *)
      echo "未知参数: $1" >&2
      exit 1
      ;;
  esac
  shift
done

if [ "$CLEAN" = "1" ]; then
  rm -rf "$BUILD"
fi

echo "==> 清理构建目录（架构：${ARCH}）"
rm -rf "$APP" "$BUILD/bin"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD/bin"

compile_slice() {
  local slice="$1"
  local target="${slice}-apple-macos${MIN_MACOS}"

  echo "==> 编译 Clipstash.app ($slice)"
  swiftc -O -swift-version 5 -target "$target" \
    "$ROOT"/Sources/ClipstashCore/*.swift \
    "$ROOT"/Sources/ClipstashApp/*.swift \
    -o "$BUILD/bin/Clipstash-$slice" \
    -framework Carbon

  echo "==> 编译 pasteless CLI ($slice)"
  swiftc -O -swift-version 5 -target "$target" \
    "$ROOT"/Sources/ClipstashCore/*.swift \
    "$ROOT"/Sources/cli/main.swift \
    -o "$BUILD/bin/pasteless-$slice" \
    -framework Carbon
}

case "$ARCH" in
  universal)
    compile_slice "arm64"
    compile_slice "x86_64"
    echo "==> 合并 Universal Binary (arm64 + x86_64)"
    lipo -create "$BUILD/bin/Clipstash-arm64" "$BUILD/bin/Clipstash-x86_64" -output "$APP/Contents/MacOS/Clipstash"
    lipo -create "$BUILD/bin/pasteless-arm64" "$BUILD/bin/pasteless-x86_64" -output "$BUILD/pasteless"
    ;;
  arm64|x86_64)
    compile_slice "$ARCH"
    cp "$BUILD/bin/Clipstash-$ARCH" "$APP/Contents/MacOS/Clipstash"
    cp "$BUILD/bin/pasteless-$ARCH" "$BUILD/pasteless"
    ;;
  *)
    echo "不支持的架构: ${ARCH}（支持 universal / arm64 / x86_64）" >&2
    exit 1
    ;;
esac

chmod +x "$APP/Contents/MacOS/Clipstash" "$BUILD/pasteless"

echo "==> 打包资源与图标"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp "$BUILD/pasteless" "$APP/Contents/Resources/pasteless"
chmod +x "$APP/Contents/Resources/pasteless"

rm -rf "$BUILD/AppIcon.iconset"
swift "$ROOT/Scripts/make_icon.swift" "$BUILD/AppIcon.iconset" >/dev/null
iconutil -c icns "$BUILD/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

# 清除扩展属性，避免资源叉干扰 codesign
xattr -cr "$APP" "$BUILD/pasteless" 2>/dev/null || true

sign_binary() {
  local target_path="$1"
  local identifier="$2"
  if [ "$SIGN_IDENTITY" = "-" ]; then
    codesign --force --sign - --identifier "$identifier" "$target_path"
  else
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" --identifier "$identifier" "$target_path"
  fi
}

if [ "$SIGN_IDENTITY" = "-" ]; then
  echo "==> 代码签名（ad-hoc）"
else
  echo "==> 代码签名（${SIGN_IDENTITY}，Hardened Runtime）"
fi

# 先签内嵌 CLI，再签外层 .app
sign_binary "$APP/Contents/Resources/pasteless" "app.clipstash.cli"
sign_binary "$APP" "app.clipstash"
sign_binary "$BUILD/pasteless" "app.clipstash.cli"

echo "==> 签名与架构校验"
codesign --verify --deep --strict --verbose=2 "$APP"
lipo -info "$APP/Contents/MacOS/Clipstash"
"$BUILD/pasteless" version

echo ""
echo "构建完成："
echo "  应用    $APP"
echo "  命令行  $BUILD/pasteless"
echo ""
echo "运行：open \"$APP\""
echo "打包 DMG：./Scripts/package_dmg.sh"

if [ "$INSTALL" = "1" ]; then
  echo "==> 安装到 /Applications"
  rm -rf "/Applications/Clipstash.app"
  cp -R "$APP" "/Applications/Clipstash.app"
  mkdir -p "$HOME/.local/bin"
  ln -sf "/Applications/Clipstash.app/Contents/Resources/pasteless" "$HOME/.local/bin/pasteless"
  echo "已安装：/Applications/Clipstash.app"
fi
