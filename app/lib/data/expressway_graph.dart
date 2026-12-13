import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'line_graph.dart';

typedef ExpresswayGraph = LineGraph<ExpresswayRoute>;
typedef ExpresswaySegment = LineSegment<ExpresswayRoute>;

/// 高速道路の路線（通称ごと。例: 東名高速道路）
class ExpresswayRoute extends LineRoute {
  ExpresswayRoute(super.index, this.name, this.legalName, this.roadType);

  /// 通称
  final String name;

  /// 法定路線名（複数なら「・」つなぎ）。画面には出さない
  final String legalName;

  /// 路線種別（N06 の路線種別コード。路線の区間のうち一番小さいもの）
  final int roadType;

  /// 路線種別の表示名（一覧・統計のまとまり。並びは [roadTypeGroups] の順）
  String get group => groupOf(roadType);

  static String groupOf(int roadType) => switch (roadType) {
    1 => '高速自動車国道',
    2 || 3 => '自動車専用道路',
    4 => '本州四国連絡高速道路',
    5 => '都市高速道路',
    _ => 'その他',
  };

  static const roadTypeGroups = [
    '高速自動車国道',
    '自動車専用道路',
    '本州四国連絡高速道路',
    '都市高速道路',
    'その他',
  ];

  /// 一覧の並び順: 路線種別 → 通称
  @override
  int compareTo(ExpresswayRoute o) {
    final c = roadTypeGroups
        .indexOf(group)
        .compareTo(roadTypeGroups.indexOf(o.group));
    return c != 0 ? c : name.compareTo(o.name);
  }

  @override
  String get label => name;

  @override
  String get subtitle => group;
}

/// 高速道路の路線網（tools/build_expressway.py が書き出す expressway_graph.json）を読む
Future<ExpresswayGraph> loadExpresswayGraph() async {
  final j = jsonDecode(
    await rootBundle.loadString('assets/data/expressway_graph.json'),
  ) as Map<String, dynamic>;
  // routes: [[通称, 法定路線名, 路線種別コード], ...]
  final routes = [
    for (final (i, r) in (j['routes'] as List).indexed)
      ExpresswayRoute(i, r[0] as String, r[1] as String, r[2] as int),
  ];
  // nodes: [[名前, 種類（IC/SIC/JCT/その他/""）, 経度, 緯度], ...]
  final nodes = (j['nodes'] as List).cast<List>();
  // segments: [[seg_id, [路線の番号, ...], 始点, 終点, km, [国道番号, ...]], ...]
  final segs = <String, ExpresswaySegment>{};
  for (final s in (j['segments'] as List).cast<List>()) {
    final rs = [for (final i in (s[1] as List).cast<int>()) routes[i]];
    final seg = ExpresswaySegment(
      s[0] as String,
      rs,
      s[2] as int,
      s[3] as int,
      (s[4] as num).toDouble(),
    );
    for (final r in rs) {
      r.segments.add(seg);
    }
    segs[seg.id] = seg;
  }
  final (version, versions, retired) = LineGraph.readMeta(j);
  return ExpresswayGraph(
    network: Network.expressway,
    version: version,
    versions: versions,
    routes: routes,
    names: [for (final n in nodes) n[0] as String],
    coords: [
      for (final n in nodes)
        LatLng((n[3] as num).toDouble(), (n[2] as num).toDouble()),
    ],
    segments: segs,
    retired: retired,
  );
}
