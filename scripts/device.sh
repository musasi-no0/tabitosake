#!/usr/bin/env bash
# USB でつないだ実機に adb で操作する。
#   scripts/device.sh install [APK]     … リリース版を上書きインストール（省略時は arm64-v8a のリリース版）
#   scripts/device.sh shot 保存先.png   … スクリーンショット（リポジトリからの相対パス）
#   scripts/device.sh <adb の引数>       … 例: scripts/device.sh shell wm size
# 前提: 実機の「USB デバッグ」がオンで、画面のロックを解除していること。
# 初回は実機に「USB デバッグを許可しますか？」が出るので許可する（最大2分待つ）。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
case "${1:-}" in
  install) CMD="adb -d install -r '${2:-build/app/outputs/flutter-apk/app-arm64-v8a-release.apk}'" ;;
  shot) CMD="adb -d exec-out screencap -p > '/work/$2'" ;;
  "") echo "使い方: scripts/device.sh install [APK] | shot 保存先.png | <adb の引数>" >&2; exit 2 ;;
  *) CMD="adb -d $(printf '%q ' "$@")" ;;
esac

# ADB のインターフェース（class ff / subclass 42 / protocol 01）を持つ USB 機器を探す
DEVS=()
for intf in /sys/bus/usb/devices/*:*; do
  [ "$(cat "$intf/bInterfaceClass" 2>/dev/null)" = ff ] || continue
  [ "$(cat "$intf/bInterfaceSubClass")" = 42 ] || continue
  [ "$(cat "$intf/bInterfaceProtocol")" = 01 ] || continue
  dev="$(dirname "$intf")/${intf##*/}"; dev="${dev%:*}"
  DEVS+=(--device "$(printf '/dev/bus/usb/%03d/%03d' "$(cat "$dev/busnum")" "$(cat "$dev/devnum")")")
done
[ ${#DEVS[@]} -gt 0 ] || { echo "USB デバッグが有効な機器が見つかりません" >&2; exit 1; }

exec podman run --rm -i --init --userns=keep-id --network=host \
  "${DEVS[@]}" --security-opt label=disable \
  -v "$ROOT":/work:Z -w /work/app \
  -v appdev-android-sdk:/opt/android-sdk \
  -v appdev-android:/home/dev/.android \
  appdev-app bash -c "
    adb start-server 2>&1 | grep -v daemon || true
    for i in \$(seq 1 60); do st=\$(adb -d get-state 2>&1) && [ \"\$st\" = device ] && break; sleep 2; done
    [ \"\$st\" = device ] || { echo \"実機に接続できません: \$st\" >&2; exit 1; }
    $CMD
  "
