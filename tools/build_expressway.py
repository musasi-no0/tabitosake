"""国土数値情報 N06（高速道路時系列）から、高速道路の区間（IC・JCT などの間）と路線網を作る。

入力:
  data/raw/N06-25_GML.zip                … 国土数値情報 N06（zip のまま読む）
  data/work/osm/motorways.geojsonseq     … OSM の高速道路の線（通称を付けるのに使う。取得方法は docs/data-pipeline.md）
  data/supplement/expressway_overrides.json … 手直し（通称の指定など。理由と一緒に1件ずつ書く）
  data/supplement/expressway_new.geojson … N06 の版より後に開通した区間・IC（任意。分かる範囲で加える）
出力（data/build/）:
  expressway_segments.geojson … 区間（マスターデータ）
  expressway_joints.geojson   … IC・JCT など
  expressway_graph.json       … アプリ用の路線網（区間IDの引き継ぎ表を含む）
  expressway_report.md        … 変換レポート（前回との差分・検査の結果）
履歴（git 管理。区間IDの引き継ぎに使う）:
  data/history/expressway_versions.json, data/history/expressway_retired.geojson

設計（docs/expressway-design.md）:
  - 区間は「道そのもの」の単位。路線（通称）は区間に付ける名前で、記録は区間に付ける。
    後で国道のデータを加えるときは、同じ区間に国道の路線を重ねる（記録は引き継がれる）
  - 区間は N06 の路線を、線の上にある接合部（IC・JCT など）で切って作る
  - 区間IDは N06 の関係ID（版をまたいで同じ地物を指すID）から作る。名前の変更では変わらない
  - 手直しはコードでなく overrides に書く。検査に通らなければ失敗して止まる

実行: scripts/data.sh python -I tools/build_expressway.py
"""
from __future__ import annotations

import json
import os
import sys
from collections import Counter, defaultdict

import geopandas as gpd
import numpy as np
import pandas as pd
import shapely
from pyproj import Geod
from shapely import LineString, Point
from shapely.ops import substring

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from segment_history import data_version, record_version, stable_id, update_retired  # noqa: E402

N06 = "N06-25"
N06_ZIP = f"zip://data/raw/{N06}_GML.zip!{N06}_GML/UTF-8/"
OSM = "data/work/osm/motorways.geojsonseq"
OSM_INFO = "data/work/osm/motorways.info.json"  # OSM の元データの時点（scripts/build-expressway.sh が書く）
OVERRIDES = "data/supplement/expressway_overrides.json"
NEW = "data/supplement/expressway_new.geojson"
BUILD = "data/build"
SEGMENTS = os.path.join(BUILD, "expressway_segments.geojson")
VERSIONS = "data/history/expressway_versions.json"
RETIRED = "data/history/expressway_retired.geojson"
METRIC = 6677  # 平面直角座標系（距離のしきい値の計算用）

JOINT_ON_LINE_M = 5     # 接合部がこの距離以内なら線の上にあるとみなす
SAME_JOINT_M = 1        # この距離以内の接合部は同じ場所として1つの節点にまとめる（東海IC と 東海JCT など）
END_CONNECT_M = 10      # 接合部のない区間の端どうしがこの距離以内なら、つながっているとみなす
NAME_SAMPLE_M = 100     # 通称を決めるため、区間の上にこの間隔で点を取る
NAME_NEAR_M = 60        # 点からこの距離以内の OSM の線の名前を数える
NAME_MAX_ANGLE = 30     # 向きの差がこの角度（度）以内の線だけを数える（交差・立体交差する道路を拾わない）
NAME_MIN_SHARE = 0.5    # 名前が分かった点のうち、この割合以上を占める名前を通称にする
SMOOTH_MAX_M = 1000     # これより短い区間の通称が両隣と違えば、両隣に合わせる（JCT 付近で隣の路線の名前を拾うため）
SAME_ROAD_M = 30        # 同じ節点の間で形がこの距離（ハウスドルフ距離）以内の区間は、同じ道として1つにまとめる
SHORT_SEGMENT_M = 30    # これより短い区間は報告する（接合部の位置のずれでできる切れ端）
TOTAL_TOLERANCE = 0.005  # 区間の延長の合計と N06 の延長の合計の差の許容（割合）
ROUTE_CHANGE_WARN = 0.10  # 前回から路線の延長がこの割合以上変わったら報告する
RETIRE_BUFFER_M = 30
RETIRE_MIN_OVERLAP_M = 20

# N06 の路線種別コード（製品仕様書 第2.1版）
ROAD_TYPES = {
    1: "高速自動車国道",
    2: "高速自動車国道に並行する自動車専用道路",
    3: "一般国道の自動車専用道路",
    4: "本州四国連絡高速道路",
    5: "指定都市高速道路",
    6: "その他の道路",
}
# 接合部区分コード
JOINT_KINDS = {1: "IC", 2: "SIC", 3: "JCT", 4: "その他"}

GEOD = Geod(ellps="GRS80")


def geod_km(geom_wgs: LineString) -> float:
    return GEOD.geometry_length(geom_wgs) / 1000


# ---------------------------------------------------------------- 読み込み

def read_n06() -> tuple[gpd.GeoDataFrame, gpd.GeoDataFrame]:
    """今ある路線と接合部（設置終了が 9999）を、使う列の名前に直して返す。"""
    sec = gpd.read_file(N06_ZIP + f"{N06}_HighwaySection.geojson")
    sec = sec[sec["N06_003"] == 9999]
    sec = gpd.GeoDataFrame({
        "rel_id": sec["N06_004"], "legal_name": sec["N06_007"],
        "road_type": sec["N06_008"].astype(int), "opened": sec["N06_001"].astype(int),
        "lanes": sec["N06_010"], "source": N06,
    }, geometry=sec.geometry.line_merge(), crs=sec.crs)
    jnt = gpd.read_file(N06_ZIP + f"{N06}_Joint.geojson")
    jnt = jnt[jnt["N06_014"] == 9999]
    jnt = gpd.GeoDataFrame({
        "rel_id": jnt["N06_015"], "name": jnt["N06_018"],
        "kind": jnt["N06_019"].astype(int), "opened": jnt["N06_012"].astype(int), "source": N06,
    }, geometry=jnt.geometry, crs=jnt.crs)
    return sec, jnt


def read_new() -> tuple[gpd.GeoDataFrame | None, gpd.GeoDataFrame | None]:
    """N06 の版より後に開通した区間・IC（data/supplement/expressway_new.geojson）。

    線: rel_id（"NEW_" で始まる一意のID）・legal_name・road_type・opened・note
    点: rel_id・name・kind・opened・note
    N06 の次の版に入ったら、ここから消す（区間IDは形の重なりで引き継がれる）。
    """
    if not os.path.exists(NEW):
        return None, None
    g = gpd.read_file(NEW)
    if g.empty:
        return None, None
    lines = g[g.geom_type.isin(["LineString", "MultiLineString"])].copy()
    points = g[g.geom_type == "Point"].copy()
    lines["source"] = "new"
    points["source"] = "new"
    lines["geometry"] = lines.geometry.line_merge()
    return lines, points


def read_overrides() -> dict:
    with open(OVERRIDES, encoding="utf-8") as f:
        return json.load(f)


# ---------------------------------------------------------------- 区間に切る

def split_sections(sec: gpd.GeoDataFrame, jnt: gpd.GeoDataFrame, warnings: list[str]) -> list[dict]:
    """路線を、線の上にある接合部で切る。端点が接合部なら、その接合部の関係IDを持たせる。"""
    tree = shapely.STRtree(jnt.geometry.values)
    pieces: list[dict] = []
    for _, s in sec.iterrows():
        line = s.geometry
        if line.geom_type != "LineString":
            warnings.append(f"{s['legal_name']}（{s['rel_id']}）の線が1本につながらない（{line.geom_type}）。部分ごとに扱う")
            lines = list(line.geoms)
        else:
            lines = [line]
        for ln in lines:
            # 切る位置（線の始点からの距離）と、そこにある接合部の番号。端点に近い接合部は端点に合わせる
            pos: dict[float, int | None] = {0.0: None, ln.length: None}
            for i in sorted(tree.query(ln, predicate="dwithin", distance=JOINT_ON_LINE_M)):
                d = ln.project(jnt.geometry.iloc[i])
                if d <= JOINT_ON_LINE_M:
                    d = 0.0
                elif d >= ln.length - JOINT_ON_LINE_M:
                    d = ln.length
                if pos.get(d) is None:
                    pos[d] = int(i)
            ds = sorted(pos)
            for a, b in zip(ds, ds[1:]):
                if b - a < 1:
                    continue
                pieces.append({
                    "rel_id": s["rel_id"], "legal_name": s["legal_name"],
                    "road_type": int(s["road_type"]), "opened": int(s["opened"]), "source": s["source"],
                    "a": pos[a], "b": pos[b], "geometry": substring(ln, a, b),
                })
    return pieces


def merge_joints(jnt: gpd.GeoDataFrame) -> None:
    """同じ場所にある接合部を1つの節点にまとめる（node 列に節点のキーを入れる）。

    N06 では、路線ごとに別の接合部として同じ場所に登録されていることがある（大泉JCT と 大泉JCT/IC など）。
    節点の名前は JCT・IC・SIC・その他の順で先のものを使う。
    """
    order = {3: 0, 1: 1, 2: 2, 4: 3}
    tree = shapely.STRtree(jnt.geometry.values)
    node = [""] * len(jnt)
    for i in sorted(range(len(jnt)), key=lambda i: (order[jnt["kind"].iloc[i]], jnt["rel_id"].iloc[i])):
        if node[i]:
            continue
        for k in tree.query(jnt.geometry.iloc[i], predicate="dwithin", distance=SAME_JOINT_M):
            if not node[k]:
                node[k] = "J:" + jnt["rel_id"].iloc[i]
    jnt["node"] = node


def assign_nodes(pieces: list[dict], jnt: gpd.GeoDataFrame) -> None:
    """区間の端に節点のキーを付ける。接合部ならその関係ID、そうでなければ近い端どうしをまとめる。"""
    loose: list[tuple[int, int, Point]] = []  # (区間の番号, 0=始点/1=終点, 点)
    for k, p in enumerate(pieces):
        coords = p["geometry"].coords
        for end, idx, xy in ((0, p["a"], coords[0]), (1, p["b"], coords[-1])):
            if idx is not None:
                p[("na", "nb")[end]] = jnt["node"].iloc[idx]
            else:
                loose.append((k, end, Point(xy)))
    # 接合部のない端: 近いものどうしをまとめる（Union-Find）
    parent = list(range(len(loose)))

    def find(i: int) -> int:
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    pts = np.array([lp[2] for lp in loose], dtype=object)
    if len(pts):
        tree = shapely.STRtree(pts)
        a, b = tree.query(pts, predicate="dwithin", distance=END_CONNECT_M)
        for i, j in zip(a, b):
            parent[find(i)] = find(j)
    for i, (k, end, pt) in enumerate(loose):
        r = loose[find(i)][2]
        pieces[k][("na", "nb")[end]] = f"P:{round(r.x)}:{round(r.y)}"


# ---------------------------------------------------------------- 通称

def read_osm_names() -> gpd.GeoDataFrame:
    """OSM の高速道路の線のうち、名前があるもの（motorway と、motorroad=yes の trunk）。"""
    g = gpd.read_file(OSM)
    keep = g["name"].notna() & (
        (g["highway"] == "motorway") | ((g["highway"] == "trunk") & (g.get("motorroad") == "yes")))
    g = g.loc[keep, ["name", "geometry"]].to_crs(METRIC)
    g["name"] = g["name"].str.split(";").str[0].str.strip()
    return g


def _bearing(line: LineString, d: float) -> float:
    """線の上の距離 d の所の向き（度、0〜180。上り下りは区別しない）"""
    a = line.interpolate(max(0.0, d - 5))
    b = line.interpolate(min(line.length, d + 5))
    return np.degrees(np.arctan2(b.y - a.y, b.x - a.x)) % 180


def _angle_diff(a: float, b: float) -> float:
    d = abs(a - b) % 180
    return min(d, 180 - d)


def common_names(pieces: list[dict], osm: gpd.GeoDataFrame) -> None:
    """区間の上に点を取り、近くの OSM の線の名前の多数決で通称を決める（決まらなければ None）。

    点ごとに、NAME_NEAR_M 以内で向きがそろっている一番近い線の名前を1票とする。
    """
    geoms = osm.geometry.values
    tree = shapely.STRtree(geoms)
    names = osm["name"].values
    for p in pieces:
        ln = p["geometry"]
        n = max(2, min(200, int(ln.length // NAME_SAMPLE_M)))
        votes = Counter()
        for t in np.linspace(0.02, 0.98, n):
            d = t * ln.length
            pt = ln.interpolate(d)
            bearing = _bearing(ln, d)
            cand = tree.query(pt, predicate="dwithin", distance=NAME_NEAR_M)
            best = None
            for oi in sorted(cand, key=lambda i: geoms[i].distance(pt)):
                g = geoms[oi]
                if _angle_diff(_bearing(g, g.project(pt)), bearing) <= NAME_MAX_ANGLE:
                    best = oi
                    break
            if best is not None:
                votes[names[best]] += 1
        p["osm_name"] = None
        p["name_share"] = 0.0
        if votes:
            name, c = votes.most_common(1)[0]
            p["name_share"] = round(c / n, 2)
            if c / sum(votes.values()) >= NAME_MIN_SHARE:
                p["osm_name"] = name


def _neighbors(pieces: list[dict]) -> list[tuple[list[int], list[int]]]:
    """区間ごとに、始点・終点でつながっている同じ法定路線の区間の番号"""
    at: dict[str, list[int]] = defaultdict(list)
    for k, p in enumerate(pieces):
        at[p["na"]].append(k)
        at[p["nb"]].append(k)

    def same(k: int, key: str) -> list[int]:
        return [i for i in at[key] if i != k and pieces[i]["legal_name"] == pieces[k]["legal_name"]]
    return [(same(k, p["na"]), same(k, p["nb"])) for k, p in enumerate(pieces)]


def fill_names(pieces: list[dict]) -> None:
    """OSM の名前を、同じ法定路線でつながっている隣の区間から補う。

    - 名前がない区間（上下線が大きく離れている所など）: 隣の名前が1つにそろっていればそれにする
      （長い隣があれば長い隣の名前だけを見る）
    - 短い区間で両隣と名前が違う（JCT 付近で隣の路線の名前を拾った）: 両隣がそろっていればそれにする
    """
    nbr = _neighbors(pieces)
    for p in pieces:
        p["osm_from"] = "osm" if p["osm_name"] else None
    changed = True
    while changed:
        changed = False
        for k, p in enumerate(pieces):
            if p["osm_name"]:
                continue
            named = [i for i in nbr[k][0] + nbr[k][1] if pieces[i]["osm_name"]]
            # 長い隣があれば、その名前だけを見る（短い隣は JCT 付近で名前を取り違えていることがある）
            long_ = [i for i in named if pieces[i]["geometry"].length >= SMOOTH_MAX_M]
            names = {pieces[i]["osm_name"] for i in (long_ or named)}
            if len(names) == 1:
                p["osm_name"], p["osm_from"] = names.pop(), "neighbor"
                changed = True
    for k, p in enumerate(pieces):
        a, b = nbr[k]
        if not p["osm_name"] or not a or not b or p["geometry"].length >= SMOOTH_MAX_M:
            continue
        names = {pieces[i]["osm_name"] for i in a + b}
        if len(names) == 1 and None not in names and p["osm_name"] not in names:
            p["osm_name"], p["osm_from"] = names.pop(), "neighbor"


def merge_same_roads(pieces: list[dict]) -> tuple[list[dict], list[dict]]:
    """N06 で複数の路線が同じ道を重ねて持っている所（小牧〜小牧JCT など）を1つの区間にまとめる。

    まとめた区間は、それぞれの通称（routes）と法定路線名（legal_names）をすべて持つ。
    返り値: (区間, まとめて消した区間)
    """
    groups: dict[frozenset, list[int]] = defaultdict(list)
    for k, p in enumerate(pieces):
        groups[frozenset((p["na"], p["nb"]))].append(k)
    out: list[dict] = []
    merged: list[dict] = []
    done: set[int] = set()
    for k, p in enumerate(pieces):
        if k in done:
            continue
        same = [i for i in groups[frozenset((p["na"], p["nb"]))]
                if i not in done and pieces[i]["geometry"].hausdorff_distance(p["geometry"]) <= SAME_ROAD_M]
        done.update(same)
        members = sorted((pieces[i] for i in same), key=lambda q: q["rel_id"])
        base = dict(members[0])
        base["routes"] = sorted({q["route"] for q in members})
        base["legal_names"] = sorted({q["legal_name"] for q in members})
        base["road_type"] = min(q["road_type"] for q in members)
        base["opened"] = min(q["opened"] for q in members)
        out.append(base)
        merged += members[1:]
    return out, merged


def apply_overrides(pieces: list[dict], ov: dict, warnings: list[str]) -> None:
    """通称を決める: 区間の指定 > 法定路線名の指定 > OSM の名前 > 法定路線名。"""
    by_legal = {k: v["name"] for k, v in ov.get("by_legal_name", {}).items()}
    by_rel = {k: v["name"] for k, v in ov.get("by_rel_id", {}).items()}
    used = set()
    for p in pieces:
        if p["rel_id"] in by_rel:
            p["route"], p["name_from"] = by_rel[p["rel_id"]], "overrides"
            used.add(p["rel_id"])
        elif p["legal_name"] in by_legal:
            p["route"], p["name_from"] = by_legal[p["legal_name"]], "overrides"
            used.add(p["legal_name"])
        elif p["osm_name"]:
            p["route"], p["name_from"] = p["osm_name"], p["osm_from"]
        else:
            p["route"], p["name_from"] = p["legal_name"].replace("　", " "), "n06"
    for k in [*by_legal, *by_rel]:
        if k not in used:
            warnings.append(f"overrides の「{k}」に当たる区間がない（N06 の更新で名前・IDが変わった可能性）")


# ---------------------------------------------------------------- 書き出し

def build(warnings: list[str]):
    sec, jnt = read_n06()
    new_lines, new_points = read_new()
    if new_lines is not None:
        sec = pd.concat([sec, new_lines.to_crs(sec.crs)], ignore_index=True)
    if new_points is not None:
        jnt = pd.concat([jnt, new_points.to_crs(jnt.crs)], ignore_index=True)
    sec = sec.to_crs(METRIC)
    jnt = jnt.to_crs(METRIC).reset_index(drop=True)
    merge_joints(jnt)
    pieces = split_sections(sec, jnt, warnings)
    assign_nodes(pieces, jnt)
    common_names(pieces, read_osm_names())
    fill_names(pieces)
    apply_overrides(pieces, read_overrides(), warnings)
    pieces, merged = merge_same_roads(pieces)

    count: Counter = Counter()
    for p in pieces:
        key = (p["rel_id"], *sorted([p["na"], p["nb"]]))
        count[key] += 1
        p["seg_id"] = stable_id("hw_", *key, str(count[key]))
    segs = gpd.GeoDataFrame(pieces, geometry="geometry", crs=METRIC)
    wgs = segs.to_crs(4326)
    segs["length_km"] = [round(geod_km(g), 3) for g in wgs.geometry]
    jname = dict(zip("J:" + jnt["rel_id"], jnt["name"]))  # 節点のキーは代表の接合部の関係ID
    segs["from_name"] = segs["na"].map(jname)
    segs["to_name"] = segs["nb"].map(jname)
    segs["route"] = segs["routes"].str[0]  # 代表の通称（引き継ぎの照合に使う）
    merged_km = sum(geod_km(g) for g in gpd.GeoSeries([m["geometry"] for m in merged], crs=METRIC).to_crs(4326))
    segs.attrs["merged_km"] = merged_km
    segs.attrs["merged"] = [(m["legal_name"], m["route"], jname.get(m["na"]), jname.get(m["nb"])) for m in merged]
    return sec, jnt, segs


def by_route(segs: gpd.GeoDataFrame) -> pd.DataFrame:
    """区間を路線（通称）ごとの行に展開する（複数の路線に属する区間は、それぞれの路線に数える）"""
    return segs.explode("routes").rename(columns={"routes": "r"})


def write_outputs(sec, jnt, segs, version, versions, retired, osm_date) -> None:
    os.makedirs(BUILD, exist_ok=True)
    cols = ["seg_id", "route", "routes", "legal_names", "road_type", "opened", "from_name", "to_name",
            "length_km", "source", "rel_id"]
    out = segs[cols + ["geometry"]].sort_values("seg_id").to_crs(4326)
    out["routes"] = out["routes"].str.join(";")
    out["legal_names"] = out["legal_names"].str.join(";")
    out["geometry"] = shapely.set_precision(out.geometry.values, 1e-5)
    out.to_file(SEGMENTS, driver="GeoJSON", layer_options={"RFC7946": "YES"})
    j = jnt[["rel_id", "name", "kind", "opened", "source", "node", "geometry"]].copy()
    j["kind"] = j["kind"].map(JOINT_KINDS)
    j = j.sort_values("rel_id").to_crs(4326)
    j.to_file(os.path.join(BUILD, "expressway_joints.geojson"), driver="GeoJSON",
              layer_options={"RFC7946": "YES"})

    # アプリ用の路線網（形式は鉄道の rail_graph.json に合わせる）
    #   routes:   [[通称, 法定路線名（"・" つなぎ）, 一番小さい路線種別コード], ...]
    #   nodes:    [[名前（接合部でなければ ""）, 種類（IC/SIC/JCT/その他/""）, 経度, 緯度], ...]
    #   segments: [[seg_id, [路線の番号, ...], 始点の番号, 終点の番号, km], ...]
    #             （複数の路線が同じ道を通る所は、1つの区間が複数の路線に属する）
    routes: list[list] = []
    route_idx: dict[str, int] = {}
    for name, g in by_route(segs).sort_values(["road_type", "r"]).groupby("r", sort=False):
        route_idx[name] = len(routes)
        legal = sorted({n for ns in g["legal_names"] for n in ns})
        routes.append([name, "・".join(legal), int(g["road_type"].min())])
    jinfo = {"J:" + r["rel_id"]: (r["name"], JOINT_KINDS[r["kind"]]) for _, r in jnt.iterrows()}
    jwgs = dict(zip("J:" + jnt["rel_id"], jnt.to_crs(4326).geometry))
    nodes: list[list] = []
    node_idx: dict[str, int] = {}

    def node(key: str, xy_wgs) -> int:
        if key not in node_idx:
            node_idx[key] = len(nodes)
            name, kind = jinfo.get(key, ("", ""))
            nodes.append([name, kind, round(xy_wgs[0], 5), round(xy_wgs[1], 5)])
        return node_idx[key]
    rows = []
    for _, s in segs.to_crs(4326).sort_values("seg_id").iterrows():
        c = s.geometry.coords
        pa = jwgs[s["na"]].coords[0] if s["na"] in jwgs else c[0]
        pb = jwgs[s["nb"]].coords[0] if s["nb"] in jwgs else c[-1]
        rows.append([s["seg_id"], [route_idx[r] for r in s["routes"]], node(s["na"], pa),
                     node(s["nb"], pb), s["length_km"]])
    with open(os.path.join(BUILD, "expressway_graph.json"), "w", encoding="utf-8") as f:
        json.dump({"source": N06, "osm": osm_date, "version": version, "versions": versions,
                   "routes": routes, "nodes": nodes, "segments": rows, "retired": retired},
                  f, ensure_ascii=False, separators=(",", ":"))


# ---------------------------------------------------------------- 検査とレポート

def check_and_report(sec, jnt, segs, prev: gpd.GeoDataFrame | None, retired, version,
                     osm_date, warnings: list[str]) -> list[str]:
    """検査に通らなかった項目を返す（空なら合格）。レポートを書き出す。"""
    errors: list[str] = []
    sec_km = sum(geod_km(g) for g in sec.to_crs(4326).geometry)
    seg_km = segs["length_km"].sum()
    merged_km = segs.attrs.get("merged_km", 0.0)
    if abs(seg_km + merged_km - sec_km) > sec_km * TOTAL_TOLERANCE:
        errors.append(f"区間の延長の合計 {seg_km:,.1f} km（＋重なりでまとめた {merged_km:,.1f} km）"
                      f"が N06 の延長 {sec_km:,.1f} km と合わない")
    used = set(segs["na"]) | set(segs["nb"])
    unused = [r for _, r in jnt.iterrows() if r["node"] not in used]
    if unused:
        errors.append(f"区間の端になっていない接合部が {len(unused)} か所ある: "
                      + "、".join(f"{r['name']}（{r['rel_id']}）" for r in unused[:20]))
    if segs["seg_id"].duplicated().any():
        errors.append("区間IDが重複している")

    L = [f"# 高速道路データの変換レポート", "",
         f"- 元データ: 国土数値情報 {N06}（路線 {len(sec)}・接合部 {len(jnt)}）、通称: OpenStreetMap（{osm_date}）",
         f"- 区間データの版: `{version}`",
         f"- 区間 {len(segs):,}、路線（通称） {by_route(segs)['r'].nunique()}、延長 {seg_km:,.1f} km"
         f"（N06 {sec_km:,.1f} km から、複数の路線が重ねて持つ {merged_km:,.1f} km を1つにまとめた）",
         ""]
    L += ["## 検査", ""] + ([f"- ❌ {e}" for e in errors] or ["- すべて合格"]) + [""]

    L += ["## 路線種別ごとの延長", "", "| 種別 | 区間 | km |", "|---|---:|---:|"]
    for t, g in segs.groupby("road_type"):
        L.append(f"| {ROAD_TYPES[t]} | {len(g)} | {g['length_km'].sum():,.1f} |")
    L.append("")

    # 通称の決まり方
    by_from = segs.groupby("name_from")["length_km"].sum()
    L += ["## 通称の決まり方", "",
          f"- OSM の名前: {by_from.get('osm', 0):,.1f} km、overrides: {by_from.get('overrides', 0):,.1f} km、"
          f"N06 の法定路線名のまま: {by_from.get('n06', 0):,.1f} km", ""]
    fallback = segs[segs["name_from"] == "n06"].groupby("legal_name")["length_km"].agg(["count", "sum"])
    if len(fallback):
        L += ["### OSM の名前が付かず法定路線名のままの路線（overrides で補うか確かめる）", "",
              "| 法定路線名 | 区間 | km |", "|---|---:|---:|"]
        for name, r in fallback.sort_values("sum", ascending=False).iterrows():
            L.append(f"| {name} | {int(r['count'])} | {r['sum']:.1f} |")
        L.append("")
    # 1つの法定路線に複数の通称が付いたもの（区切りの確認用）
    multi = by_route(segs).groupby("legal_name")["r"].agg(lambda x: sorted(set(x)))
    multi = multi[multi.map(len) > 1]
    if len(multi):
        L += ["### 1つの法定路線に複数の通称が付いたもの", ""]
        for legal, names in multi.items():
            L.append(f"- {legal}: {'、'.join(names)}")
        L.append("")

    if segs.attrs.get("merged"):
        L += ["### 複数の路線が同じ道を通るため1つにまとめた区間", ""]
        L += [f"- {legal}（{route}）{a or '-'}〜{b or '-'}" for legal, route, a, b in segs.attrs["merged"]]
        L.append("")
    # 前回との差分
    L += ["## 前回との差分", ""]
    if prev is None:
        L += ["- 前回の出力なし（初回）", ""]
    else:
        old_rows = prev.assign(r=prev["routes"].str.split(";")).explode("r")
        old = old_rows.groupby("r")["length_km"].sum()
        new = by_route(segs).groupby("r")["length_km"].sum()
        added = sorted(set(new.index) - set(old.index))
        removed = sorted(set(old.index) - set(new.index))
        changed = [(r, old[r], new[r]) for r in sorted(set(old.index) & set(new.index))
                   if abs(new[r] - old[r]) > max(0.5, old[r] * ROUTE_CHANGE_WARN)]
        n_add = len(set(segs["seg_id"]) - set(prev["seg_id"]))
        n_del = len(set(prev["seg_id"]) - set(segs["seg_id"]))
        L += [f"- 区間: 増えた {n_add}、消えた {n_del}（消えた区間の引き継ぎ先は版の履歴に記録）",
              f"- 延長: {prev['length_km'].sum():,.1f} km → {seg_km:,.1f} km"]
        L += [f"- 増えた路線: {r}（{new[r]:.1f} km）" for r in added]
        L += [f"- 消えた路線: {r}（{old[r]:.1f} km）" for r in removed]
        L += [f"- 延長が変わった路線: {r} {a:.1f} → {b:.1f} km" for r, a, b in changed]
        L.append("")
    orphan = [k for k in (set(prev["seg_id"]) - set(segs["seg_id"]) if prev is not None else [])
              if k not in retired]
    if orphan:
        L += [f"- ⚠ 引き継ぎ先のない消えた区間: {len(orphan)}（記録が移らない）", ""]

    short = segs[segs.geometry.length < SHORT_SEGMENT_M]
    if len(short):
        L += ["## 短い区間（接合部の位置のずれの可能性）", ""]
        L += [f"- {r['route']} {r['from_name'] or '-'}〜{r['to_name'] or '-'}: {r.geometry.length:.0f} m"
              for _, r in short.iterrows()]
        L.append("")
    if warnings:
        L += ["## 警告", ""] + [f"- {w}" for w in warnings] + [""]

    L += ["## 路線の一覧", "", "| 通称 | 種別 | 区間 | km | 法定路線名 |", "|---|---|---:|---:|---|"]
    for name, g in by_route(segs).sort_values(["road_type", "r"]).groupby("r", sort=False):
        legal = sorted({n for ns in g["legal_names"] for n in ns})
        L.append(f"| {name} | {ROAD_TYPES[int(g['road_type'].min())]} | {len(g)} | "
                 f"{g['length_km'].sum():.1f} | {'・'.join(legal)} |")
    with open(os.path.join(BUILD, "expressway_report.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(L) + "\n")
    return errors


def main() -> int:
    warnings: list[str] = []
    osm_date = "不明"
    if os.path.exists(OSM_INFO):
        with open(OSM_INFO, encoding="utf-8") as f:
            osm_date = json.load(f).get("timestamp", "不明")
    prev = gpd.read_file(SEGMENTS) if os.path.exists(SEGMENTS) else None
    sec, jnt, segs = build(warnings)
    version = data_version(segs["seg_id"])
    errors = check_and_report(sec, jnt, segs, prev, {}, version, osm_date, warnings)
    if errors:
        for e in errors:
            print("検査に不合格: " + e, file=sys.stderr)
        print("出力・履歴は更新していない。data/build/expressway_report.md を確認する", file=sys.stderr)
        return 1
    versions = record_version(VERSIONS, version, {"n06": N06, "osm": osm_date})
    retired = update_retired(segs[["seg_id", "route", "geometry"]], SEGMENTS, RETIRED, version,
                             ["route"], RETIRE_BUFFER_M, RETIRE_MIN_OVERLAP_M)
    check_and_report(sec, jnt, segs, prev, retired, version, osm_date, warnings)
    write_outputs(sec, jnt, segs, version, versions, retired, osm_date)
    print(f"区間 {len(segs):,}・路線 {by_route(segs)['r'].nunique()}・{segs['length_km'].sum():,.1f} km（版 {version}）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
