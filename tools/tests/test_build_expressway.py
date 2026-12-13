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


def test_同じ道を重ねて持つ区間は1つにまとめ_名前の確かな路線だけに属する():
    a = dict(piece("S1", "中国縦貫", "x", "y", "中国道"), route="中国自動車道", name_from="osm",
             road_type=1, opened=1975)
    b = dict(piece("S0", "岡山米子線", "y", "x", None), route="米子自動車道", name_from="neighbor",
             road_type=1, opened=1990)  # JCT 間で中国道と重なる。名前は隣から補った
    c = dict(piece("S3", "別", "x", "y", "別"), route="別", name_from="osm", road_type=3, opened=2000)
    c["geometry"] = LineString([(0, 500), (2000, 500)])  # 同じ節点の間でも形が違えば別の道
    out, merged = bx.merge_same_roads([a, b, c])
    assert len(out) == 2 and len(merged) == 1
    assert out[0]["routes"] == ["中国自動車道"] and out[0]["legal_names"] == ["中国縦貫"]
    assert out[0]["rel_id"] == "S0"  # 区間IDの元は関係IDの順で決める（変わらないように）
    assert out[0]["opened"] == 1975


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


def test_国道番号は通称にせず_refから国道番号を取る():
    assert bx._osm_name("豊富バイパス;国道40号") == "豊富バイパス"
    assert bx._osm_name("国道40号") is None
    assert bx._national_numbers("E5;40") == (40,)
    assert bx._national_numbers("40;232") == (40, 232)
    assert bx._national_numbers("E1") == ()


def test_他の法定路線の通称は消す():
    def p(legal, name, length, na=None, nb=None):
        na, nb = na or f"{legal}{name}{length}a", nb or f"{legal}{name}{length}b"  # 重ならない区間は別の節点
        return dict(piece("S", legal, na, nb, name, length), na_name=na, nb_name=nb)
    ps = [p("第一東海", "東名", 5000),
          p("首都高3号", "首都高3号", 5000),
          p("首都高3号", "東名", 200),           # 首都高の端で東名の名前を拾った → 消す
          p("近畿名阪", "近畿道", 5000),
          p("近畿紀勢", "阪和道", 5000),
          p("近畿名阪", "阪和道", 1000),         # JCT の先の阪和道の名前を拾った → 消す
          p("宇佐別府道路", "宇佐別府道路", 1000),
          p("宇佐道路", "宇佐別府道路", 5000),    # 法定路線名と同じ名前は消さない
          p("尾道松江線", "山陰道", 3000, "j1", "j2"),
          p("山陰道", "山陰道", 3000, "j2", "j1"),   # 重なり区間は自分の通称の判定に数えない
          p("山陰道", "山陰道", 5000)]
    rejected = bx.reject_foreign_names(ps)
    assert sorted(r[3] for r in rejected) == ["山陰道", "東名", "阪和道"]
    assert ps[2]["osm_name"] is None and ps[5]["osm_name"] is None and ps[8]["osm_name"] is None
    assert ps[6]["osm_name"] == "宇佐別府道路" and ps[9]["osm_name"] == "山陰道"


def test_名前が割れたら_まっすぐ続く隣の名前で補う():
    ps = [piece("S", "東関東", "a", "b", "東関東道"),
          piece("S", "東関東", "b", "c", None, 300)]
    ps[0]["geometry"] = LineString([(-2000, 0), (0, 0)])      # b でまっすぐ続く
    ps[1]["geometry"] = LineString([(0, 0), (300, 0)])
    ps.append(piece("S", "東関東", "b", "x", "外環道"))
    ps[2]["geometry"] = LineString([(0, 0), (0, 2000)])       # b で直角に分かれる
    bx.fill_names(ps)
    assert ps[1]["osm_name"] == "東関東道"


def test_区間の指定は法定路線名と両端の名前で当てる_順は問わない():
    ps = [dict(piece("S", "鹿児島線", "j1", "j2", "長崎道"), na_name="鳥栖", nb_name="鳥栖JCT",
               osm_from="osm", national=()),
          dict(piece("S", "鹿児島線", "j2", "j3", "九州道"), na_name="鳥栖JCT", nb_name="久留米",
               osm_from="osm", national=())]
    ov = {"by_section": {"鹿児島線:鳥栖JCT〜鳥栖": {"name": "九州道", "national": [3], "reason": "テスト"}}}
    warnings = []
    bx.apply_overrides(ps, ov, warnings)
    assert [p["route"] for p in ps] == ["九州道", "九州道"]
    assert ps[0]["name_from"] == "overrides" and ps[0]["national"] == (3,)
    assert ps[1]["name_from"] == "osm" and not warnings


def test_重なる法定路線のどれの通称でもない名前でそろっていれば_その名前にする():
    a = dict(piece("S1", "伊勢線", "x", "y", None), route="名古屋第二環状", name_from="neighbor",
             rejected_name="伊勢湾岸道", road_type=1, opened=2002)
    b = dict(piece("S2", "名古屋神戸線", "y", "x", None), route="新名神", name_from="neighbor",
             rejected_name="伊勢湾岸道", road_type=1, opened=2002)
    out, merged = bx.merge_same_roads([a, b])
    assert out[0]["routes"] == ["伊勢湾岸道"] and out[0]["legal_names"] == ["伊勢線", "名古屋神戸線"]
    assert len(merged) == 1
