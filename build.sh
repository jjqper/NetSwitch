#!/bin/bash
# 构建 NetSwitch.app：swiftc 编译单文件源码 + 组装应用包 + ad-hoc 签名
# 用法：
#   ./build.sh                按本机架构构建（Apple Silicon 为 arm64，Intel 为 x86_64）
#   ARCH=arm64 ./build.sh     指定目标架构
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="NetSwitch"
APP="${APP_NAME}.app"
ARCH="${ARCH:-$(uname -m)}"
BIN="$APP/Contents/MacOS/$APP_NAME"
RES="$APP/Contents/Resources"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "未找到 swiftc，请先安装 Xcode 命令行工具：xcode-select --install" >&2
  exit 1
fi

mkdir -p "$APP/Contents/MacOS" "$RES"
# 注意：源码同时包含顶层全局常量与 @main，必须带 -parse-as-library；
# -target "${ARCH}-apple-macos12.0" 保证在新系统上编出的二进制仍可在 macOS 12 上运行。
swiftc -O -parse-as-library -target "${ARCH}-apple-macos12.0" \
  -Xlinker -dead_strip NetSwitchApp.swift -o "$BIN"
# 去掉本地符号（约 740KB → 330KB），再重新签名
strip -x "$BIN"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$RES/AppIcon.icns"
codesign --force --deep --sign - "$APP"

echo "构建完成：${APP}（架构：${ARCH}，最低系统：macOS 12）"
echo "运行：open \"$APP\""
