#!/usr/bin/env bash
# アプリをビルドして Waydroid にインストールし、起動する。
#   scripts/run-waydroid.sh [スクリーンショットの保存先.png] [起動後に待つ秒数]
# 前提: Waydroid のセッションが起動していること（waydroid session start）
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SHOT="${1:-}"
WAIT="${2:-15}"
DEVICE=192.168.240.112:5555
PKG=io.github.musasino0.tabitosake.debug   # debug 版はパッケージ名に .debug が付く
ACTIVITY=io.github.musasino0.tabitosake.MainActivity

"$ROOT/scripts/sync-assets.sh" >/dev/null
APP_SUBDIR=app "$ROOT/scripts/app.sh" bash -c "
  set -e
  flutter build apk --debug --target-platform android-x64 2>&1 | tail -1
  adb connect $DEVICE >/dev/null
  adb -s $DEVICE install -r build/app/outputs/flutter-apk/app-debug.apk >/dev/null
  adb -s $DEVICE logcat -c
  adb -s $DEVICE shell am force-stop $PKG
  adb -s $DEVICE shell am start -W -n $PKG/$ACTIVITY >/dev/null
  sleep $WAIT
  if [ -n '$SHOT' ]; then adb -s $DEVICE exec-out screencap -p > '/work/$SHOT'; fi
  adb -s $DEVICE logcat -d | grep -E ' (E|F) |flutter' | grep -vE 'IntentUtils|ResourceExtractor' | tail -30 || true
"
