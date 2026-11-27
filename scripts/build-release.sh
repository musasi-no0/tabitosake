#!/usr/bin/env bash
# リリース版の APK をビルドする。
#   scripts/build-release.sh
# 出力: app/build/app/outputs/flutter-apk/
#   app-arm64-v8a-release.apk  … 実機（ほとんどの Android 端末）用
#   app-x86_64-release.apk     … Waydroid 用
#   app-armeabi-v7a-release.apk … 古い 32bit 端末用
#
# 署名鍵は ~/.config/tabitosake/signing/ に置く（リポジトリの外）。
# 無ければ最初の実行で作る。鍵を失うと、同じアプリとして上書きインストールできなくなる
# （アンインストールが必要になり、端末内の記録が消える）ので、バックアップしておくこと。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SIGNING="${SIGNING_DIR:-$HOME/.config/tabitosake/signing}"
IMAGE_ARGS=(--rm -i --init --userns=keep-id
  -v "$ROOT":/work:Z -w /work/app
  -v appdev-flutter:/opt/flutter
  -v appdev-android-sdk:/opt/android-sdk
  -v appdev-gradle:/home/dev/.gradle
  -v appdev-pub-cache:/home/dev/.pub-cache)

if [ ! -f "$SIGNING/key.properties" ]; then
  echo "署名鍵を作成します: $SIGNING"
  mkdir -p "$SIGNING"
  chmod 700 "$SIGNING"
  PASS="$(head -c 24 /dev/urandom | base64 | tr -d '/+=')"
  podman run "${IMAGE_ARGS[@]}" -v "$SIGNING":/signing:Z appdev-app \
    keytool -genkeypair -v -keystore /signing/release.jks \
      -storetype PKCS12 -keyalg RSA -keysize 4096 -validity 36500 \
      -alias release -storepass "$PASS" -keypass "$PASS" \
      -dname "CN=tabitosake" >/dev/null 2>&1
  cat > "$SIGNING/key.properties" <<EOF
storeFile=/signing/release.jks
storePassword=$PASS
keyAlias=release
keyPassword=$PASS
EOF
  chmod 600 "$SIGNING/key.properties" "$SIGNING/release.jks"
fi

"$ROOT/scripts/sync-assets.sh" >/dev/null
podman run "${IMAGE_ARGS[@]}" -v "$SIGNING":/signing:ro,Z \
  -e RELEASE_KEY_PROPERTIES=/signing/key.properties appdev-app \
  flutter build apk --release --split-per-abi
ls -lh "$ROOT"/app/build/app/outputs/flutter-apk/*-release.apk
