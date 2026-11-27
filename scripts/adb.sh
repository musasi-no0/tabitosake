#!/usr/bin/env bash
# Waydroid に対して adb コマンドを実行する（アプリ開発用コンテナ経由）
#   例: scripts/adb.sh shell input tap 100 200
#       scripts/adb.sh shot data/work/preview/x.png   … スクリーンショット
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
D=192.168.240.112:5555
if [ "${1:-}" = shot ]; then
  exec "$ROOT/scripts/app.sh" bash -c "adb connect $D >/dev/null 2>&1; adb -s $D exec-out screencap -p > '/work/$2'"
fi
exec "$ROOT/scripts/app.sh" bash -c "adb connect $D >/dev/null 2>&1; adb -s $D $(printf '%q ' "$@")"
