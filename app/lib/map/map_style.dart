import 'dart:convert';

import '../data/visit_status.dart';
import 'map_mode.dart';

/// 地図のスタイル（MapLibre Style Spec の JSON）を組み立てる。
///
/// 層の構成（下から）:
///   背景地図（地理院タイル・淡色）
///   areas-base           … 全都市圏（未踏の色）。タップの当たり判定にも使う
///   `areas-<status>`     … 踏破状況ごとの塗り。フィルタで対象の都市圏を切り替える
///   prefs-base           … 全都道府県（未踏の色）。都道府県モードだけで表示する
///   `prefs-<status>`     … 都道府県の踏破状況ごとの塗り
///   municipalities-line  … 市町村界（拡大時のみ）
///   areas-line           … 都市圏の境界（都市圏・鉄道モード）
///   prefs-line           … 都道府県の境界（都道府県モード）
///   hw-selection         … 選んだ高速道路の路線・区間の強調
///   hw-*                 … 高速道路（未走行・走行済み）と IC（拡大時のみ）
///   rail-selection       … 選んだ路線・区間の強調（線の下に太く敷く）
///   rail-*               … 鉄道（未乗・乗車済み・廃線）
///   stations             … 駅（拡大時のみ）
class MapStyle {
  static const areaStatusLayerPrefix = 'areas-';
  static const areaHitLayer = 'areas-base';
  static const areaLineLayer = 'areas-line';
  static const prefStatusLayerPrefix = 'prefs-';
  static const prefHitLayer = 'prefs-base';
  static const prefLineLayer = 'prefs-line';
  static const railRiddenLayer = 'rail-ridden';
  static const railRiddenColor = '#D62728';
  static const railSelectionLayer = 'rail-selection';
  static const hwDrivenLayer = 'hw-driven';

  /// 走行済みの縁取り（山吹色が都市圏の「降車」「通過」の塗りに紛れないよう、濃い縁を下に敷く）
  static const hwDrivenCasingLayer = 'hw-driven-casing';
  static const hwSelectionLayer = 'hw-selection';
  static const hwUndrivenColor = '#2E9E5B'; // 鉄道の未乗（青）と見分けられる緑（高速道路の案内標識の色）

  /// 高速道路の走行済み。鉄道の乗車済み（赤）と重ねても見分けられる山吹色
  static const hwDrivenColor = '#F8B500';

  /// 選んだ路線・区間の強調（線の下に太く、半透明で敷く）
  static const selectionColor = '#FF9800';

  /// 背景地図。都市圏モードは [baseLayer]、鉄道・高速道路モードは文字や境界が邪魔にならない [baseDimLayer]
  static const baseLayer = 'gsi-pale';
  static const baseDimLayer = 'gsi-pale-dim';

  /// 鉄道の層（強調・未乗・廃線・乗車済み・駅）。設定で都道府県・都市圏モードから消せる
  static const railLayers = [
    railSelectionLayer,
    'rail-unridden',
    'rail-closed',
    railRiddenLayer,
    'stations',
  ];

  /// 高速道路の層（強調・未走行・走行済み・IC）。設定でほかのモードに重ねられる
  static const hwLayers = [
    hwSelectionLayer,
    'hw-undriven',
    hwDrivenCasingLayer,
    hwDrivenLayer,
    'hw-joints',
  ];

  /// 高速道路モードでタップの当たり判定に使う層
  static const hwHitLayers = ['hw-undriven', hwDrivenLayer];

  /// 重ねる線の種類ごとの層
  static List<String> overlayLayers(MapOverlay overlay) => switch (overlay) {
    MapOverlay.rail => railLayers,
    MapOverlay.expressway => hwLayers,
  };

  /// 鉄道モードでタップの当たり判定に使う層
  static const railHitLayers = [
    'rail-unridden',
    'rail-closed',
    railRiddenLayer,
  ];

  /// 現役線（N02 と、N02 にない連絡線を OpenStreetMap から補ったもの）。旧CSVの廃線以外
  static const List<Object> activeFilter = [
    '!=',
    ['get', 'source'],
    'closed',
  ];

  /// 現役線のうち乗車済みの区間のフィルタ
  static List<Object> riddenFilter(Iterable<String> ids) => [
    'all',
    activeFilter,
    inFilter('seg_id', ids),
  ];

  static String areaLayerId(VisitStatus s) => '$areaStatusLayerPrefix${s.key}';
  static String prefLayerId(VisitStatus s) => '$prefStatusLayerPrefix${s.key}';

  /// 都市圏モードで表示する層（塗りと境界線）
  static List<String> get areaLayers => [
    areaHitLayer,
    ...VisitStatus.values.map(areaLayerId),
    areaLineLayer,
  ];

  /// 都道府県モードで表示する層（塗りと境界線）
  static List<String> get prefLayers => [
    prefHitLayer,
    ...VisitStatus.values.map(prefLayerId),
    prefLineLayer,
  ];

  /// [ids] に含まれる区間・都市圏だけを表示するフィルタ
  static List<Object> inFilter(String property, Iterable<String> ids) => [
    'in',
    ['get', property],
    ['literal', ids.toList()],
  ];

  static String build({
    required String ueaPath,
    required String railPath,
    required String expresswayPath,
    required Map<VisitStatus, List<String>> areasByStatus,
    required Set<String> riddenSegments,
    required Set<String> drivenSegments,
    required Set<MapOverlay> overlays,
  }) {
    final style = {
      'version': 8,
      'name': 'tabitosake',
      'sources': {
        'gsi-pale': {
          'type': 'raster',
          'tiles': [
            'https://cyberjapandata.gsi.go.jp/xyz/pale/{z}/{x}/{y}.png',
          ],
          'tileSize': 256,
          'minzoom': 2,
          'maxzoom': 18,
          'attribution': '地理院タイル（国土地理院）',
        },
        'uea': {'type': 'vector', 'url': 'pmtiles://file://$ueaPath'},
        'rail': {
          'type': 'vector',
          'url': 'pmtiles://file://$railPath',
          'attribution': '鉄道: 国土数値情報（国土交通省）、© OpenStreetMap contributors',
        },
        'expressway': {
          'type': 'vector',
          'url': 'pmtiles://file://$expresswayPath',
          'attribution': '高速道路: 国土数値情報（国土交通省）、© OpenStreetMap contributors',
        },
      },
      'layers': [
        {
          'id': 'background',
          'type': 'background',
          'paint': {'background-color': '#F4F4F1'},
        },
        {
          'id': baseLayer,
          'type': 'raster',
          'source': 'gsi-pale',
          'paint': {'raster-opacity': 0.85},
        },
        {
          'id': baseDimLayer,
          'type': 'raster',
          'source': 'gsi-pale',
          'layout': {'visibility': 'none'},
          'paint': {'raster-opacity': 0.3, 'raster-saturation': -1},
        },
        {
          'id': areaHitLayer,
          'layout': {'visibility': 'none'}, // 起動時は都道府県モード
          'type': 'fill',
          'source': 'uea',
          'source-layer': 'areas',
          'paint': {
            'fill-color': cssColor(VisitStatus.unvisitedColor),
            'fill-opacity': 0.35,
          },
        },
        for (final s in VisitStatus.values)
          {
            'id': areaLayerId(s),
            'layout': {'visibility': 'none'}, // 起動時は都道府県モード
            'type': 'fill',
            'source': 'uea',
            'source-layer': 'areas',
            'filter': inFilter('area_id', areasByStatus[s] ?? const []),
            'paint': {'fill-color': cssColor(s.color), 'fill-opacity': 0.6},
          },
        // 都道府県（都道府県モードだけで表示する。起動時は都道府県モード）
        {
          'id': prefHitLayer,
          'type': 'fill',
          'source': 'uea',
          'source-layer': 'prefectures',
          'paint': {
            'fill-color': cssColor(VisitStatus.unvisitedColor),
            'fill-opacity': 0.35,
          },
        },
        for (final s in VisitStatus.values)
          {
            'id': prefLayerId(s),
            'type': 'fill',
            'source': 'uea',
            'source-layer': 'prefectures',
            'filter': inFilter('area_id', areasByStatus[s] ?? const []),
            'paint': {'fill-color': cssColor(s.color), 'fill-opacity': 0.6},
          },
        {
          'id': 'municipalities-line',
          'type': 'line',
          'source': 'uea',
          'source-layer': 'municipalities',
          'minzoom': 8,
          'paint': {'line-color': '#9E9E9E', 'line-width': 0.5},
        },
        {
          'id': areaLineLayer,
          'layout': {'visibility': 'none'}, // 起動時は都道府県モード
          'type': 'line',
          'source': 'uea',
          'source-layer': 'areas',
          'paint': {
            'line-color': '#424242',
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              0.4,
              10,
              1.5,
            ],
          },
        },
        {
          'id': prefLineLayer,
          'type': 'line',
          'source': 'uea',
          'source-layer': 'prefectures',
          'paint': {
            'line-color': '#424242',
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              0.6,
              10,
              2.0,
            ],
          },
        },
        // 高速道路（鉄道の下に敷く）
        {
          'id': hwSelectionLayer,
          'type': 'line',
          'source': 'expressway',
          'source-layer': 'segments',
          'filter': inFilter('seg_id', const []),
          'layout': {'line-cap': 'round'},
          'paint': {
            'line-color': selectionColor,
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              5,
              12,
              14,
            ],
            'line-opacity': 0.55,
          },
        },
        {
          'id': 'hw-undriven',
          'type': 'line',
          'source': 'expressway',
          'source-layer': 'segments',
          'layout': {'line-cap': 'round', 'line-join': 'round'},
          'paint': {
            'line-color': hwUndrivenColor,
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              0.8,
              12,
              3,
            ],
          },
        },
        {
          'id': hwDrivenCasingLayer,
          'type': 'line',
          'source': 'expressway',
          'source-layer': 'segments',
          'filter': inFilter('seg_id', drivenSegments),
          'layout': {'line-cap': 'round', 'line-join': 'round'},
          'paint': {
            'line-color': '#5D4037',
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              2.4,
              12,
              6.5,
            ],
          },
        },
        {
          'id': hwDrivenLayer,
          'type': 'line',
          'source': 'expressway',
          'source-layer': 'segments',
          'filter': inFilter('seg_id', drivenSegments),
          'layout': {'line-cap': 'round', 'line-join': 'round'},
          'paint': {
            'line-color': hwDrivenColor,
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              1.2,
              12,
              4,
            ],
          },
        },
        {
          'id': 'hw-joints',
          'type': 'circle',
          'source': 'expressway',
          'source-layer': 'joints',
          'minzoom': 10,
          'paint': {
            'circle-radius': 3,
            'circle-color': '#FFFFFF',
            'circle-stroke-color': '#1B5E20',
            'circle-stroke-width': 1,
          },
        },
        {
          'id': railSelectionLayer,
          'type': 'line',
          'source': 'rail',
          'source-layer': 'segments',
          'filter': inFilter('seg_id', const []),
          'layout': {'line-cap': 'round'},
          'paint': {
            'line-color': selectionColor,
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              4,
              12,
              12,
            ],
            'line-opacity': 0.55,
          },
        },
        {
          'id': 'rail-unridden',
          'type': 'line',
          'source': 'rail',
          'source-layer': 'segments',
          'filter': activeFilter,
          'paint': {
            'line-color': '#1E88E5', // 背景の境界線（灰色）と紛れないよう青
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              0.5,
              12,
              2,
            ],
          },
        },
        {
          'id': 'rail-closed',
          'type': 'line',
          'source': 'rail',
          'source-layer': 'segments',
          'filter': [
            '==',
            ['get', 'source'],
            'closed',
          ],
          'paint': {
            'line-color': '#7E57C2',
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              0.8,
              12,
              2.5,
            ],
            'line-dasharray': [2, 1],
          },
        },
        {
          'id': railRiddenLayer,
          'type': 'line',
          'source': 'rail',
          'source-layer': 'segments',
          'filter': riddenFilter(riddenSegments),
          'paint': {
            'line-color': railRiddenColor,
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              4,
              0.8,
              12,
              3,
            ],
          },
        },
        {
          'id': 'stations',
          'type': 'circle',
          'source': 'rail',
          'source-layer': 'stations',
          'minzoom': 11,
          'paint': {
            'circle-radius': 3,
            'circle-color': '#FFFFFF',
            'circle-stroke-color': '#424242',
            'circle-stroke-width': 1,
          },
        },
      ],
    };
    // 起動時のモードで重ねない線は、最初から隠しておく（一瞬見えてから消えないように）
    final hidden = {
      for (final o in MapOverlay.values)
        if (!overlays.contains(o)) ...overlayLayers(o),
    };
    for (final layer in style['layers'] as List) {
      final m = layer as Map;
      if (!hidden.contains(m['id'])) continue;
      m['layout'] = {...?(m['layout'] as Map?), 'visibility': 'none'};
    }
    return jsonEncode(style);
  }
}
