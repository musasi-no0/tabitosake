"""区間データの版と、区間IDの引き継ぎ表を扱う（鉄道・高速道路などで共通）。

区間データを作り直すと、区間が分かれたり消えたりして区間IDが変わることがある。
端末の記録を今の区間に移せるよう、次の2つを git 管理の履歴に残す。
  - 版の履歴（versions.json）: これまでに作った区間データの版（古い順）
  - 消えた区間（retired.geojson）: これまでに配った区間のうち、今はない区間の形と、なくなった版
引き継ぎ表は、消えた区間と今の区間の形の重なりから毎回自動で作る（手で書かない）。

使い方は tools/build_expressway.py を参照。鉄道（tools/build_rail.py）は同じ処理を個別に持っている。
"""
from __future__ import annotations

import hashlib
import json
import os
import sys

import geopandas as gpd
import pandas as pd
import shapely


def data_version(seg_ids) -> str:
    """区間データの版（区間IDの一覧から作る。区間が増減すると変わる）"""
    return hashlib.sha1("\n".join(sorted(seg_ids)).encode()).hexdigest()[:12]


def stable_id(prefix: str, *parts: str) -> str:
    return prefix + hashlib.sha1("|".join(parts).encode()).hexdigest()[:12]


def record_version(path: str, version: str, note: dict | None = None) -> list[str]:
    """版の履歴に今回の版を加え、古い順の一覧を返す。

    アプリはバックアップを読み込むとき、書き出したときの版がこの一覧にあれば、
    その版の区間IDはすべて「今の区間」か「引き継ぎ表」のどちらかにあるはずだと判断できる。
    note は版に添える情報（元データの時点など）。
    """
    hist = {"versions": []}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            hist = json.load(f)
    versions = [v["version"] for v in hist["versions"]]
    if versions and versions[-1] == version:
        return versions
    if version in versions:
        # 前の版と同じ区間の組に戻った。履歴は版の一覧として持てばよいので、重ねて加えない
        print(f"注意: 区間データが以前の版 {version} と同じに戻りました", file=sys.stderr)
        return versions
    hist["versions"].append({"version": version, **(note or {})})
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(hist, f, ensure_ascii=False, indent=1)
        f.write("\n")
    return versions + [version]


def update_retired(current: gpd.GeoDataFrame, prev_path: str, history_path: str,
                   version: str, keys: list[str], buffer_m: float,
                   min_overlap_m: float) -> dict[str, list[list]]:
    """区間IDの引き継ぎ表を作る。

    前回の出力（prev_path）にあって今回ない区間を履歴（history_path）に加え、なくなった版
    （retired_in）として今回の版を記録する。履歴の区間ごとに、形が重なる今の区間と重なりの
    長さ（m）を返す: {古いID: [[新しいID, m], ...]}
    重なりは keys（路線名など）が同じ区間を優先し、同じ区間に重ならないときだけ他も見る。
    current はメートル単位の座標系で、seg_id と keys の列を持つこと。
    """
    crs = current.crs
    ids = set(current["seg_id"])
    frames = []
    if os.path.exists(history_path):
        frames.append(gpd.read_file(history_path).to_crs(crs))
    if os.path.exists(prev_path):
        prev = gpd.read_file(prev_path).to_crs(crs)
        frames.append(prev[~prev["seg_id"].isin(ids)])
    if not frames:
        return {}
    for f in frames:
        if "retired_in" not in f.columns:
            f["retired_in"] = None
    cols = ["seg_id", *keys, "retired_in", "geometry"]
    hist = pd.concat([f[cols] for f in frames])
    hist["retired_in"] = hist["retired_in"].fillna(version)
    hist = gpd.GeoDataFrame(hist, geometry="geometry", crs=crs)
    hist = hist[~hist["seg_id"].isin(ids)].drop_duplicates("seg_id").sort_values("seg_id")
    if len(hist):
        os.makedirs(os.path.dirname(history_path), exist_ok=True)
        out = hist.to_crs(4326)
        out["geometry"] = shapely.set_precision(out.geometry.values, 1e-5)
        out.to_file(history_path, driver="GeoJSON", layer_options={"RFC7946": "YES"})

    tree = shapely.STRtree(current.geometry.values)
    table: dict[str, list[list]] = {}
    for _, r in hist.iterrows():
        buf = r.geometry.buffer(buffer_m)
        cand = current.iloc[tree.query(buf, predicate="intersects")]
        same = cand
        for k in keys:
            same = same[same[k] == r[k]]
        hits: list[list] = []
        for pool in (same, cand):
            hits = [[c["seg_id"], round(c.geometry.intersection(buf).length)]
                    for _, c in pool.iterrows()]
            hits = [h for h in hits if h[1] >= min_overlap_m]
            if hits:
                break
        if hits:
            table[r["seg_id"]] = sorted(hits)
    return table
