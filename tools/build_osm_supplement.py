"""国土数値情報 N02 にない鉄道の線を、OpenStreetMap から取り出して補足データにする。

N02 には、旅客列車が走るのに入っていない短い連絡線がある（例: 湘南新宿ラインが通る大崎支線、
駒込付近から東北貨物線へ向かう山手貨物線の連絡線）。OSM の線のうち、N02 の線から離れている
部分だけを取り出して、data/supplement/rail_osm.geojson（git 管理）に書き出す。
tools/build_rail.py がこれを区間として加える。

入力:
  data/raw/osm/connectors.json  … Overpass API の結果（取得方法は docs/data-pipeline.md）
  data/work/N02-24_RailroadSection.geojson
出力:
  data/supplement/rail_osm.geojson … 線ごとに operator・line・from_station・to_station を持つ

OSM のデータは ODbL。地図に「© OpenStreetMap contributors」を表示する。

実行: scripts/data.sh python -I tools/build_osm_supplement.py
"""
from __future__ import annotations

import json
import os

import geopandas as gpd
import shapely
import shapely.ops
from shapely.geometry import LineString, box

OSM_JSON = "data/raw/osm/connectors.json"
N02 = "data/work/N02-24_RailroadSection.geojson"
OUT = "data/supplement/rail_osm.geojson"
METRIC = 6677
NEAR_N02_M = 25    # N02 の線からこの距離以内の部分は N02 にあるとみなす
MIN_PART_M = 100   # これより短い切れ端は使わない
SNAP_MAX_M = 80    # 端をつなぐ N02 の線を探す距離
JOIN_LEAD_M = 60   # 端をつなぐ点を、N02 から離れ始める所からどれだけ先にとるか

# 取り出す線: OSM の名前・範囲（経度・緯度）と、アプリでの事業者・路線名・両端の名前
TARGETS = [
    {
        "osm_name": "大崎支線（蛇窪支線）",
        "bbox": (139.715, 35.595, 139.745, 35.630),
        "operator": "東日本旅客鉄道", "line": "大崎支線",
        "from_station": "大崎", "to_station": "西大井",
    },
    {
        "osm_name": "山手貨物線",
        "bbox": (139.745, 35.735, 139.760, 35.745),
        "operator": "東日本旅客鉄道", "line": "山手貨物線（駒込〜田端信号場）",
        "from_station": "駒込", "to_station": "上中里",
    },
]


def main() -> int:
    with open(OSM_JSON, encoding="utf-8") as f:
        elements = json.load(f)["elements"]
    ways = gpd.GeoDataFrame(
        [{"name": e.get("tags", {}).get("name"),
          "service": e.get("tags", {}).get("service"),
          "geometry": LineString([(p["lon"], p["lat"]) for p in e["geometry"]])}
         for e in elements if e.get("type") == "way"],
        crs=4326)
    ways = ways[ways["service"].isna()]  # 側線・構内の線は使わない
    n02 = gpd.read_file(N02).to_crs(METRIC)
    # つなぐ先・重なりの判定は同じ事業者の線だけで行う（並走する他社線につながないように）
    n02_lines = n02[n02["N02_004"] == "東日本旅客鉄道"].geometry.union_all()
    near_n02 = n02_lines.buffer(NEAR_N02_M)

    rows = []
    for t in TARGETS:
        sel = ways[(ways["name"] == t["osm_name"]) & ways.intersects(box(*t["bbox"]))]
        if sel.empty:
            raise ValueError(f"OSM に線がありません: {t['osm_name']}")
        lines = shapely.line_merge(sel.to_crs(METRIC).geometry.union_all())
        # 線ごとに、N02 から離れている最初の点から最後の点までを取り出す。
        # 途中で他の線と交差して N02 に近づく所があっても切らない
        # （複線は上下線が別の線になっているので、一番長い1本を代表にする）
        best = None
        for ln in shapely.get_parts(lines):
            ds = [d for d in range(0, int(ln.length) + 1, 5)
                  if not near_n02.contains(ln.interpolate(d))]
            if ds and (best is None or ds[-1] - ds[0] > best[1] - best[0]):
                best = (ds[0], ds[-1], ln)
        if best is None or best[1] - best[0] < MIN_PART_M:
            raise ValueError(f"N02 にない部分がありません: {t['osm_name']}")
        # 両端は N02 の線の一番近い点まで延ばして、地図上でつながるようにする
        # （OSM と N02 では線の位置が数m〜数十mずれているので、OSM の線を延ばすだけでは届かない）
        a, b, ln = best
        part = shapely.ops.substring(ln, a, b)
        coords = list(part.coords)
        # 直角に折れないよう、進行方向に少し先（OSM の線が N02 と並んで走っている所）の N02 上の点につなぐ
        for i, d in ((0, a - JOIN_LEAD_M), (-1, b + JOIN_LEAD_M)):
            p = ln.interpolate(min(max(d, 0), ln.length))
            q = shapely.ops.nearest_points(n02_lines, p)[0]
            if p.distance(q) <= SNAP_MAX_M:
                coords.insert(0 if i == 0 else len(coords), (q.x, q.y))
        part = LineString(coords)
        rows.append({"operator": t["operator"], "line": t["line"],
                     "from_station": t["from_station"], "to_station": t["to_station"],
                     "osm_name": t["osm_name"], "geometry": part})
        print(f"{t['line']}: {part.length:.0f} m")

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out = gpd.GeoDataFrame(rows, geometry="geometry", crs=METRIC).to_crs(4326)
    out["geometry"] = shapely.set_precision(out.geometry.values, 1e-6)
    out.to_file(OUT, driver="GeoJSON", layer_options={"RFC7946": "YES"})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
