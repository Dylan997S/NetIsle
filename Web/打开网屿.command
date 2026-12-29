#!/bin/zsh
set -eu
umask 077
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
if ! command -v node >/dev/null; then
  echo "未找到 Node.js。可先打开离线演示，完整控制台需要 Node.js 22 或更新版本。"
  exit 1
fi
export ISLE_LANGUAGE=zh-Hans
exec node server.cjs --open
