import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'line_graph.dart';

typedef RailGraph = LineGraph<RailRoute>;
typedef RailSegment = LineSegment<RailRoute>;
typedef RailRun = LineRun;

/// 鉄道の路線（事業者＋路線名＋出典）
class RailRoute extends LineRoute {
  RailRoute(
    super.index,
    this.operator,
    this.line,
    this.source,
    this.operatorType,
    this.code,
  );

  /// 事業者種別の並び順（一覧・統計の表示順）
  static const operatorTypeOrder = ['JR新幹線', 'JR在来線', '第三セクター', '民営鉄道', '公営鉄道'];

  final String operator;
  final String line;

  /// 事業者種別（N02 の分類）。旧CSVの廃線は空
  final String operatorType;

  /// 路線コード（路線内で一番小さい N02 の駅コード。おおむね北から南の順）。廃線は空
  final String code;

  /// `N02-24`（現役線）、`osm`（OSM で補った連絡線）、`closed`（N02 にない廃線）
  final String source;

  /// 一覧の並び順: 事業者種別 → 事業者名 → 路線コード（空は後ろ） → 路線名
  @override
  int compareTo(RailRoute o) {
    int rank(RailRoute r) {
      final i = operatorTypeOrder.indexOf(r.operatorType);
      return i < 0 ? operatorTypeOrder.length : i;
    }

    final c = rank(this).compareTo(rank(o));
    if (c != 0) return c;
    final c2 = operator.compareTo(o.operator);
    if (c2 != 0) return c2;
    if (code.isEmpty != o.code.isEmpty) return code.isEmpty ? 1 : -1;
    final c3 = code.compareTo(o.code);
    return c3 != 0 ? c3 : line.compareTo(o.line);
  }

  @override
  bool get isClosed => source == 'closed';

  @override
  String get label => isClosed ? '$line（廃線）' : line;

  @override
  String get subtitle => operator;

  @override
  String get detail => '$operator（${isClosed ? '廃線' : operatorType}）';
}

/// 鉄道の路線網（tools/build_rail.py が書き出す rail_graph.json）を読む
Future<RailGraph> loadRailGraph() async {
  final j = jsonDecode(
    await rootBundle.loadString('assets/data/rail_graph.json'),
  ) as Map<String, dynamic>;
  final routes = [
    for (final (i, r) in (j['routes'] as List).indexed)
      RailRoute(
        i,
        r[0] as String,
        r[1] as String,
        r[2] as String,
        r.length > 3 ? r[3] as String : '',
        r.length > 4 ? r[4] as String : '',
      ),
  ];
  // nodes: [[駅名, 経度, 緯度], ...]
  final nodes = (j['nodes'] as List).cast<List>();
  final segs = <String, RailSegment>{};
  for (final s in (j['segments'] as List).cast<List>()) {
    final route = routes[s[1] as int];
    final seg = RailSegment(
      s[0] as String,
      [route],
      s[2] as int,
      s[3] as int,
      (s[4] as num).toDouble(),
    );
    route.segments.add(seg);
    segs[seg.id] = seg;
  }
  final (version, versions, retired) = LineGraph.readMeta(j);
  return RailGraph(
    network: Network.rail,
    version: version,
    versions: versions,
    routes: routes,
    names: [for (final n in nodes) n[0] as String],
    coords: [
      for (final n in nodes)
        LatLng((n[2] as num).toDouble(), (n[1] as num).toDouble()),
    ],
    segments: segs,
    retired: retired,
  );
}
