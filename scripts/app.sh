#!/usr/bin/env bash
# アプリ開発用コンテナでコマンドを実行する。
#   例: scripts/app.sh flutter doctor
#       scripts/app.sh adb devices
#
# - ホストのネットワークを使う（Waydroid 192.168.240.112 に adb で接続するため）
# - Flutter SDK・Android SDK・キャッシュ・adb の鍵は名前付きボリュームに保存する
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TTY=()
[ -t 0 ] && [ -t 1 ] && TTY=(-t)
exec podman run --rm -i "${TTY[@]}" --init --userns=keep-id --network=host \
  -v "$ROOT":/work:Z -w "/work${APP_SUBDIR:+/$APP_SUBDIR}" \
  -v appdev-flutter:/opt/flutter \
  -v appdev-android-sdk:/opt/android-sdk \
  -v appdev-android:/home/dev/.android \
  -v appdev-gradle:/home/dev/.gradle \
  -v appdev-pub-cache:/home/dev/.pub-cache \
  appdev-app "$@"
