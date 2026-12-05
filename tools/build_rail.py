"""国土数値情報 N02（鉄道）を駅間の区間に分け、N02 にない線（連絡線・廃線）を補って、アプリ用の路線網を作る。

入力:
  data/work/N02-24_RailroadSection.geojson, data/work/N02-24_Station.geojson
  data/supplement/rail_osm.geojson    … N02 にない連絡線（OpenStreetMap から。大崎支線など）
  data/supplement/rail_closed.geojson … N02 にない廃線（区間IDと形。分かる範囲で加える）
出力（data/build/）:
  rail_segments.geojson  … 区間（マスターデータ。現役線＋連絡線＋廃線）
  rail_stations.geojson  … 駅
  rail_report.md         … 変換レポート
  rail_graph.json        … アプリ用の路線網（区間IDの引き継ぎ表を含む）
履歴（git 管理。区間IDの引き継ぎに使う）:
  data/history/retired_segments.geojson … これまでに配った区間のうち、今はない区間の形と、なくなった版（retired_in）
  data/history/rail_versions.json       … これまでに作った区間データの版（古い順）

設計（docs/project-overview.md「廃線データ」）:
  - 区間には営業期間（opened / closed）と出典（source）を持たせる
  - 区間IDは出典に依存させない（事業者・路線・両端の駅名から作る）
  - 乗車記録はマスターデータと分けて持つ（記録は端末の中だけにあり、ここでは扱わない）

実行: scripts/data.sh python tools/build_rail.py
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import sys
from collections import defaultdict

import geopandas as gpd
import pandas as pd
import networkx as nx
import shapely
from pyproj import Geod, Transformer
from shapely import LineString, Point
from shapely.ops import substring

WORK = "data/work"
BUILD = "data/build"
HISTORY = "data/history/retired_segments.geojson"
VERSIONS = "data/history/rail_versions.json"
SUPPLEMENT = "data/supplement/rail_osm.geojson"  # N02 にない線（tools/build_osm_supplement.py が作る）
CLOSED = "data/supplement/rail_closed.geojson"  # N02 にない廃線
RETIRE_BUFFER_M = 30       # 消えた区間と今の区間を形で照らし合わせるときの幅
RETIRE_MIN_OVERLAP_M = 20  # これ未満の重なりは引き継ぎ先にしない
SOURCE = "N02-24"
METRIC = 6677  # 平面直角座標系（距離のしきい値の計算用）

CONNECT_M = 10          # 線の端点がこの距離以内で別の線に接していれば、つながっているとみなす
ENDPOINT_EPS_M = 0.5    # 相手の線の端からこの距離以内なら、相手の端点に合わせる
SNAP_TO_END_M = 30     # 駅が区間の端からこの距離以内なら、端点を駅とみなす
STATION_MAX_OFF_M = 150  # 駅が線路からこれ以上離れていたら警告
SAME_STATION_MAX_M = 1000  # 同じ名前の駅の間の区間を、駅の中とみなして除く長さの上限
STUB_MAX_M = 1500       # 終端駅の先に残る短い線（ホームの先端など）を捨てる長さ

# N02-24 で事業者名（N02_004）と路線名（N02_003）が入れ替わっている路線（正しい組み合わせ）
SWAPPED = [("えちぜん鉄道", "三国芦原線"), ("三岐鉄道", "近鉄連絡線")]

RAIL_TYPE = {  # N02_001 鉄道区分
    "11": "普通鉄道JR", "12": "普通鉄道", "13": "鋼索鉄道", "14": "懸垂式鉄道", "15": "跨座式鉄道",
    "16": "案内軌条式鉄道", "17": "無軌条鉄道", "21": "軌道", "22": "懸垂式モノレール",
    "23": "跨座式モノレール", "24": "案内軌条式", "25": "浮上式",
}
OPERATOR_TYPE = {"1": "JR新幹線", "2": "JR在来線", "3": "公営鉄道", "4": "民営鉄道", "5": "第三セクター"}

GEOD = Geod(ellps="GRS80")


def stable_id(prefix: str, *parts: str) -> str:
    return prefix + hashlib.sha1("|".join(parts).encode()).hexdigest()[:12]


def geod_km(geom_wgs: LineString) -> float:
    return round(GEOD.geometry_length(geom_wgs) / 1000, 3)


# ---------------------------------------------------------------- 区間分割
def connect_lines(lines: list[LineString]) -> list[LineString]:
    """線の端点を、近くにある別の線（端点または途中）に合わせてつなぐ。

    N02 では、支線の端点が本線の途中に接しているだけで点を共有していない箇所や、
    数mのすき間がある箇所がある。端点を相手の線上の点に動かし、相手の線をその点で分割する。
    """
    lines = [LineString(ln.coords) for ln in lines if ln.length > 0]
    tree = shapely.STRtree(lines)
    splits: dict[int, list[tuple[float, tuple]]] = defaultdict(list)
    new_coords = [list(ln.coords) for ln in lines]
    for i, ln in enumerate(lines):
        for end in (0, -1):
            e = Point(ln.coords[end])
            best = None
            for j in tree.query(e.buffer(CONNECT_M)):
                if j == i:
                    continue
                d = lines[j].distance(e)
                if d <= CONNECT_M and (best is None or d < best[0]):
                    best = (d, j)
            if best is None:
                continue
            j = best[1]
            other = lines[j]
            t = other.project(e)
            if t <= ENDPOINT_EPS_M:
                p = other.coords[0]
            elif t >= other.length - ENDPOINT_EPS_M:
                p = other.coords[-1]
            else:
                p = tuple(other.interpolate(t).coords[0])
                splits[j].append((t, p))
            new_coords[i][end] = p
    out = []
    for i, coords in enumerate(new_coords):
        ln = LineString(coords)
        if i not in splits:
            out.append(ln)
            continue
        # 分割点（相手の線上の点）で切る。切り口の座標は p をそのまま使う
        cuts = sorted(set(splits[i]))
        prev_t, prev_p = 0.0, coords[0]
        base = lines[i]
        for t, p in cuts:
            piece = substring(base, prev_t, t)
            pc = list(piece.coords)
            pc[0], pc[-1] = prev_p, p
            out.append(LineString(pc))
            prev_t, prev_p = t, p
        piece = substring(base, prev_t, base.length)
        pc = list(piece.coords)
        pc[0], pc[-1] = prev_p, coords[-1]
        out.append(LineString(pc))
    return [ln for ln in out if ln.length > 0]


class RouteGraph:
    """1路線分の線路網。駅で線を分割し、駅・分岐・終端の間を1区間とする。"""

    def __init__(self, lines: list[LineString], others: shapely.STRtree | None = None,
                 other_geoms=None):
        self.g = nx.MultiGraph()
        self.station_of: dict[tuple, str] = {}
        self.anchors: set[tuple] = set()  # 別の路線に接している端点（連絡線の端など）
        for ln in connect_lines(lines):
            self._add_edge(ln)
        if others is not None:
            for n in self.g.nodes:
                if self.g.degree(n) == 1:
                    p = Point(n)
                    idx = others.query(p.buffer(CONNECT_M))
                    if any(other_geoms[i].distance(p) <= CONNECT_M for i in idx):
                        self.anchors.add(n)

    def _fixed(self, n) -> bool:
        return n in self.station_of or n in self.anchors

    @staticmethod
    def key(xy) -> tuple:
        return (round(xy[0], 2), round(xy[1], 2))

    def _add_edge(self, ln: LineString):
        a, b = self.key(ln.coords[0]), self.key(ln.coords[-1])
        if a == b and ln.length < 1:
            return
        self.g.add_edge(a, b, geom=ln)

    def add_station(self, name: str, pt: Point) -> float:
        """駅を線路網に入れる。線路からの距離を返す。"""
        best = None
        for u, v, k, d in self.g.edges(keys=True, data=True):
            dist = d["geom"].distance(pt)
            if best is None or dist < best[0]:
                best = (dist, u, v, k)
        dist, u, v, k = best
        ln = self.g.edges[u, v, k]["geom"]
        t = ln.project(pt)
        start, end = self.key(ln.coords[0]), self.key(ln.coords[-1])
        if t <= SNAP_TO_END_M:
            node = start
        elif t >= ln.length - SNAP_TO_END_M:
            node = end
        else:
            p1, p2 = substring(ln, 0, t), substring(ln, t, ln.length)
            node = self.key(p1.coords[-1])
            self.g.remove_edge(u, v, k)
            self._add_edge(p1)
            self._add_edge(LineString([node, *p2.coords[1:]]) if self.key(p2.coords[0]) == node
                           else p2)
            p1_end = self.key(p1.coords[-1])
            if p1_end != self.key(p2.coords[0]):  # 丸め誤差でずれた場合はつなぐ
                self.g.add_edge(p1_end, self.key(p2.coords[0]), geom=LineString([p1.coords[-1], p2.coords[0]]))
        # 同じ点に別の駅がすでにある場合（極端に近い2駅）は先の駅を残す
        self.station_of.setdefault(node, name)
        return dist

    def segments(self) -> list[dict]:
        """駅・分岐の間を1区間にまとめる。

        旅客駅を通らない線（貨物ターミナルへの線、並行する別線など）は、乗りつぶしの対象外として除く。
          1. 駅のない行き止まりの線を取り除く
          2. 同じ2点を結ぶ並行した線は、一番短いものだけを残す
          3. 分岐でなくなった点（駅でない次数2の点）で前後の線をつなぐ
        変化がなくなるまで繰り返す。
        """
        g = self.g
        changed = True
        while changed:
            changed = False
            # 1. 行き止まりの除去
            leaves = [n for n in g.nodes if g.degree(n) == 1 and not self._fixed(n)]
            while leaves:
                g.remove_nodes_from(leaves)
                changed = True
                leaves = [n for n in g.nodes if g.degree(n) == 1 and not self._fixed(n)]
            g.remove_nodes_from([n for n in list(g.nodes) if g.degree(n) == 0])
            # 2. 並行した線と、駅の構内などにできる短い輪の除去
            for u, v, k, d in list(g.edges(keys=True, data=True)):
                if u == v and d["geom"].length < STUB_MAX_M:
                    g.remove_edge(u, v, k)
                    changed = True
            for u, v in {tuple(sorted((u, v))) for u, v in g.edges() if u != v}:
                if g.number_of_edges(u, v) > 1:
                    ks = sorted(g[u][v], key=lambda k: g.edges[u, v, k]["geom"].length)
                    for k in ks[1:]:
                        g.remove_edge(u, v, k)
                    changed = True
            # 3. 駅でない次数2の点で線をつなぐ
            for n in list(g.nodes):
                if self._fixed(n) or g.degree(n) != 2:
                    continue
                nbrs = list(g.edges(n, keys=True))
                if len(nbrs) != 2 or any(x == n for _, x, _ in nbrs):
                    continue  # 自己ループ
                (_, a, ka), (_, b, kb) = nbrs
                ca = self._oriented(a, n, ka)      # a → n
                cb = self._oriented(n, b, kb)      # n → b
                g.remove_edge(n, a, ka)
                g.remove_edge(n, b, kb)
                g.remove_node(n)
                g.add_edge(a, b, geom=LineString(ca + cb[1:]))
                changed = True
        return [{"from": u, "to": v, "geom": LineString(self._oriented(u, v, k))}
                for u, v, k in g.edges(keys=True)]

    def _oriented(self, a, b, k):
        ln = self.g.edges[a, b, k]["geom"]
        coords = list(ln.coords)
        if a == b:
            return coords
        return coords if self.key(coords[0]) == a else coords[::-1]


def build_segments(sec: gpd.GeoDataFrame, sta: gpd.GeoDataFrame, warnings: list[str]):
    segs, stations = [], []
    all_geoms = sec.geometry.values
    route_of = list(zip(sec["N02_004"], sec["N02_003"]))
    for (op, line), grp in sec.groupby(["N02_004", "N02_003"], sort=True):
        st = sta[(sta["N02_004"] == op) & (sta["N02_003"] == line)]

        def make(with_anchors: bool):
            if with_anchors:
                other_geoms = [g for g, r in zip(all_geoms, route_of) if r != (op, line)]
                rg = RouteGraph(list(grp.geometry), shapely.STRtree(other_geoms), other_geoms)
            else:
                rg = RouteGraph(list(grp.geometry))
            dists = []
            for _, s in st.iterrows():
                pt = s.geometry.interpolate(0.5, normalized=True)
                dists.append((s["N02_005"], rg.add_station(s["N02_005"], pt)))
            return rg, dists, rg.segments()

        # 通常は駅のない行き止まりを除く。連絡線など、それで路線がまるごと消える場合だけ、
        # 別の路線に接している端を残して作り直す
        rg, dists, route_segs = make(False)
        if not route_segs:
            rg, dists, route_segs = make(True)
            warnings.append(f"{op} {line}: 駅のある区間がないため、他路線との接続点を端として残した")
        for name, dist in dists:
            if dist > STATION_MAX_OFF_M:
                warnings.append(f"{op} {line} {name}: 線路から {dist:.0f}m 離れている")
        name_of = rg.station_of
        attrs = grp.iloc[0]
        count: dict[tuple, int] = defaultdict(int)
        for s in route_segs:
            a = name_of.get(s["from"]) or "（分岐・終端）"
            b = name_of.get(s["to"]) or "（分岐・終端）"
            # N02 では1つの路線に同じ名前の駅が2か所入っていることがあり（新宿、東京など）、
            # その間が駅の中の短い区間として残る。路線網では同じ駅として扱うので除く（Issue #5）
            if (name_of.get(s["from"]) is not None and a == b
                    and s["geom"].length < SAME_STATION_MAX_M):
                warnings.append(f"{op} {line} {a}: 同じ名前の駅の間の短い区間"
                                f"（{s['geom'].length:.0f}m）を除いた")
                continue
            if name_of.get(s["from"]) is None and name_of.get(s["to"]) is not None:
                s["from"], s["to"], a, b = s["to"], s["from"], b, a
                s["geom"] = LineString(list(s["geom"].coords)[::-1])
            pair = (op, line, *sorted([a, b]))
            count[pair] += 1
            segs.append({
                "seg_id": stable_id("seg_", *pair, str(count[pair])),
                "operator": op, "line": line,
                "from_station": name_of.get(s["from"]), "to_station": name_of.get(s["to"]),
                "rail_type": RAIL_TYPE.get(attrs["N02_001"], attrs["N02_001"]),
                "operator_type": OPERATOR_TYPE.get(attrs["N02_002"], attrs["N02_002"]),
                "opened": None, "closed": None, "source": SOURCE,
                # 路線の並び順に使う（N02 に路線コードはないので、路線内で一番小さい駅コード。おおむね北から南の順）
                "_route_code": st["N02_005c"].min() if len(st) else "",
                # 路線網の節点。駅は「事業者|路線|駅名」、分岐・終端は座標から作る
                "_graph_nodes": tuple(
                    f"{op}|{line}|{name_of[n]}" if n in name_of
                    else stable_id("jct_", op, line, f"{n[0]:.0f},{n[1]:.0f}")
                    for n in (s["from"], s["to"])),
                "geometry": s["geom"],
            })
        for _, s in st.iterrows():
            stations.append({
                "station_id": stable_id("sta_", op, line, s["N02_005"]),
                "name": s["N02_005"], "operator": op, "line": line,
                "group_code": s["N02_005g"], "source": SOURCE,
                "geometry": s.geometry.interpolate(0.5, normalized=True),
            })
    return segs, stations


def read_supplement() -> list[dict]:
    """N02 にない線（data/supplement/rail_osm.geojson）を区間にする。駅で分けず、1本を1区間とする。"""
    if not os.path.exists(SUPPLEMENT):
        return []
    sup = gpd.read_file(SUPPLEMENT).to_crs(METRIC)
    out = []
    for (op, line), grp in sup.groupby(["operator", "line"], sort=True):
        for i, (_, r) in enumerate(grp.iterrows()):
            out.append({
                "seg_id": stable_id("seg_", op, line, "osm", str(i + 1)),
                "operator": op, "line": line,
                "from_station": r["from_station"], "to_station": r["to_station"],
                "rail_type": "普通鉄道JR", "operator_type": "JR在来線",
                "opened": None, "closed": None, "source": "osm",
                "_route_code": "",
                # 両端の名前で節点を作る（範囲指定で駅として選べるように）
                "_graph_nodes": (f"{op}|{line}|{r['from_station']}", f"{op}|{line}|{r['to_station']}"),
                "geometry": r.geometry,
            })
    return out


def read_closed() -> list[dict]:
    """廃線（data/supplement/rail_closed.geojson）を区間にする。

    区間IDはファイルに書いたものを使う（端末の乗車記録が指しているIDを変えないため）。
    N02 にない廃線のほか、N02 にまだ入っているが廃止された区間も、N02 と同じ区間IDで書く
    （main で N02 側の同じ区間を除く）。
    両端の駅名（from_station / to_station）があれば、同じ路線の同じ駅名の区間とつながる。
    なければ、区間ごとに独立した節点になる。
    """
    if not os.path.exists(CLOSED):
        return []
    closed = gpd.read_file(CLOSED).to_crs(METRIC)
    # 属性は元の JSON から読む（geopandas は廃止日を日時として解釈して時刻を付け、
    # 一部の区間にしかない駅名を NaN にしてしまう）
    with open(CLOSED, encoding="utf-8") as f:
        props = {ft["properties"]["seg_id"]: ft["properties"] for ft in json.load(f)["features"]}
    out = []
    for _, r in closed.sort_values("seg_id").iterrows():
        p = props[r["seg_id"]]
        op, line = p["operator"], p["line"]
        a, b = p.get("from_station"), p.get("to_station")
        seg = {
            "seg_id": p["seg_id"], "operator": op, "line": line,
            "from_station": a, "to_station": b,
            "rail_type": None, "operator_type": None,
            "opened": None, "closed": p.get("closed") or "unknown", "source": "closed",
            "geometry": r.geometry,
        }
        if a and b:
            seg["_graph_nodes"] = (f"{op}|{line}|{a}", f"{op}|{line}|{b}")
        out.append(seg)
    return out


def rail_version(seg_ids) -> str:
    """区間データの版（区間IDの一覧から作る。区間が増減すると変わる）"""
    return hashlib.sha1("\n".join(sorted(seg_ids)).encode()).hexdigest()[:12]


def record_version(version: str) -> list[str]:
    """版の履歴に今回の版を加え、古い順の一覧を返す。

    アプリはバックアップを読み込むとき、書き出したときの版がこの一覧にあれば、
    その版の区間IDはすべて「今の区間」か「引き継ぎ表」のどちらかにあるはずだと判断できる
    （どちらにもないIDは壊れている）。
    """
    hist = {"versions": []}
    if os.path.exists(VERSIONS):
        with open(VERSIONS, encoding="utf-8") as f:
            hist = json.load(f)
    versions = [v["version"] for v in hist["versions"]]
    if not versions or versions[-1] != version:
        if version in versions:
            # 前の版と同じ区間の組に戻った。履歴は版の一覧として持てばよいので、重ねて加えない
            print(f"注意: 区間データが以前の版 {version} と同じに戻りました", file=sys.stderr)
        else:
            hist["versions"].append({"version": version})
            os.makedirs(os.path.dirname(VERSIONS), exist_ok=True)
            with open(VERSIONS, "w", encoding="utf-8") as f:
                json.dump(hist, f, ensure_ascii=False, indent=1)
                f.write("\n")
            versions.append(version)
    return versions


def update_retired(current: gpd.GeoDataFrame, version: str) -> dict[str, list[list]]:
    """区間IDの引き継ぎ表を作る（端末の乗車記録を、作り直したデータの区間に移すため）。

    前回の出力（data/build/rail_segments.geojson）にあって今回ない区間を履歴に加え、
    なくなった版（retired_in）として今回の版 version を記録する
    （版の記録を始める前に消えた区間は、記録を始めた版になる。「その版かそれより前」の意味）。
    履歴の区間ごとに、形が重なる今の区間と重なりの長さ（m）を返す: {古いID: [[新しいID, m], ...]}
    重なりは同じ路線の区間を優先し、同じ路線に重なる区間がないとき（路線名の変更など）だけ他の路線も見る。
    current は METRIC 座標系で、seg_id・operator・line を持つこと。
    """
    ids = set(current["seg_id"])
    frames = []
    if os.path.exists(HISTORY):
        frames.append(gpd.read_file(HISTORY).to_crs(METRIC))
    prev_path = os.path.join(BUILD, "rail_segments.geojson")
    if os.path.exists(prev_path):
        prev = gpd.read_file(prev_path).to_crs(METRIC)
        frames.append(prev[~prev["seg_id"].isin(ids)])
    if not frames:
        return {}
    for f in frames:
        if "retired_in" not in f.columns:
            f["retired_in"] = None
    hist = pd.concat([f[["seg_id", "operator", "line", "retired_in", "geometry"]] for f in frames])
    hist["retired_in"] = hist["retired_in"].fillna(version)
    hist = gpd.GeoDataFrame(hist, geometry="geometry", crs=METRIC)
    hist = hist[~hist["seg_id"].isin(ids)].drop_duplicates("seg_id").sort_values("seg_id")
    os.makedirs(os.path.dirname(HISTORY), exist_ok=True)
    out = hist.to_crs(4326)
    out["geometry"] = shapely.set_precision(out.geometry.values, 1e-5)
    out.to_file(HISTORY, driver="GeoJSON", layer_options={"RFC7946": "YES"})

    tree = shapely.STRtree(current.geometry.values)
    table: dict[str, list[list]] = {}
    for _, r in hist.iterrows():
        buf = r.geometry.buffer(RETIRE_BUFFER_M)
        cand = current.iloc[tree.query(buf, predicate="intersects")]
        same = cand[(cand["operator"] == r["operator"]) & (cand["line"] == r["line"])]
        hits = []
        for pool in (same, cand):
            hits = [[c["seg_id"], round(c.geometry.intersection(buf).length)]
                    for _, c in pool.iterrows()]
            hits = [h for h in hits if h[1] >= RETIRE_MIN_OVERLAP_M]
            if hits:
                break
        if hits:
            table[r["seg_id"]] = sorted(hits)
    return table


def write_graph(segs: list[dict], closed_segs: list[dict], km: dict[str, float],
                retired: dict[str, list[list]], version: str, versions: list[str]) -> None:
    """アプリで経路探索（駅を2つ指定してまとめて記録）と路線別の集計に使う路線網を書き出す。

    形式（容量を抑えるため配列で持つ）:
      routes:   [[事業者, 路線, 出典, 事業者種別, 路線コード], ...]
                （事業者種別: JR新幹線・JR在来線・公営鉄道・民営鉄道・第三セクター、廃線は空。
                  路線コード: 路線内で一番小さい N02 の駅コード、廃線は空）
      nodes:    [[駅名（分岐・終端は ""）, 経度, 緯度], ...]
      segments: [[seg_id, 路線の番号, 始点の番号, 終点の番号, km], ...]
      version:  区間IDの一覧から作る版（区間が変わると変わる。アプリが記録の引き継ぎを版ごとに1回行うのに使う）
      versions: これまでの版（古い順、今の版を含む。アプリがバックアップの区間IDを確かめるのに使う）
      retired:  {今はない区間のID: [[形が重なる今の区間のID, 重なりの長さ m], ...]}
                （アプリが古い区間IDの乗車記録を今の区間に移すのに使う）
    """
    routes: list[list[str]] = []
    route_idx: dict[tuple, int] = {}
    nodes: list[list] = []
    node_idx: dict[str, int] = {}
    out = []
    to_wgs = Transformer.from_crs(METRIC, 4326, always_xy=True)

    def node(key: str, name: str | None, xy) -> int:
        if key not in node_idx:
            node_idx[key] = len(nodes)
            lon, lat = to_wgs.transform(*xy)
            nodes.append([name or "", round(lon, 5), round(lat, 5)])
        return node_idx[key]

    for s in segs + closed_segs:
        rkey = (s["operator"], s["line"], s["source"])
        if rkey not in route_idx:
            route_idx[rkey] = len(routes)
            routes.append([*rkey, s["operator_type"] or "", s.get("_route_code", "")])
        coords = s["geometry"].coords
        if "_graph_nodes" in s:
            a = node(s["_graph_nodes"][0], s["from_station"], coords[0])
            b = node(s["_graph_nodes"][1], s["to_station"], coords[-1])
        else:  # 廃線は駅がないので、区間ごとに独立した節点にする
            a = node(s["seg_id"] + ":a", None, coords[0])
            b = node(s["seg_id"] + ":b", None, coords[-1])
        out.append([s["seg_id"], route_idx[rkey], a, b, km[s["seg_id"]]])
    with open(os.path.join(BUILD, "rail_graph.json"), "w", encoding="utf-8") as f:
        assert version == rail_version(s[0] for s in out)
        json.dump({"source": SOURCE, "version": version, "versions": versions,
                   "routes": routes, "nodes": nodes, "segments": out, "retired": retired},
                  f, ensure_ascii=False, separators=(",", ":"))


def main() -> int:
    warnings: list[str] = []
    sec = gpd.read_file(os.path.join(WORK, "N02-24_RailroadSection.geojson")).to_crs(METRIC)
    sta = gpd.read_file(os.path.join(WORK, "N02-24_Station.geojson")).to_crs(METRIC)
    # N02-24 の誤り: 事業者名と路線名が入れ替わっている区間がある
    for df in (sec, sta):
        for op, line in SWAPPED:
            m = (df["N02_004"] == line) & (df["N02_003"] == op)
            df.loc[m, ["N02_004", "N02_003"]] = [op, line]

    segs, stations = build_segments(sec, sta, warnings)
    # --- 廃線（N02 にない線と、N02 にまだあるが廃止された区間）---
    closed_segs = read_closed()
    closed_ids = {s["seg_id"] for s in closed_segs}
    moved = [s for s in segs if s["seg_id"] in closed_ids]
    if moved:
        # N02 にまだある廃止区間は、N02 側を除いて廃線の区間だけを使う（区間IDは同じ）
        segs = [s for s in segs if s["seg_id"] not in closed_ids]
        # その路線の駅のうち、現役の区間がなくなった駅は地図に出さない
        lines_moved = {(s["operator"], s["line"]) for s in moved}
        used = {(s["operator"], s["line"], n) for s in segs
                for n in (s["from_station"], s["to_station"]) if n}
        stations = [st for st in stations
                    if (st["operator"], st["line"]) not in lines_moved
                    or (st["operator"], st["line"], st["name"]) in used]
    seg_gdf = gpd.GeoDataFrame(segs, geometry="geometry", crs=METRIC)
    by_route: dict[tuple, list[dict]] = defaultdict(list)
    for s in segs:
        by_route[(s["operator"], s["line"])].append(s)

    # --- N02 にない線（OpenStreetMap から取り出した連絡線）を加える ---
    supplement_segs = read_supplement()

    # --- 書き出し ---
    os.makedirs(BUILD, exist_ok=True)
    all_segs = gpd.GeoDataFrame(
        [{k: v for k, v in s.items() if not k.startswith("_")} for s in segs + supplement_segs + closed_segs],
        geometry="geometry", crs=METRIC)
    # 前回の出力を上書きする前に、消えた区間の引き継ぎ表を作る
    version = rail_version(all_segs["seg_id"])
    retired = update_retired(all_segs, version)
    versions = record_version(version)
    all_segs = all_segs.to_crs(4326)
    all_segs["geometry"] = shapely.set_precision(all_segs.geometry.values, 1e-5)
    all_segs["length_km"] = [geod_km(g) for g in all_segs.geometry]
    all_segs.to_file(os.path.join(BUILD, "rail_segments.geojson"), driver="GeoJSON",
                     layer_options={"RFC7946": "YES"})
    st_gdf = gpd.GeoDataFrame(stations, geometry="geometry", crs=METRIC).to_crs(4326)
    st_gdf["geometry"] = shapely.set_precision(st_gdf.geometry.values, 1e-5)
    st_gdf.to_file(os.path.join(BUILD, "rail_stations.geojson"), driver="GeoJSON",
                   layer_options={"RFC7946": "YES"})
    # --- レポート ---
    km = dict(zip(all_segs["seg_id"], all_segs["length_km"]))
    write_graph(segs + supplement_segs, closed_segs, km, retired, version, versions)
    n02_km = sum(km[s["seg_id"]] for s in segs)
    lines = ["# 鉄道データ変換レポート", "",
             f"- N02 区間: {len(segs):,}（{len(by_route)} 路線、{n02_km:,.0f} km）",
             f"- 駅: {len(stations):,}",
             f"- 連絡線（OSM）: {len(supplement_segs)} 区間",
             f"- 廃線: {len(closed_segs)} 区間"
             f"（{sum(km[s['seg_id']] for s in closed_segs):,.0f} km、"
             f"うち N02 にまだある廃止区間 {len(moved)}）",
             f"- 区間IDの引き継ぎ表: {len(retired):,} 件（今はない区間 → 形が重なる今の区間）",
             f"- 区間データの版: {version}（履歴 {len(versions)} 版）", "",
             "## 廃線", ""]
    for s in closed_segs:
        between = f" {s['from_station']}～{s['to_station']}" if s["from_station"] else ""
        lines.append(f"- {s['operator']} {s['line']}{between}: {km[s['seg_id']]:.1f} km（{s['closed']}）")
    lines += ["", "## 警告", ""] + [f"- {w}" for w in warnings]
    with open(os.path.join(BUILD, "rail_report.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines[:7]))
    print(f"警告: {len(warnings)} 件")
    return 0


if __name__ == "__main__":
    sys.exit(main())
