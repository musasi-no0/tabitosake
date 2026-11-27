#!/usr/bin/env bash
# データ加工用コンテナでコマンドを実行する。
#   例: scripts/data.sh python tools/build_uea.py
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec podman run --rm -i --init --userns=keep-id \
  -v "$ROOT":/work:Z -w /work \
  appdev-data "$@"
