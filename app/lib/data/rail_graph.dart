import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../perf.dart';

/// 鉄道の区間1つ
class RailSegment {
  const RailSegment(this.id, this.route, this.from, this.to, this.km);

  final String id;
  final RailRoute route;
  final int from;
  final int to;
  final double km;
}

/// 路線の中でつながった区間のまとまり（例: 乗車済みの範囲）
class RailRun {
  const RailRun(this.ends, this.km, this.segments);

  /// 端の駅。先頭2つが「A ～ B」の両端、3つ目以降は支線の端。駅でない端は「○○付近の分岐」
  final List<String> ends;
  final double km;
  final Set<RailSegment> segments;
}

/// 路線（事業者＋路線名＋出典）
class RailRoute {
  RailRoute(
    this.index,
    this.operator,
    this.line,
    this.source,
    this.operatorType,
    this.code,
  );

  /// 事業者種別の並び順（一覧・統計の表示順）
  static const operatorTypeOrder = ['JR新幹線', 'JR在来線', '第三セクター', '民営鉄道', '公営鉄道'];

  final int index;
  final String operator;
  final String line;

  /// 事業者種別（N02 の分類）。旧CSVの廃線は空
  final String operatorType;

  /// 路線コード（路線内で一番小さい N02 の駅コード。おおむね北から南の順）。廃線は空
  final String code;

  /// 一覧の並び順: 事業者種別 → 事業者名 → 路線コード（空は後ろ） → 路線名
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

  /// `N02-24`（現役線）、`osm`（OSM で補った連絡線）、`closed`（N02 にない廃線）
  final String source;
  final List<RailSegment> segments = [];

  bool get isClosed => source == 'closed';
  String get label => isClosed ? '$line（廃線）' : line;
  double get km => segments.fold(0, (a, s) => a + s.km);

  /// 乗車済みとみなす（端数の誤差は無視）
  bool isComplete(Set<String> ridden) => riddenKm(ridden) >= km - 0.05;
  double riddenKm(Set<String> ridden) =>
      segments.where((s) => ridden.contains(s.id)).fold(0, (a, s) => a + s.km);
}

/// 路線網（tools/build_rail.py が書き出す rail_graph.json）。
/// 駅を2つ指定したときの経路探索と、路線ごとの集計に使う。
class RailGraph {
  RailGraph._(
    this.version,
    this.versions,
    this.routes,
    this._names,
    this._coords,
    this.segments,
    this.retired,
  );

  final List<RailRoute> routes;
  final List<String> _names;
  final List<LatLng> _coords;
  final Map<String, RailSegment> segments;

  /// 区間データの版（区間が変わると変わる）
  final String version;

  /// これまでの区間データの版（今の版を含む）。この中の版で書き出したバックアップなら、
  /// 区間IDはすべて [segments] か [retired] のどちらかにあるはず
  final Set<String> versions;

  /// 区間IDの引き継ぎ表: 今はない区間のID → [(形が重なる今の区間のID, 重なりの長さ m)]。
  /// データを作り直して区間IDが変わったとき、端末の乗車記録を移すのに使う
  final Map<String, List<(String, double)>> retired;

  static Future<RailGraph> load() async {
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
    final nodes = (j['nodes'] as List).cast<List>();
    final segs = <String, RailSegment>{};
    for (final s in (j['segments'] as List).cast<List>()) {
      final route = routes[s[1] as int];
      final seg = RailSegment(
        s[0] as String,
        route,
        s[2] as int,
        s[3] as int,
        (s[4] as num).toDouble(),
      );
      route.segments.add(seg);
      segs[seg.id] = seg;
    }
    final version = (j['version'] as String?) ?? '';
    return RailGraph._(
      version,
      {version, ...((j['versions'] as List?) ?? const []).cast<String>()},
      routes,
      [for (final n in nodes) n[0] as String],
      [
        for (final n in nodes)
          LatLng((n[2] as num).toDouble(), (n[1] as num).toDouble()),
      ],
      segs,
      {
        for (final e in ((j['retired'] as Map?) ?? const {}).entries)
          e.key as String: [
            for (final t in (e.value as List).cast<List>())
              (t[0] as String, (t[1] as num).toDouble()),
          ],
      },
    );
  }

  String stationName(int node) => _names[node];
  LatLng position(int node) => _coords[node];

  /// 路線の駅を、線路に沿った順に並べる（終端の駅から深さ優先でたどる）。
  /// 支線がある路線では、本線をたどった後に支線の駅が続く。
  List<String> stationsOf(RailRoute route) {
    final adj = _adjacency(route);
    if (adj.isEmpty) return const [];
    final start = adj.keys.firstWhere(
      (n) => adj[n]!.length == 1,
      orElse: () => adj.keys.first,
    );
    final seen = <int>{};
    final order = <String>[];
    void visit(int n) {
      if (!seen.add(n)) return;
      final name = _names[n];
      if (name.isNotEmpty && !order.contains(name)) order.add(name);
      for (final (next, _) in adj[n]!) {
        visit(next);
      }
    }

    visit(start);
    // つながっていない部分（N02 の線が切れている箇所）も拾う
    for (final n in adj.keys) {
      visit(n);
    }
    return order;
  }

  /// 同じ路線の2駅の間の最短経路（区間の一覧）。経路がなければ空。
  List<RailSegment> path(RailRoute route, String from, String to) {
    final adj = _adjacency(route);
    final starts = adj.keys.where((n) => _names[n] == from).toList();
    final goals = adj.keys.where((n) => _names[n] == to).toSet();
    if (starts.isEmpty || goals.isEmpty || from == to) return const [];
    // ダイクストラ法（距離は km）
    final dist = <int, double>{for (final s in starts) s: 0};
    final prev = <int, (int, RailSegment)>{};
    final queue = SplayTreeSet<(double, int)>((a, b) {
      final c = a.$1.compareTo(b.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    })..addAll(starts.map((s) => (0.0, s)));
    int? reached;
    while (queue.isNotEmpty) {
      final (d, n) = queue.first;
      queue.remove(queue.first);
      if (goals.contains(n)) {
        reached = n;
        break;
      }
      for (final (next, seg) in adj[n]!) {
        final nd = d + seg.km;
        if (nd < (dist[next] ?? double.infinity)) {
          if (dist.containsKey(next)) queue.remove((dist[next]!, next));
          dist[next] = nd;
          prev[next] = (n, seg);
          queue.add((nd, next));
        }
      }
    }
    if (reached == null) return const [];
    final out = <RailSegment>[];
    for (var n = reached; prev.containsKey(n); n = prev[n]!.$1) {
      out.add(prev[n]!.$2);
    }
    return out.reversed.toList();
  }

  /// [ids] の区間（例: 乗車済み）を、路線の中でつながったまとまりに分ける。
  /// まとまりごとに端の駅（駅の並び順）と距離を返す。並びは路線の駅の順。
  /// 枝分かれしているまとまりは端が3つ以上になる。端が駅でないとき（分岐）は空文字。
  List<RailRun> runs(RailRoute route, Set<String> ids) =>
      Perf.measureSync('runs ${route.line}', () => _runs(route, ids));

  List<RailRun> _runs(RailRoute route, Set<String> ids) {
    final order = stationsOf(route);
    int rank(String name) {
      final i = order.indexOf(name);
      return i < 0 ? order.length : i;
    }

    final adj = <int, List<(int, RailSegment)>>{};
    for (final s in route.segments.where((s) => ids.contains(s.id))) {
      adj.putIfAbsent(s.from, () => []).add((s.to, s));
      adj.putIfAbsent(s.to, () => []).add((s.from, s));
    }
    final seen = <int>{};
    final out = <RailRun>[];
    for (final start in adj.keys) {
      if (seen.contains(start)) continue;
      final stack = [start];
      final nodes = <int>[];
      final segs = <RailSegment>{};
      seen.add(start);
      while (stack.isNotEmpty) {
        final n = stack.removeLast();
        nodes.add(n);
        for (final (next, seg) in adj[n]!) {
          segs.add(seg);
          if (seen.add(next)) stack.add(next);
        }
      }
      out.add(
        RailRun(
          _runEnds(route, nodes, adj, rank),
          segs.fold(0.0, (a, s) => a + s.km),
          segs,
        ),
      );
    }
    out.sort((a, b) => rank(a.ends.first).compareTo(rank(b.ends.first)));
    return out;
  }

  /// まとまりの端の駅。一番遠い2つの端を「A ～ B」の両端にし、
  /// そこから 2 km 以上離れて突き出している端（本当の支線）だけを加える。
  /// スイッチバック駅の引き込み線のような短い行き止まりは端に数えない。
  List<String> _runEnds(
    RailRoute route,
    List<int> nodes,
    Map<int, List<(int, RailSegment)>> adj,
    int Function(String) rank,
  ) {
    Map<int, double> dist(Iterable<int> from) {
      final d = {for (final n in from) n: 0.0};
      final queue = SplayTreeSet<(double, int)>((a, b) {
        final c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.compareTo(b.$2);
      })..addAll(from.map((n) => (0.0, n)));
      while (queue.isNotEmpty) {
        final (dn, n) = queue.first;
        queue.remove(queue.first);
        for (final (next, seg) in adj[n]!) {
          final nd = dn + seg.km;
          if (nd < (d[next] ?? double.infinity)) {
            if (d.containsKey(next)) queue.remove((d[next]!, next));
            d[next] = nd;
            queue.add((nd, next));
          }
        }
      }
      return d;
    }

    final leaves = nodes.where((n) => adj[n]!.length == 1).toList();
    if (nodes.every((n) => adj[n]!.length == 2)) {
      // 環状（山手線など）: 一番若い駅を両端にする
      final named =
          nodes.map((n) => _names[n]).where((x) => x.isNotEmpty).toList()
            ..sort((a, b) => rank(a).compareTo(rank(b)));
      return named.isEmpty ? [''] : [named.first, named.first];
    }
    // 一番遠い2点（端が環状になっている路線もあるので、行き止まりに限らず全節点から探す）
    int farthest(Map<int, double> d) =>
        nodes.reduce((a, b) => (d[a] ?? 0) >= (d[b] ?? 0) ? a : b);
    final a = farthest(dist([nodes.first]));
    final da = dist([a]);
    final b = farthest(da);
    // a から b への経路上の節点
    final main = <int>{a, b};
    final db = dist([b]);
    final total = da[b] ?? 0;
    for (final n in nodes) {
      if (((da[n] ?? 0) + (db[n] ?? 0) - total).abs() < 1e-6) main.add(n);
    }
    final dm = dist(main);
    final ends = [
      nodeLabel(a, route),
      nodeLabel(b, route),
      for (final n in leaves)
        if (!main.contains(n) && (dm[n] ?? 0) >= 2.0) nodeLabel(n, route),
    ];
    final mainEnds = [ends[0], ends[1]]
      ..sort((x, y) => rank(x).compareTo(rank(y)));
    final branches = ends.sublist(2)
      ..sort((x, y) => rank(x).compareTo(rank(y)));
    return [...mainEnds, ...branches];
  }

  /// 区間の両端に駅名があるか（廃線の多くは駅名を持たない）
  bool hasStationNames(RailSegment s) =>
      _names[s.from].isNotEmpty && _names[s.to].isNotEmpty;

  /// 節点の表示名。駅でない節点（分岐）は「○○付近の分岐」と、路線の中で一番近い駅を添える
  String nodeLabel(int node, RailRoute route) {
    if (_names[node].isNotEmpty) return _names[node];
    final adj = _adjacency(route);
    final d = {node: 0.0};
    final queue = SplayTreeSet<(double, int)>((a, b) {
      final c = a.$1.compareTo(b.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    })..add((0.0, node));
    while (queue.isNotEmpty) {
      final (dn, n) = queue.first;
      queue.remove(queue.first);
      if (_names[n].isNotEmpty) return '${_names[n]}付近の分岐';
      for (final (next, seg) in adj[n] ?? const <(int, RailSegment)>[]) {
        final nd = dn + seg.km;
        if (nd < (d[next] ?? double.infinity)) {
          if (d.containsKey(next)) queue.remove((d[next]!, next));
          d[next] = nd;
          queue.add((nd, next));
        }
      }
    }
    return '';
  }

  /// 区間の範囲（地図をその範囲に合わせるため）
  LatLngBounds bounds(Iterable<RailSegment> segs) {
    final pts = [
      for (final s in segs) ...[position(s.from), position(s.to)],
    ];
    var (s, w, n, e) = (90.0, 180.0, -90.0, -180.0);
    for (final p in pts) {
      if (p.latitude < s) s = p.latitude;
      if (p.latitude > n) n = p.latitude;
      if (p.longitude < w) w = p.longitude;
      if (p.longitude > e) e = p.longitude;
    }
    return LatLngBounds(southwest: LatLng(s, w), northeast: LatLng(n, e));
  }

  Map<int, List<(int, RailSegment)>> _adjacency(RailRoute route) {
    final adj = <int, List<(int, RailSegment)>>{};
    for (final s in route.segments) {
      adj.putIfAbsent(s.from, () => []).add((s.to, s));
      adj.putIfAbsent(s.to, () => []).add((s.from, s));
    }
    return adj;
  }
}
