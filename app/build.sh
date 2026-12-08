#!/bin/sh
# 构建并安装到 ~/Applications，不需要管理员权限。
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
APP="$HOME/Applications/DJI 4G Hub.app"
ARCH=$(uname -m)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -swift-version 6 -target "${ARCH}-apple-macos13" -O \
  "$DIR/Sources/main.swift" \
  -o "$APP/Contents/MacOS/DJI4GHub" \
  -framework AppKit -framework WebKit

cp "$DIR/Info.plist" "$APP/Contents/Info.plist"
if [ -f "$DIR/AppIcon.icns" ]; then
  cp "$DIR/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || true
echo "built: $APP"
