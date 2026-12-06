"""tools/build_expressway.py・tools/segment_history.py の処理を小さな例で確かめる。

実行: scripts/data.sh python -m pytest -q tools/tests
"""
import os
import sys

import geopandas as gpd
from shapely import LineString, Point

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import build_expressway as bx  # noqa: E402
from segment_history import update_retired  # noqa: E402

CRS = bx.METRIC


def joints(*rows):
    """(rel_id, 名前, 種類, x, y) から接合部の表を作る"""
    g = gpd.GeoDataFrame(
        {"rel_id": [r[0] for r in rows], "name": [r[1] for r in rows], "kind": [r[2] for r in rows]},
        geometry=[Point(r[3], r[4]) for r in rows], crs=CRS)
    bx.merge_joints(g)
    return g


def sections(*rows):
    """(rel_id, 法定路線名, 座標列) から路線の表を作る"""
    return gpd.GeoDataFrame(
        {"rel_id": [r[0] for r in rows], "legal_name": [r[1] for r in rows],
         "road_type": [1] * len(rows), "opened": [2000] * len(rows), "source": ["test"] * len(rows)},
        geometry=[LineString(r[2]) for r in rows], crs=CRS)


def test_接合部で区間に切り_端点に近い接合部は端点に合わせる():
    j = joints(("A", "甲", 1, 0, 0), ("B", "乙", 1, 400, 2), ("C", "丙", 3, 997, 0))
    s = sections(("S1", "第一自動車道", [(0, 0), (1000, 0)]))
    pieces = bx.split_sections(s, j, [])
    assert [(p["a"], p["b"]) for p in pieces] == [(0, 1), (1, 2)]
    assert round(pieces[0]["geometry"].length) == 400
    assert round(pieces[1]["geometry"].length) == 600


def test_同じ場所の接合部は1つの節点にまとめ_JCTの名前を使う():
    j = joints(("I1", "東海", 1, 0, 0), ("J1", "東海JCT", 3, 0, 0.5), ("I2", "別", 1, 100, 0))
    assert list(j["node"]) == ["J:J1", "J:J1", "J:I2"]


def piece(rel, legal, na, nb, name, length=2000):
    return {"rel_id": rel, "legal_name": legal, "na": na, "nb": nb, "osm_name": name,
            "geometry": LineString([(0, 0), (length, 0)])}


def test_名前のない区間は隣から補い_短い切れ端は両隣に合わせる():
    ps = [piece("S", "第一", "a", "b", "東名"),
          piece("S", "第一", "b", "c", None),          # 上下線が離れていて名前が付かなかった
          piece("S", "第一", "c", "d", "首都高", 300),  # JCT 付近で隣の路線の名前を拾った
          piece("S", "第一", "d", "e", "東名"),
          piece("T", "第二", "e", "f", "名神")]       # 別の法定路線は見ない
    bx.fill_names(ps)
    assert [p["osm_name"] for p in ps] == ["東名", "東名", "東名", "東名", "名神"]
    assert [p["osm_from"] for p in ps][:3] == ["osm", "neighbor", "neighbor"]


def test_同じ道を重ねて持つ区間は1つにまとめ_両方の路線に属する():
    a = dict(piece("S1", "第一東海", "x", "y", "東名"), route="東名高速道路", road_type=1, opened=1969)
    b = dict(piece("S2", "中央西宮線", "y", "x", "東名"), route="名神高速道路", road_type=1, opened=1965)
    c = dict(piece("S3", "別", "x", "y", "別"), route="別", road_type=3, opened=2000)
    c["geometry"] = LineString([(0, 500), (2000, 500)])  # 同じ節点の間でも形が違えば別の道
    out, merged = bx.merge_same_roads([a, b, c])
    assert len(out) == 2 and len(merged) == 1
    assert out[0]["routes"] == ["名神高速道路", "東名高速道路"]
    assert out[0]["opened"] == 1965


def test_分かれた区間の記録は両方に引き継ぐ(tmp_path):
    prev = gpd.GeoDataFrame({"seg_id": ["old"], "route": ["東名"]},
                            geometry=[LineString([(0, 0), (1000, 0)])], crs=CRS)
    prev_path = str(tmp_path / "prev.geojson")
    prev.to_crs(4326).to_file(prev_path, driver="GeoJSON")
    cur = gpd.GeoDataFrame({"seg_id": ["n1", "n2"], "route": ["東名", "東名"]},
                           geometry=[LineString([(0, 0), (400, 0)]), LineString([(400, 0), (1000, 0)])],
                           crs=CRS)
    table = update_retired(cur, prev_path, str(tmp_path / "retired.geojson"), "v2", ["route"], 30, 20)
    assert [h[0] for h in table["old"]] == ["n1", "n2"]
