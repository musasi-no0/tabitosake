#!/usr/bin/env bash
# 高速道路データを作り直す（OSM から通称用の線を取り出す → 区間・路線網・引き継ぎ表 → ベクトルタイル）。
#   scripts/build-expressway.sh            … 手元の元データで作り直す
#   scripts/build-expressway.sh --fetch    … 元データ（N06・OSM の日本全体）を取り直してから作り直す
# 元データ:
#   data/raw/N06-25_GML.zip                  … 国土数値情報 N06（版を上げるときは tools/build_expressway.py の N06 も変える）
#   data/raw/osm/geofabrik/japan-latest.osm.pbf … Geofabrik の日本全体（約2.6GB）
# 検査に通らなければ途中で止まる（data/build/expressway_report.md を見る）。
# 路線網（expressway_graph.json）と地図のタイル（expressway.pmtiles）は必ず一緒に作り直す。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
N06=N06-25
PBF=data/raw/osm/geofabrik/japan-latest.osm.pbf
UA="data-pipeline-script/1.0"

if [ "${1:-}" = "--fetch" ]; then
  mkdir -p data/raw/osm/geofabrik
  curl -fsS -A "$UA" -o "data/raw/${N06}_GML.zip" "https://nlftp.mlit.go.jp/ksj/gml/data/N06/${N06}/${N06}_GML.zip"
  curl -fsSL -A "$UA" -o "$PBF.part" https://download.geofabrik.de/asia/japan-latest.osm.pbf
  want="$(curl -fsSL -A "$UA" https://download.geofabrik.de/asia/japan/japan-latest.osm.pbf.md5 | cut -d' ' -f1)"
  [ "$(md5sum "$PBF.part" | cut -d' ' -f1)" = "$want" ] || { echo "OSM のデータの md5 が合わない" >&2; exit 1; }
  mv "$PBF.part" "$PBF"
fi

mkdir -p data/work/osm
# 通称を付けるための線（高速道路と幹線道路）。元データの時点を記録する
scripts/data.sh osmium tags-filter --overwrite -o data/work/osm/motorways.osm.pbf "$PBF" w/highway=motorway,trunk
scripts/data.sh osmium export --overwrite -f geojsonseq --geometry-types=linestring \
  -o data/work/osm/motorways.geojsonseq data/work/osm/motorways.osm.pbf
ts="$(scripts/data.sh osmium fileinfo -g header.option.timestamp "$PBF")"
printf '{"timestamp": "%s"}\n' "$ts" > data/work/osm/motorways.info.json

scripts/data.sh python -I tools/build_expressway.py
scripts/data.sh tippecanoe -q --force -o data/build/expressway.pmtiles -n expressway \
  -A "高速道路: 国土数値情報（国土交通省）、© OpenStreetMap contributors" -Z3 -z12 \
  -L segments:data/build/expressway_segments.geojson -L joints:data/build/expressway_joints.geojson
scripts/sync-assets.sh
