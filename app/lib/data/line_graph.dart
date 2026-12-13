import 'dart:collection';

import 'package:maplibre_gl/maplibre_gl.dart';

import '../perf.dart';

/// 線のネットワーク（鉄道・高速道路）の種類と、画面に出す言葉
enum Network {
  rail(
    label: '鉄道',
    verb: '乗車',
    done: '乗車済み',
    undone: '未乗',
    node: '駅',
    fromNode: '乗車駅',
    toNode: '降車駅',
    date: '乗車日',
    first: '初乗車日',
    complete: '完乗',
  ),
  expressway(
    label: '高速道路',
    verb: '走行',
    done: '走行済み',
    undone: '未走行',
    node: 'IC',
    fromNode: '入口',
    toNode: '出口',
    date: '走行日',
    first: '初走行日',
    complete: '走破',
  );

  const Network({
    required this.label,
    required this.verb,
    required this.done,
    required this.undone,
    required this.node,
    required this.fromNode,
    required this.toNode,
    required this.date,
    required this.first,
    required this.complete,
  });

  final String label;

  /// 記録する行い（乗車・走行）。「乗車 12.3 km」のように距離に添える
  final String verb;

  /// 記録した区間の状態（乗車済み・走行済み）
  final String done;

  /// 記録していない区間の状態（未乗・未走行）
  final String undone;

  /// 節点（駅・IC）
  final String node;

  /// 範囲を指定するときの始点・終点（乗車駅・降車駅、入口・出口）
  final String fromNode;
  final String toNode;

  /// 記録に付ける日付（乗車日・走行日）
  final String date;

  /// 地図の記録（初めての乗車・走行）の日付（初乗車日・初走行日）
  final String first;

  /// 区間の記録の一覧の見出し（乗車の記録・走行の記録）
  String get history => '$verbの記録';

  /// 路線をすべて記録した状態（完乗・走破）
  final String complete;
}

/// 区間1つ（駅の間・IC の間）
class LineSegment<R extends LineRoute> {
  LineSegment(this.id, this.routes, this.from, this.to, this.km);

  final String id;

  /// 区間が属する路線。複数の路線が同じ道を通る所は複数になりうる（高速道路）
  final List<R> routes;
  final int from;
  final int to;
  final double km;

  /// 代表の路線
  R get route => routes.first;
}

/// 路線の中でつながった区間のまとまり（例: 乗車済みの範囲）
class LineRun {
  const LineRun(this.ends, this.km, this.segments);

  /// 端の節点。先頭2つが「A ～ B」の両端、3つ目以降は支線の端。節点に名前がない端は「○○付近の分岐」
  final List<String> ends;
  final double km;
  final Set<LineSegment> segments;
}

/// 路線（鉄道の路線、高速道路の路線）
abstract class LineRoute {
  LineRoute(this.index);

  final int index;
  final List<LineSegment> segments = [];

  /// 路線の表示名
  String get label;

  /// 路線名の下に添える説明（事業者名、路線の種別）
  String get subtitle;

  /// 一覧に出す説明（鉄道は事業者名と事業者種別）
  String get detail => subtitle;

  /// 一覧の並び順
  int compareTo(covariant LineRoute o);

  /// 廃線（範囲を指定した記録や、未乗区間のまとめての記録をしない）
  bool get isClosed => false;

  double get km => segments.fold(0, (a, s) => a + s.km);

  /// すべて記録したとみなす（端数の誤差は無視）
  bool isComplete(Set<String> done) => riddenKm(done) >= km - 0.05;
  double riddenKm(Set<String> done) =>
      segments.where((s) => done.contains(s.id)).fold(0, (a, s) => a + s.km);
}

/// 線のネットワーク（tools/ が書き出す *_graph.json）。
/// 節点を2つ指定したときの経路探索と、路線ごとの集計に使う。
class LineGraph<R extends LineRoute> {
  LineGraph({
    required this.network,
    required this.version,
    required this.versions,
    required this.routes,
    required this.names,
    required this.coords,
    required this.segments,
    required this.retired,
  });

  final Network network;
  final List<R> routes;

  /// 節点の名前（名前がない節点は空文字）と位置。節点の番号で引く
  final List<String> names;
  final List<LatLng> coords;
  final Map<String, LineSegment<R>> segments;

  /// 区間データの版（区間が変わると変わる）
  final String version;

  /// これまでの区間データの版（今の版を含む）。この中の版で書き出したバックアップなら、
  /// 区間IDはすべて [segments] か [retired] のどちらかにあるはず
  final Set<String> versions;

  /// 区間IDの引き継ぎ表: 今はない区間のID → [(形が重なる今の区間のID, 重なりの長さ m)]。
  /// データを作り直して区間IDが変わったとき、端末の記録を移すのに使う
  final Map<String, List<(String, double)>> retired;

  /// graph.json の共通の項目（版・引き継ぎ表）を読む
  static (String, Set<String>, Map<String, List<(String, double)>>) readMeta(
    Map<String, dynamic> j,
  ) {
    final version = (j['version'] as String?) ?? '';
    return (
      version,
      {version, ...((j['versions'] as List?) ?? const []).cast<String>()},
      {
        for (final e in ((j['retired'] as Map?) ?? const {}).entries)
          e.key as String: [
            for (final t in (e.value as List).cast<List>())
              (t[0] as String, (t[1] as num).toDouble()),
          ],
      },
    );
  }

  /// 節点の名前（名前がない節点は空文字）
  String nodeName(int node) => names[node];
  LatLng position(int node) => coords[node];

  /// 路線の節点（駅・IC）を、線に沿った順に並べる（終端から深さ優先でたどる）。
  /// 支線がある路線では、本線をたどった後に支線の節点が続く。
  List<String> stationsOf(LineRoute route) {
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
      final name = names[n];
      if (name.isNotEmpty && !order.contains(name)) order.add(name);
      for (final (next, _) in adj[n]!) {
        visit(next);
      }
    }

    visit(start);
    // つながっていない部分（線が切れている箇所）も拾う
    for (final n in adj.keys) {
      visit(n);
    }
    return order;
  }

  /// 同じ路線の2つの節点の間の最短経路（区間の一覧）。経路がなければ空。
  List<LineSegment<R>> path(LineRoute route, String from, String to) {
    final adj = _adjacency(route);
    final starts = adj.keys.where((n) => names[n] == from).toList();
    final goals = adj.keys.where((n) => names[n] == to).toSet();
    if (starts.isEmpty || goals.isEmpty || from == to) return const [];
    // ダイクストラ法（距離は km）
    final dist = <int, double>{for (final s in starts) s: 0};
    final prev = <int, (int, LineSegment)>{};
    final queue = _queue()..addAll(starts.map((s) => (0.0, s)));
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
    final out = <LineSegment<R>>[];
    for (var n = reached; prev.containsKey(n); n = prev[n]!.$1) {
      out.add(segments[prev[n]!.$2.id]!);
    }
    return out.reversed.toList();
  }

  /// [ids] の区間（例: 乗車済み）を、路線の中でつながったまとまりに分ける。
  /// まとまりごとに端の節点（並び順）と距離を返す。並びは路線の節点の順。
  /// 枝分かれしているまとまりは端が3つ以上になる。端に名前がないとき（分岐）は空文字。
  List<LineRun> runs(LineRoute route, Set<String> ids) =>
      Perf.measureSync('runs ${route.label}', () => _runs(route, ids));

  List<LineRun> _runs(LineRoute route, Set<String> ids) {
    final order = stationsOf(route);
    int rank(String name) {
      final i = order.indexOf(name);
      return i < 0 ? order.length : i;
    }

    final adj = <int, List<(int, LineSegment)>>{};
    for (final s in route.segments.where((s) => ids.contains(s.id))) {
      adj.putIfAbsent(s.from, () => []).add((s.to, s));
      adj.putIfAbsent(s.to, () => []).add((s.from, s));
    }
    final seen = <int>{};
    final out = <LineRun>[];
    for (final start in adj.keys) {
      if (seen.contains(start)) continue;
      final stack = [start];
      final nodes = <int>[];
      final segs = <LineSegment>{};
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
        LineRun(
          _runEnds(route, nodes, adj, rank),
          segs.fold(0.0, (a, s) => a + s.km),
          segs,
        ),
      );
    }
    out.sort((a, b) => rank(a.ends.first).compareTo(rank(b.ends.first)));
    return out;
  }

  /// まとまりの端の節点。一番遠い2つの端を「A ～ B」の両端にし、
  /// そこから 2 km 以上離れて突き出している端（本当の支線）だけを加える。
  /// スイッチバック駅の引き込み線のような短い行き止まりは端に数えない。
  List<String> _runEnds(
    LineRoute route,
    List<int> nodes,
    Map<int, List<(int, LineSegment)>> adj,
    int Function(String) rank,
  ) {
    Map<int, double> dist(Iterable<int> from) {
      final d = {for (final n in from) n: 0.0};
      final queue = _queue()..addAll(from.map((n) => (0.0, n)));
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
      // 環状（山手線など）: 一番若い節点を両端にする
      final named =
          nodes.map((n) => names[n]).where((x) => x.isNotEmpty).toList()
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

  /// 区間の両端に名前があるか（廃線の多くは駅名を持たない）
  bool hasNodeNames(LineSegment s) =>
      names[s.from].isNotEmpty && names[s.to].isNotEmpty;

  /// 節点の表示名。名前がない節点（分岐）は「○○付近の分岐」と、路線の中で一番近い節点を添える
  String nodeLabel(int node, LineRoute route) {
    if (names[node].isNotEmpty) return names[node];
    final adj = _adjacency(route);
    final d = {node: 0.0};
    final queue = _queue()..add((0.0, node));
    while (queue.isNotEmpty) {
      final (dn, n) = queue.first;
      queue.remove(queue.first);
      if (names[n].isNotEmpty) return '${names[n]}付近の分岐';
      for (final (next, seg) in adj[n] ?? const <(int, LineSegment)>[]) {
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
  LatLngBounds bounds(Iterable<LineSegment> segs) {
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

  static SplayTreeSet<(double, int)> _queue() =>
      SplayTreeSet<(double, int)>((a, b) {
        final c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.compareTo(b.$2);
      });

  Map<int, List<(int, LineSegment)>> _adjacency(LineRoute route) {
    final adj = <int, List<(int, LineSegment)>>{};
    for (final s in route.segments) {
      adj.putIfAbsent(s.from, () => []).add((s.to, s));
      adj.putIfAbsent(s.to, () => []).add((s.from, s));
    }
    return adj;
  }
}
