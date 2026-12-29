#!/bin/zsh
set -eu
umask 077
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
if ! command -v node >/dev/null; then
  echo "The local console requires Node.js 22 or later. You can use the offline demo without Node.js."
  exit 1
fi
export ISLE_LANGUAGE=en
exec node server.cjs --open
