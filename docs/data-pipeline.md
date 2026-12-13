# データ加工の手順

最終更新: 2026-11-27

アプリに同梱するデータは、PC 側のスクリプトで作る。ツールはすべて podman のコンテナで動かす（開発環境が Bazzite のため、ホストにはパッケージを入れない）。

## 準備

```bash
# データ加工用イメージ（Python・geopandas・tippecanoe）を作る
podman build -t appdev-data containers/data
```

`scripts/data.sh <コマンド>` で、プロジェクトを `/work` にマウントしたコンテナの中でコマンドを実行できる。

## 元データ

| ファイル | 置き場所 | 入手先 |
|---|---|---|
| UEA_2020.zip | `data/raw/` | 東京大学 CSIS 都市雇用圏 |
| N03-20210101_GML.zip（行政区域） | `data/raw/` | 国土数値情報。2020年国勢調査の市町村に合わせて 2021-01-01 版を使う |
| N02-24_GML.zip（鉄道） | `data/raw/` | 国土数値情報 2024年版 |

`data/raw/`・`data/work/`・`data/build/` は git の管理外。個人の記録は扱わない（記録は端末の DB だけにあり、移すときはアプリのバックアップを使う）。

## 手順

1. 元データの展開（`data/work/` に、N03 の Shapefile、N02 の GeoJSON、UEA の CSV を展開）
2. 都市圏ポリゴンを作る
   ```bash
   scripts/data.sh python tools/build_uea.py --tolerance 0.0002
   ```
   - 政令指定都市の区と東京23区を、UEA の市コード（例: 01100、13100）にまとめる
   - 北方領土の6村は除外する（国勢調査の対象外）。根室市の一部として入っている歯舞群島（納沙布岬より東の島）も同じ理由で除く
   - 境界のすき間でできる1ha未満の穴と1,000㎡未満の破片を消す
   - 隣どうしの境界がずれないよう、市町村全体をまとめて単純化する（`shapely.coverage_simplify`）
3. ベクトルタイルを作る（アプリに同梱。約9MB）
   ```bash
   scripts/data.sh tippecanoe -q --force -o data/build/uea2020.pmtiles -n UEA2020 \
     -A "都市雇用圏: 東京大学CSIS / 行政区域: 国土数値情報（国土交通省）" \
     -Z3 -z10 --detect-shared-borders \
     -L areas:data/build/uea2020_areas.geojson \
     -L municipalities:data/build/uea2020_municipalities.geojson \
     -L prefectures:data/build/prefectures.geojson
   ```
   - `prefectures` 層は都道府県（`area_id` は `PREF:01`〜`PREF:47`）。単純化した後の市町村をまとめて作るので、都市圏・市町村の境界と県境がずれない。一覧は `prefectures.json`（地図を合わせる範囲 `bbox` は、いちばん大きな部分の 5% 未満の離島を除いて計算する）
   - 最大ズームは10。それより拡大したときはズーム10のデータを引き伸ばして表示する
4. 鉄道の区間データを作る
   ```bash
   scripts/data.sh python tools/build_rail.py
   ```
   - N02 の路線ごとに線路網を作り、駅で分割して「駅と駅（または分岐）の間」を1区間にする
   - 支線の端が本線の途中に接しているだけの箇所や、数mのすき間をつなぐ
   - 旅客駅を通らない線（貨物ターミナルへの線、並行する別線、駅構内の短い輪）は除く。ただし連絡線のように、除くと路線がまるごと消える場合は残す
   - 1つの路線に同じ名前の駅が2か所あるとき（新宿、東京など8か所）、その間の 1km 未満の区間は駅の中とみなして除く。路線網では同じ名前の駅を1つの節点として扱うので、つながりは変わらない
   - 駅を通らない並行の線（山手貨物線、梅田貨物線（うめきた）、横須賀線の地下線など）は残す。N02 では旅客線か貨物線かを区別できず、自動で除くと旅客列車の走る線まで消えるため（2026-11-23 に試して取りやめた）。アプリでは分岐に「○○付近の分岐」と近くの駅名を添える
   - **区間IDの引き継ぎ:** 前回の出力（`data/build/rail_segments.geojson`）にあって今回ない区間を `data/history/retired_segments.geojson`（git 管理）にためる。その区間ごとに形が重なる今の区間を探し、引き継ぎ表として `rail_graph.json` の `retired` に入れる。アプリは区間データの版（`version`）が変わったときの起動時と、バックアップの読み込み直後に、古いIDの乗車記録を今の区間に移す（重なりが区間の長さの半分以上なら乗車済み）。古いIDの記録は消さずに残すので、同じ区間が後の版で戻ってきても記録が戻る
   - **版の履歴:** 区間データの版を `data/history/rail_versions.json`（git 管理）に古い順にためて、`rail_graph.json` の `versions` に入れる。消えた区間には、なくなった版を `retired_in` として記録する（記録を始める前に消えた区間は、記録を始めた版 `6b397e8ab48f`）。アプリはバックアップを読み込むとき、書き出したときの版がこの履歴にあれば、今の区間にも引き継ぎ表にもない区間IDを壊れたIDとして除く
   - そのため、**アプリを配ったあとに作り直すときは、前回の `data/build/rail_segments.geojson` を消さずに実行する**
   - N02-24 で事業者名と路線名が入れ替わっている2路線を補正する
   - N02 にない廃線（BRT 転換区間を含む）は `data/supplement/rail_closed.geojson`（git 管理）から、出典 `closed` の区間として加える。区間IDはファイルに書いたものを使う（PoC で旧記録の線から取り出した8区間と、OSM から作ったふるさと銀河線。わかる範囲で加えていく）
   - N02 にまだあるが廃止された区間も、N02 と同じ区間IDで `rail_closed.geojson` に書く（4d）。N02 に同じ区間IDがあれば N02 側を除いて廃線として扱い、その路線で現役の区間がなくなった駅は地図に出さない
   - 廃線の区間に両端の駅名（`from_station` / `to_station`）があれば、同じ路線の同じ駅名の区間とつながる。ないものは区間ごとに独立する
   - 結果は `data/build/rail_report.md`
4b. N02 にない連絡線を OpenStreetMap から補う（湘南新宿ラインが通る大崎支線、駒込付近から東北貨物線への山手貨物線の連絡線）
   ```bash
   mkdir -p data/raw/osm
   curl -sS -o data/raw/osm/connectors.json --data-urlencode \
     'data=[out:json][timeout:60];(way["railway"="rail"](35.595,139.715,35.630,139.745);way["railway"="rail"](35.728,139.735,35.760,139.765););out tags geom;' \
     https://overpass-api.de/api/interpreter
   scripts/data.sh python -I tools/build_osm_supplement.py
   ```
   - OSM の線のうち N02 の線から 25m 以上離れている部分を取り出し、`data/supplement/rail_osm.geojson`（git 管理）に書き出す。4 の `build_rail.py` が出典 `osm` の区間として加える
   - 補う線は `tools/build_osm_supplement.py` の `TARGETS` に書く。OSM のデータは ODbL なので、地図に「© OpenStreetMap contributors」を表示する
4c. N02 にも旧記録にもない廃線の形を、OpenStreetMap の廃線跡から作る（今はちほく高原鉄道 ふるさと銀河線 池田～北見）
   ```bash
   mkdir -p data/raw/osm/chihoku
   curl -sS -A "data-pipeline-script/1.0" -o data/raw/osm/chihoku/ways.json --data-urlencode \
     'data=[out:json][timeout:60];(way["railway"]["name"~"銀河|池北"](42.8,143.3,43.9,144.0););out tags geom;' \
     https://overpass-api.de/api/interpreter
   scripts/data.sh python -I tools/build_closed_osm.py
   ```
   - 廃線跡は駅の構内などで途切れているので、起点の駅に近い端から近い端を順にたどって1本につなぐ（1.5km より離れた切れ端は使わない）。結果を `data/supplement/rail_closed.geojson` に加える（同じ区間IDは置き換える）
   - 区間IDは事業者・路線・`closed`・番号から作る。加える廃線は `tools/build_closed_osm.py` の `TARGETS` に書く
   - Overpass API は User-Agent がないと 406 を返すことがある
   - 区間が増えるので区間データの版が変わる（前の版は版の履歴に残るので、前の版のバックアップも読める）
4d. N02 にまだあるが廃止された区間を廃線に移す（今は留萌線 深川～石狩沼田、2026-04-01 廃止）
   ```bash
   scripts/data.sh python -I tools/build_closed_n02.py   # 前回の data/build/rail_segments.geojson から区間を探す
   scripts/build-rail.sh
   ```
   - 移す区間は `tools/build_closed_n02.py` の `TARGETS`（事業者・路線・両端の駅・廃止日）に書く。区間ID・駅名・形ごと `rail_closed.geojson` に書くので、後の N02 の版で区間が消えても乗車記録はそのまま使える
   - 区間IDは変えないので、区間データの版は変わらない
   - N02 を新しい版にしたら、その版で消えた区間を `TARGETS` から外してよい（形は `rail_closed.geojson` に残る）
5. 鉄道のベクトルタイルを作る（約8MB）
   - 4b・4・5 とアプリへのコピーは `scripts/build-rail.sh` でまとめて行える（OSM の取得は除く）。路線網とタイルの片方だけを作り直すと、地図に描かれた区間をアプリが知らずタップできなくなるので、必ず一緒に作る
   ```bash
   scripts/data.sh tippecanoe -q --force -o data/build/rail.pmtiles -n rail \
     -A "鉄道: 国土数値情報（国土交通省）" -Z3 -z12 \
     -L segments:data/build/rail_segments.geojson -L stations:data/build/rail_stations.geojson
   ```

6. 高速道路の区間データとタイルを作る（設計は [高速道路の走破](expressway-design.md)）
   ```bash
   scripts/build-expressway.sh            # 手元の元データで作り直す（30秒ほど）
   scripts/build-expressway.sh --fetch    # 国土数値情報 N06 と OSM の日本全体（Geofabrik、約2.6GB）を取り直してから作り直す
   ```
   - 元データ: `data/raw/N06-25_GML.zip`（zip のまま読む）、`data/raw/osm/geofabrik/japan-latest.osm.pbf`（通称を付けるためだけに使う。md5 を確かめる）
   - 検査に通らなければ止まり、出力・履歴を更新しない。結果と前回との差分は `data/build/expressway_report.md`
   - 手直しは `data/supplement/expressway_overrides.json`、N06 より後の開通は `data/supplement/expressway_new.geojson`
   - テスト: `scripts/data.sh python -m pytest -q tools/tests`
   - OSM の取り出しには `osmium-tool`（データ用コンテナに入っている）を使う。Overpass API は混雑で断られることがあるので、全国分は Geofabrik から取る

## 出力（data/build/）

| ファイル | 内容 |
|---|---|
| uea2020_areas.geojson | 都市圏ポリゴン（212件）。`area_id`（例: `UEA2020:13100`）、代表都市名、表示名 `short_name`（例: 東京）、分類（MEA/McEA）、ラベル位置など |
| uea2020_municipalities.geojson | 市町村ポリゴン（1,719件）。所属する都市圏、中心都市かどうか |
| uea2020_members.csv | 都市圏と構成市町村の対応 |
| uea2020.pmtiles | 上の2つをまとめたベクトルタイル（層: `areas`、`municipalities`） |
| rail_segments.geojson | 鉄道の区間（約1万件）。`seg_id`、事業者、路線、両端の駅、延長、営業期間（`opened`/`closed`）、出典（`source`） |
| rail_stations.geojson | 駅（約1万件）。`group_code` は乗り換え駅をまとめるコード |
| rail.pmtiles | 上の2つをまとめたベクトルタイル（層: `segments`、`stations`） |
| rail_graph.json | アプリ用の路線網（区間・駅・路線、版と版の履歴、区間IDの引き継ぎ表） |
| rail_report.md | 変換レポート |

## 鉄道データの既知の課題

- 同じ駅名の駅が1路線に2つある箇所（新宿、東京、西船橋など8か所）で、駅の中に0.05〜0.4kmの短い区間ができる
- 区間IDは事業者・路線・両端の駅名から作る。N02 を新しい版にするときは、駅名や形で旧IDとの対応を取り、乗車記録が付いた区間のIDを引き継ぐ仕組みが必要
- 廃線の廃止日（`closed`）は、鉄道事業の廃止日（最終運行日の翌日にあたることが多い）を `YYYY-MM-DD` で書く。わからないものは `unknown`
- 根室線の廃線は富良野～上落合信号場。上落合信号場～新得は石勝線と同じ線路で、N02 に現役線として入っている
