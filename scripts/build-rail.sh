#!/usr/bin/env bash
# 鉄道データを作り直す（OSM の補足 → 区間・路線網・引き継ぎ表 → ベクトルタイル → アプリのアセット）。
# OSM の補足は data/raw/osm/connectors.json が必要（取得方法は docs/data-pipeline.md）。
#   scripts/build-rail.sh
# 路線網（rail_graph.json）と地図のタイル（rail.pmtiles）は必ず一緒に作り直す。
# 片方だけ古いと、地図に描かれた区間をアプリが知らず、タップできない区間が残る。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
scripts/data.sh python -I tools/build_osm_supplement.py
scripts/data.sh python tools/build_rail.py
scripts/data.sh tippecanoe -q --force -o data/build/rail.pmtiles -n rail \
  -A "鉄道: 国土数値情報（国土交通省）、© OpenStreetMap contributors" -Z3 -z12 \
  -L segments:data/build/rail_segments.geojson -L stations:data/build/rail_stations.geojson
scripts/sync-assets.sh
