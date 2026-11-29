"""N02 にも旧記録にもない廃線の形を、OpenStreetMap の廃線跡から作り、data/supplement/rail_closed.geojson に加える。

OSM の廃線跡（railway=abandoned / disused / razed など）は、駅の構内などで途切れていることが多い。
池田のような起点の駅に近い端から、近い端を順にたどって1本の線につなぐ（すき間は直線で結ぶ）。

入力:
  data/raw/osm/<name>.json            … Overpass API の結果（取得方法は docs/data-pipeline.md）
  data/work/N02-24_Station.geojson    … 起点の駅の位置
出力:
  data/supplement/rail_closed.geojson … 区間を1つ加える（同じ区間IDがあれば置き換える）

OSM のデータは ODbL。地図に「© OpenStreetMap contributors」を表示する。
一度配った区間IDは変えない（ID は事業者・路線・"closed"・番号から作る）。

実行: scripts/data.sh python -I tools/build_closed_osm.py
"""
from __future__ import annotations

import hashlib
import json

import geopandas as gpd
import shapely
import shapely.ops
from shapely.geometry import LineString, Point

CLOSED = "data/supplement/rail_closed.geojson"
STATIONS = "data/work/N02-24_Station.geojson"
METRIC = 6680
MAX_GAP_M = 1500  # これより離れた切れ端はつながない

# 加える廃線: OSM の結果・線の名前に含まれる語・起点の駅（N02 の路線名と駅名）
TARGETS = [
    {
        "osm_json": "data/raw/osm/chihoku/ways.json",
        "name_contains": "銀河",
        "start": ("根室線", "池田"),
        "operator": "北海道ちほく高原鉄道",
        "line": "ふるさと銀河線",
        "closed": "2006-04-21",
    },
]


def seg_id(operator: str, line: str, n: int) -> str:
    return "seg_" + hashlib.sha1("|".join([operator, line, "closed", str(n)]).encode()).hexdigest()[:12]


def chain(parts: list[LineString], start: Point) -> tuple[LineString, list[float], int]:
    """start に近い端から、近い端を順にたどって1本につなぐ。つないだすき間と、使わなかった数を返す"""
    rest = list(range(len(parts)))
    first = min(rest, key=lambda k: min(start.distance(Point(c)) for c in (parts[k].coords[0], parts[k].coords[-1])))
    rest.remove(first)
    coords = list(parts[first].coords)
    if start.distance(Point(coords[-1])) < start.distance(Point(coords[0])):
        coords.reverse()
    gaps = []
    while rest:
        tail = Point(coords[-1])
        k, rev, gap = min(
            ((k, rev, tail.distance(Point(parts[k].coords[-1 if rev else 0]))) for k in rest for rev in (False, True)),
            key=lambda x: x[2],
        )
        if gap > MAX_GAP_M:
            break
        c = list(parts[k].coords)
        if rev:
            c.reverse()
        coords += c[1:] if gap == 0 else c
        gaps.append(gap)
        rest.remove(k)
    return LineString(coords), gaps, len(rest)


def build(t: dict, stations: gpd.GeoDataFrame) -> dict:
    with open(t["osm_json"], encoding="utf-8") as f:
        osm = json.load(f)
    lines = [
        LineString([(p["lon"], p["lat"]) for p in e["geometry"]])
        for e in osm["elements"]
        if e["type"] == "way" and t["name_contains"] in (e.get("tags", {}).get("name") or "") and len(e["geometry"]) > 1
    ]
    merged = shapely.ops.linemerge(shapely.MultiLineString(lines))
    parts = list(merged.geoms) if merged.geom_type == "MultiLineString" else [merged]
    parts = list(gpd.GeoSeries(parts, crs=4326).to_crs(METRIC))
    route, name = t["start"]
    start = stations[(stations.N02_003 == route) & (stations.N02_005 == name)].geometry.centroid.iloc[0]
    line, gaps, unused = chain(parts, start)
    print(f"{t['line']}: {line.length / 1000:.1f} km、すき間 {len(gaps)} か所（最大 {max(gaps, default=0):.0f} m）、"
          f"使わなかった切れ端 {unused}")
    geom = gpd.GeoSeries([line], crs=METRIC).to_crs(4326).iloc[0]
    coords = [[round(x, 5), round(y, 5)] for x, y in geom.coords]
    coords = [p for i, p in enumerate(coords) if i == 0 or p != coords[i - 1]]
    return {
        "type": "Feature",
        "properties": {"seg_id": seg_id(t["operator"], t["line"], 1), "operator": t["operator"],
                       "line": t["line"], "closed": t["closed"]},
        "geometry": {"type": "LineString", "coordinates": coords},
    }


def main() -> None:
    stations = gpd.read_file(STATIONS).to_crs(METRIC)
    with open(CLOSED, encoding="utf-8") as f:
        closed = json.load(f)
    for t in TARGETS:
        feat = build(t, stations)
        sid = feat["properties"]["seg_id"]
        closed["features"] = [f for f in closed["features"] if f["properties"]["seg_id"] != sid] + [feat]
    closed["features"].sort(key=lambda f: f["properties"]["seg_id"])
    with open(CLOSED, "w", encoding="utf-8") as f:
        f.write(json.dumps(closed, ensure_ascii=False))


if __name__ == "__main__":
    main()
