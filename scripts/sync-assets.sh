#!/usr/bin/env bash
# data/build/ の生成物を、アプリに同梱するアセット（app/assets/data/）にコピーする。
# 生成物なので app/assets/data/ は git 管理外。個人の記録はここに入れない（記録は端末の DB だけに持つ）。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/app/assets/data"
mkdir -p "$DEST"
for f in uea2020.pmtiles uea2020_areas.json prefectures.json rail.pmtiles rail_graph.json \
  expressway.pmtiles expressway_graph.json; do
  cp -u "$ROOT/data/build/$f" "$DEST/$f"
done
ls -la "$DEST"
