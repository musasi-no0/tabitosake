"""N02 にまだ入っているが廃止された区間を、data/supplement/rail_closed.geojson に移す。

国土数値情報 N02 は年1回の更新で、その後に廃止された区間は現役線のまま入っている。
その区間を、区間ID・両端の駅名・形ごと廃線のファイルに書く。build_rail.py は、
N02 に同じ区間IDがあれば N02 側を除き、廃線として扱う。後の N02 の版で区間が消えても、
形がこのファイルに残るので、乗車記録はそのまま使える。

入力:
  data/build/rail_segments.geojson   … build_rail.py の出力（区間ID・駅名・形）
出力:
  data/supplement/rail_closed.geojson … 区間を加える（同じ区間IDがあれば置き換える）

実行: scripts/data.sh python -I tools/build_closed_n02.py → scripts/build-rail.sh
"""
from __future__ import annotations

import json

import networkx as nx

SEGMENTS = "data/build/rail_segments.geojson"
CLOSED = "data/supplement/rail_closed.geojson"

# 廃止された区間: 事業者・路線（N02 の名前）・両端の駅・廃止日（鉄道事業の廃止日）
TARGETS = [
    {"operator": "北海道旅客鉄道", "line": "留萌線", "from": "深川", "to": "石狩沼田",
     "closed": "2026-04-01"},
]


def pick(features: list[dict], t: dict) -> list[dict]:
    """路線の区間のうち、from から to までの駅の間の区間を、並び順に返す"""
    g = nx.MultiGraph()
    for f in features:
        p = f["properties"]
        if (p["operator"], p["line"]) != (t["operator"], t["line"]):
            continue
        if p["from_station"] and p["to_station"]:
            g.add_edge(p["from_station"], p["to_station"], feature=f)
    path = nx.shortest_path(g, t["from"], t["to"])
    out = []
    for a, b in zip(path, path[1:]):
        edges = list(g.get_edge_data(a, b).values())
        if len(edges) != 1:
            raise SystemExit(f"{t['line']} {a}～{b}: 区間が {len(edges)} つある（手で確かめる）")
        f = edges[0]["feature"]
        coords = f["geometry"]["coordinates"]
        if f["properties"]["from_station"] != a:  # 並び順（from → to）にそろえる
            coords = coords[::-1]
        out.append({
            "type": "Feature",
            "properties": {"seg_id": f["properties"]["seg_id"], "operator": t["operator"], "line": t["line"],
                           "from_station": a, "to_station": b, "closed": t["closed"]},
            "geometry": {"type": "LineString", "coordinates": [[round(x, 5), round(y, 5)] for x, y in coords]},
        })
    return out


def main() -> None:
    with open(SEGMENTS, encoding="utf-8") as f:
        features = json.load(f)["features"]
    with open(CLOSED, encoding="utf-8") as f:
        closed = json.load(f)
    for t in TARGETS:
        new = pick(features, t)
        ids = {n["properties"]["seg_id"] for n in new}
        closed["features"] = [f for f in closed["features"] if f["properties"]["seg_id"] not in ids] + new
        print(f"{t['line']} {t['from']}～{t['to']}: {len(new)} 区間（{', '.join(sorted(ids))}）")
    closed["features"].sort(key=lambda f: f["properties"]["seg_id"])
    with open(CLOSED, "w", encoding="utf-8") as f:
        f.write(json.dumps(closed, ensure_ascii=False))


if __name__ == "__main__":
    main()
