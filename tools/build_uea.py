"""UEA の都市圏定義と国土数値情報の行政区域（N03）から、アプリ用の都市圏データを作る。

入力（data/work/）:
  cities_map_2020.csv, group_definitions_2020.csv  … input/UEA_2020.zip から展開
  N03-21_210101.shp                                … 行政区域（2021-01-01 時点、2020年国勢調査の市町村に対応）
出力（data/build/）:
  uea2020_areas.geojson          … 都市圏ポリゴン
  uea2020_municipalities.geojson … 市町村ポリゴン（都市圏に属さない市町村も含む）
  uea2020_members.csv            … 都市圏と構成市町村の対応
  prefectures.geojson            … 都道府県ポリゴン（area_id は PREF:01〜PREF:47）
  prefectures.json               … 都道府県の一覧（アプリの一覧・統計用。形は含めない）

実行: scripts/data.sh python tools/build_uea.py [--tolerance 0.0005]
"""
from __future__ import annotations

import argparse
import csv
import json
import os
import re
import sys

import geopandas as gpd
import shapely

VERSION = "UEA2020"
WORK = "data/work"
BUILD = "data/build"
# 北方領土の6村（色丹村・泊村・留夜別村・留別村・紗那村・蘂取村）。国勢調査・UEA の対象外
NORTHERN_TERRITORIES = {"01695", "01696", "01697", "01698", "01699", "01700"}
# 歯舞群島は根室市（01223）の一部として N03 に入っているが、北方領土で国勢調査の対象外なので除く。
# 納沙布岬（東経 145.817 度）より東にある根室市の部分が歯舞群島（貝殻島は東経 145.85 度付近）
NEMURO = "01223"
HABOMAI_WEST_LON = 145.83


def read_csv(name: str) -> list[dict]:
    with open(os.path.join(WORK, name), encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


EQUAL_AREA = 6933  # 面積計算用の正積図法（m²）
MIN_HOLE_M2 = 10_000  # これより小さい穴は境界のすき間とみなして埋める
MIN_PART_M2 = 1_000   # これより小さい破片は捨てる


def clean(gs: gpd.GeoSeries) -> gpd.GeoSeries:
    """ポリゴン以外を取り除き、小さな穴と破片を消す。"""
    crs = gs.crs
    projected = gs.to_crs(EQUAL_AREA)

    def fix(geom):
        polys = [p for p in shapely.get_parts(shapely.get_parts(shapely.make_valid(geom)))
                 if p.geom_type == "Polygon"]
        kept = []
        for p in polys:
            holes = [r for r in p.interiors if shapely.Polygon(r).area >= MIN_HOLE_M2]
            p = shapely.Polygon(p.exterior, holes)
            if p.area >= MIN_PART_M2:
                kept.append(p)
        return shapely.MultiPolygon(kept) if len(kept) > 1 else (kept[0] if kept else shapely.Polygon())

    return gpd.GeoSeries([fix(g) for g in projected], index=gs.index, crs=EQUAL_AREA).to_crs(crs)


def finalize(gdf: gpd.GeoDataFrame) -> gpd.GeoDataFrame:
    """WGS84 に変換し、座標を約1m（1e-5度）の格子に丸めたうえでポリゴンだけを残す。

    書き出し時に丸めると、細い部分が線につぶれて GeometryCollection になるため、ここで先に丸める。
    """
    out = gdf.to_crs(4326)
    snapped = shapely.set_precision(out.geometry.values, 1e-5)

    def polys_only(geom):
        polys = [p for p in shapely.get_parts(shapely.get_parts(geom)) if p.geom_type == "Polygon"]
        return shapely.MultiPolygon(polys) if len(polys) > 1 else (polys[0] if polys else shapely.Polygon())

    out["geometry"] = [polys_only(g) for g in snapped]
    return out


# 表示名の補正（代表市町村名から機械的に作った名前を上書きする）
SHORT_NAME_OVERRIDES = {
    "13100": "東京",  # 特別区部
}


def short_name(rep_code: str, rep_name: str) -> str:
    """都市圏の表示名（「都市圏」を付ける前の部分）。

    代表市町村名から郡名と末尾の「市・町・村」を外す（例: 邑楽郡大泉町 → 大泉、四日市市 → 四日市）。
    アプリでは「◯◯都市圏」と表示する。
    """
    if rep_code in SHORT_NAME_OVERRIDES:
        return SHORT_NAME_OVERRIDES[rep_code]
    # 郡名を外すのは「◯◯郡△△町／村」だけ（郡山市・蒲郡市のように市名に「郡」を含む場合は外さない）
    m = re.fullmatch(r".+?郡(.+[町村])", rep_name)
    name = m.group(1) if m else rep_name
    return name[:-1] if name[-1] in "市町村" else name


def write_area_index(areas_wgs: gpd.GeoDataFrame, in_area: gpd.GeoDataFrame) -> None:
    """アプリの一覧・検索・統計用に、都市圏の属性だけを JSON で書き出す（形は含めない）。

    pref は代表市町村の都道府県コード、prefs は構成市町村の都道府県コード（県境をまたぐ都市圏用）。
    bbox は [西, 南, 東, 北]（地図をその都市圏に合わせるため）。
    """
    prefs = in_area.groupby("area_id")["code"].apply(lambda cs: sorted({c[:2] for c in cs}))
    rows = []
    for _, r in areas_wgs.sort_values("rep_code").iterrows():
        w, s_, e, n = r.geometry.bounds
        rows.append({
            "area_id": r["area_id"], "short_name": r["short_name"], "class": r["class"],
            "rep_name": r["rep_name"], "center_names": r["center_names"],
            "member_count": int(r["member_count"]), "pref": r["rep_code"][:2],
            "prefs": prefs[r["area_id"]], "bbox": [round(v, 4) for v in (w, s_, e, n)],
        })
    with open(os.path.join(BUILD, "uea2020_areas.json"), "w", encoding="utf-8") as f:
        json.dump({"version": VERSION, "areas": rows}, f, ensure_ascii=False, separators=(",", ":"))


def write_prefectures(muni: gpd.GeoDataFrame, pref_names: dict[str, str]) -> int:
    """都道府県のポリゴンと一覧を書き出す。

    単純化した後の市町村をまとめて作るので、都市圏・市町村の境界と県境がずれない。
    area_id は PREF:01〜PREF:47（都道府県コード）。都道府県の記録は都市圏とは別に持つが、
    アプリでは同じ記録の表に入れるので、都市圏の area_id（UEA2020:…）と同じ形にしている。
    """
    pref = muni.assign(pref=muni["code"].str[:2]).dissolve(by="pref").reset_index()[["pref", "geometry"]]
    pref["geometry"] = clean(pref.geometry)
    pref["area_id"] = "PREF:" + pref["pref"]
    pref["name"] = [pref_names[c] for c in pref["pref"]]
    label = pref.geometry.representative_point()
    pref["label_lon"] = label.x.round(5)
    pref["label_lat"] = label.y.round(5)
    pref_wgs = finalize(pref[["area_id", "pref", "name", "label_lon", "label_lat", "geometry"]])
    pref_wgs.to_file(os.path.join(BUILD, "prefectures.geojson"), driver="GeoJSON",
                     layer_options={"RFC7946": "YES"})
    # 地図を合わせる範囲は、離島の多くを除いて計算する（東京都に南鳥島・沖ノ鳥島まで入ると
    # 太平洋ばかりが映る）。いちばん大きな部分の 5% 以上の面積がある部分だけを使う
    parts_area = pref_wgs.to_crs(EQUAL_AREA).geometry
    rows = []
    for i, r in pref_wgs.sort_values("pref").iterrows():
        parts = list(shapely.get_parts(r.geometry))
        areas_m2 = [p.area for p in shapely.get_parts(parts_area[i])]
        big = [p for p, a in zip(parts, areas_m2) if a >= max(areas_m2) * 0.05]
        w, s_, e, n = shapely.MultiPolygon(big).bounds
        rows.append({"area_id": r["area_id"], "code": r["pref"], "name": r["name"],
                     "bbox": [round(v, 4) for v in (w, s_, e, n)]})
    with open(os.path.join(BUILD, "prefectures.json"), "w", encoding="utf-8") as f:
        json.dump({"prefectures": rows}, f, ensure_ascii=False, separators=(",", ":"))
    return len(rows)


def to_uea_code(code: str, known: set[str]) -> str | None:
    """N03 の市区町村コードを UEA の市町村コードに変換する。

    UEA は政令指定都市を市全体（例: 札幌市 01100）、東京23区を特別区部 13100 にまとめている。
    N03 は区ごと（例: 札幌市中央区 01101、千代田区 13101）なので、市のコードに寄せる。
    """
    for cand in (code, code[:4] + "0", code[:3] + "00"):
        if cand in known:
            return cand
    return None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tolerance", type=float, default=0.0005,
                    help="形の単純化の強さ（度単位。0.0005 ≒ 50m）")
    args = ap.parse_args()

    cities = read_csv("cities_map_2020.csv")
    groups = read_csv("group_definitions_2020.csv")
    known = {r["市区町村コード"] for r in cities}

    # --- 行政区域を市町村単位にまとめる ---
    n03 = gpd.read_file(os.path.join(WORK, "N03-21_210101.shp"), encoding="cp932")
    n03 = n03[n03["N03_007"].notna()].copy()  # 所属未定地を除く
    n03 = n03[~n03["N03_007"].isin(NORTHERN_TERRITORIES)]  # 国勢調査の対象外
    habomai = (n03["N03_007"] == NEMURO) & (n03.geometry.representative_point().x > HABOMAI_WEST_LON)
    print(f"歯舞群島として除く根室市の部分: {int(habomai.sum())}")
    n03 = n03[~habomai]
    n03["code"] = [to_uea_code(c, known) for c in n03["N03_007"]]
    unmatched = sorted(set(n03.loc[n03["code"].isna(), "N03_007"]))
    if unmatched:
        print(f"UEA に対応しない N03 コード: {unmatched}", file=sys.stderr)
        return 1
    # 都道府県名（N03_001）。市町村コードの頭2桁が都道府県コード
    pref_names = dict(zip(n03["N03_007"].str[:2], n03["N03_001"]))
    muni = n03.dissolve(by="code").reset_index()[["code", "geometry"]]
    muni["geometry"] = clean(muni.geometry)
    missing = known - set(muni["code"])
    if missing:
        print(f"ポリゴンがない UEA 市町村: {sorted(missing)}", file=sys.stderr)
        return 1

    # 隣どうしの境界がずれないよう、市町村全体を1つの面の集まり（カバレッジ）として単純化する
    before = shapely.get_num_coordinates(muni.geometry.values).sum()
    muni["geometry"] = shapely.coverage_simplify(muni.geometry.values, args.tolerance)
    muni["geometry"] = clean(muni.geometry)
    after = shapely.get_num_coordinates(muni.geometry.values).sum()

    attrs = {r["市区町村コード"]: r for r in cities}
    muni["name"] = [attrs[c]["地域名称"] for c in muni["code"]]
    muni["area_id"] = [f"{VERSION}:{attrs[c]['中心市町村コード']}" if attrs[c]["中心市町村コード"] else None
                       for c in muni["code"]]
    centers = {r["構成都市コード"] for r in groups}
    muni["is_center"] = muni["code"].isin(centers)

    # --- 都市圏ポリゴン ---
    area_info: dict[str, dict] = {}
    for r in groups:
        aid = f"{VERSION}:{r['中心都市グループ代表コード']}"
        info = area_info.setdefault(aid, {
            "area_id": aid,
            "version": VERSION,
            "rep_code": r["中心都市グループ代表コード"],
            "name": r["中心都市グループ名"],
            "class": r["分類"],
            "centers": [],
        })
        info["centers"].append(r["構成都市名"])
    in_area = muni[muni["area_id"].notna()]
    areas = in_area.dissolve(by="area_id", aggfunc={"code": "count"}).reset_index()
    areas = areas.rename(columns={"code": "member_count"})
    areas["geometry"] = clean(areas.geometry)
    for key in ("version", "rep_code", "name", "class"):
        areas[key] = [area_info[a][key] for a in areas["area_id"]]
    areas["rep_name"] = [attrs[area_info[a]["rep_code"]]["地域名称"] for a in areas["area_id"]]
    areas["short_name"] = [short_name(c, n) for c, n in zip(areas["rep_code"], areas["rep_name"])]
    dup = areas["short_name"][areas["short_name"].duplicated()].tolist()
    if dup:
        print(f"表示名が重複しています: {dup}", file=sys.stderr)
        return 1
    areas["center_names"] = ["・".join(area_info[a]["centers"]) for a in areas["area_id"]]
    # ラベルを置く位置（ポリゴンの内部に必ず入る点）
    label = areas.geometry.representative_point()
    areas["label_lon"] = label.x.round(5)
    areas["label_lat"] = label.y.round(5)

    # --- 書き出し ---
    os.makedirs(BUILD, exist_ok=True)
    opts = {"RFC7946": "YES"}
    areas_out = areas[["area_id", "version", "rep_code", "rep_name", "short_name", "name", "class",
                       "center_names", "member_count", "label_lon", "label_lat", "geometry"]]
    areas_wgs = finalize(areas_out)
    areas_wgs.to_file(os.path.join(BUILD, "uea2020_areas.geojson"),
                      driver="GeoJSON", layer_options=opts)
    write_area_index(areas_wgs, in_area)
    finalize(muni[["code", "name", "area_id", "is_center", "geometry"]]).to_file(
        os.path.join(BUILD, "uea2020_municipalities.geojson"), driver="GeoJSON", layer_options=opts)
    with open(os.path.join(BUILD, "uea2020_members.csv"), "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(["area_id", "muni_code", "muni_name", "is_center"])
        for _, r in in_area.sort_values(["area_id", "code"]).iterrows():
            w.writerow([r["area_id"], r["code"], r["name"], int(r["is_center"])])

    n_pref = write_prefectures(muni, pref_names)
    if n_pref != 47:
        print(f"都道府県が {n_pref} あります（47 のはず）", file=sys.stderr)
        return 1

    def size(name: str) -> str:
        return f"{os.path.getsize(os.path.join(BUILD, name)) / 1e6:.1f}MB"

    print(f"市町村: {len(muni)}（うち都市圏内 {len(in_area)}）")
    print(f"都市圏: {len(areas)}（{areas['class'].value_counts().to_dict()}）")
    print(f"頂点数: {before:,} → {after:,}（tolerance={args.tolerance}）")
    print(f"出力: areas {size('uea2020_areas.geojson')}, "
          f"municipalities {size('uea2020_municipalities.geojson')}, "
          f"prefectures {size('prefectures.geojson')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
