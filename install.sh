#!/bin/sh
# DJI 4G Hub · 一键安装
#
#   curl -fsSL https://raw.githubusercontent.com/ColinJasonLee/dji4g-hub/main/install.sh | bash
#
# 做的事：取回代码 → 写入开机自启（LaunchAgent）→ 启动面板 → 编译菜单栏 App（可选）→ 打开面板。
# 支持：--no-app（不编译 App）、--no-open（不自动打开浏览器）、--help

set -eu

REPO="ColinJasonLee/dji4g-hub"
BRANCH="main"
DIR="${DJI4G_HOME:-$HOME/Projects/dji4g-hub}"
PORT="${DJI4G_HUB_PORT:-8787}"
URL="http://127.0.0.1:$PORT"
WITH_APP=1
WITH_OPEN=1

for arg in "$@"; do
  case "$arg" in
    --no-app) WITH_APP=0 ;;
    --no-open) WITH_OPEN=0 ;;
    --help|-h)
      echo "用法：curl -fsSL https://raw.githubusercontent.com/ColinJasonLee/dji4g-hub/main/install.sh | bash -s -- [--no-app] [--no-open]"
      exit 0 ;;
    *) echo "未知参数：$arg" >&2; exit 2 ;;
  esac
done

step() { printf '\n› %s\n' "$*"; }
note() { printf '  %s\n' "$*"; }
die()  { printf '\n安装中止：%s\n' "$*" >&2; exit 1; }

step "检查环境"
[ "$(uname -s)" = "Darwin" ] || die "这个项目只支持 macOS。"
[ "$(id -u)" != "0" ] || die "不要用 sudo 运行；LaunchAgent 要装在当前用户下。"
command -v python3 >/dev/null 2>&1 || die "找不到 python3。先装 Xcode Command Line Tools：xcode-select --install"
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)' \
  || die "需要 Python 3.9 或更新版本。"
command -v curl >/dev/null 2>&1 || die "找不到 curl。"
note "python3 $(python3 -c 'import platform; print(platform.python_version())') · $(uname -m)"

step "检查底层组件"
if [ -f /var/run/dji-cellular-dongle-mac/status.json ] || [ -x /usr/local/bin/dji-dongle ]; then
  note "已检测到 dji-cellular-dongle-mac"
else
  note "未检测到 dji-cellular-dongle-mac：面板能装，但会停在「等待模块」。"
  note "先按 https://github.com/henryj-dev/dji-cellular-dongle-mac 安装（需要 sudo，装一次即可）。"
fi

step "取回代码"
if [ -f "$DIR/hubd" ] && [ -f "$DIR/web/index.html" ]; then
  note "已存在：${DIR}（直接使用，不覆盖）"
else
  mkdir -p "$(dirname "$DIR")"
  if command -v git >/dev/null 2>&1; then
    git clone --depth 1 "https://github.com/$REPO.git" "$DIR"
  else
    note "没有 git，改用源码包"
    tmp=$(mktemp -d)
    curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" | tar -xz -C "$tmp"
    mv "$tmp/dji4g-hub-$BRANCH" "$DIR"
    rm -rf "$tmp"
  fi
  note "已放到：$DIR"
fi

step "写入开机自启"
"$DIR/dji4g-hub" install

step "菜单栏 App"
if [ "$WITH_APP" = "1" ]; then
  if command -v swiftc >/dev/null 2>&1; then
    ( cd "$DIR/app" && ./build.sh )
    note "已安装到 ~/Applications/DJI 4G Hub.app；想让它常驻，打开一次即可（会出现在菜单栏）。"
  else
    note "没有 swiftc，跳过 App。装上 Xcode Command Line Tools 后执行：cd \"$DIR/app\" && ./build.sh"
  fi
else
  note "按 --no-app 跳过。"
fi

step "完成"
note "面板：$URL"
note "命令：\"$DIR/dji4g-hub\" status | restart | logs"
note "卸载开机自启：\"$DIR/dji4g-hub\" uninstall"

if [ "$WITH_OPEN" = "1" ]; then
  open "$URL"
fi
