import 'package:material_ui/material_ui.dart';

import '../data/areas.dart';
import '../data/expressway_graph.dart';
import '../data/rail_graph.dart';
import '../data/records.dart';
import '../data/visit_status.dart';

/// 統計（都道府県の踏破率、S-5-1 都市圏の踏破率・段階別、S-5-2 都道府県別、乗りつぶし率、高速道路の走破率）
///
/// 都道府県と都市圏は「選んだレベル以上」の数で数える（例: 街歩き以上 = 街歩き・宿泊・居住）。
/// 通過まで含めると数が大きくなりすぎるため、基準を選べるようにしている。
class StatsScreen extends StatefulWidget {
  const StatsScreen({
    super.key,
    required this.index,
    required this.prefectures,
    required this.graph,
    required this.expressway,
    required this.store,
  });

  final AreaIndex index;
  final PrefectureIndex prefectures;
  final RailGraph graph;
  final ExpresswayGraph expressway;
  final RecordsStore store;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  /// 数える基準のレベル（このレベル以上を数える）。都道府県と都市圏で別に選ぶ
  VisitStatus _prefLevel = VisitStatus.walked;
  VisitStatus _level = VisitStatus.walked;

  static String _levelLabel(VisitStatus s, {bool prefecture = false}) {
    final label = s.labelFor(prefecture: prefecture);
    return s == VisitStatus.values.last ? label : '$label以上';
  }

  /// 数える段階を選ぶチップ
  Widget _levelChips(
    VisitStatus level,
    void Function(VisitStatus) onSelected, {
    bool prefecture = false,
  }) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final s in VisitStatus.values)
        ChoiceChip(
          label: Text(_levelLabel(s, prefecture: prefecture)),
          selected: s == level,
          onSelected: (_) => setState(() => onSelected(s)),
        ),
    ],
  );

  static String _pct(num n, num d) =>
      d == 0 ? '-' : '${(n * 100 / d).toStringAsFixed(1)}%';

  static Widget _bar(double v, {Color? color, double height = 6}) =>
      LinearProgressIndicator(
        value: v.isNaN ? 0 : v.clamp(0, 1),
        color: color,
        minHeight: height,
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final store = widget.store;
    final areas = widget.index.areas;
    final prefs = widget.prefectures.prefectures;
    VisitStatus? top(Region a) => store.area(a.id).top;
    bool counted(Region a) => (top(a)?.index ?? -1) >= _level.index;
    bool prefCounted(Region a) => (top(a)?.index ?? -1) >= _prefLevel.index;
    final prefN = prefs.where(prefCounted).length;
    final n = areas.where(counted).length;

    /// 段階別の内訳（一番上の段階で数える）
    List<Widget> breakdown(List<Region> list, {bool prefecture = false}) => [
      Text('段階別の内訳（一番上の段階で数える）', style: t.titleSmall),
      const SizedBox(height: 4),
      for (final s in VisitStatus.values.reversed)
        _CountRow(
          color: s.color,
          label: s.labelFor(prefecture: prefecture),
          count: list.where((a) => top(a) == s).length,
          total: list.length,
        ),
      _CountRow(
        color: VisitStatus.unvisitedColor,
        label: VisitStatus.unvisitedLabel,
        count: list.where((a) => top(a) == null).length,
        total: list.length,
      ),
    ];

    // 都道府県別（中心都市の都道府県で1回だけ数える）
    final prefRows = <(String, int, int)>[];
    for (var i = 1; i <= 47; i++) {
      final code = i.toString().padLeft(2, '0');
      final inPref = areas.where((a) => a.pref == code).toList();
      if (inPref.isEmpty) continue;
      prefRows.add((code, inPref.where(counted).length, inPref.length));
    }

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
      child: Text(title, style: t.titleLarge),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('統計')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          section('都道府県'),
          _levelChips(_prefLevel, (s) => _prefLevel = s, prefecture: true),
          const SizedBox(height: 12),
          Text(
            '${_levelLabel(_prefLevel, prefecture: true)}　$prefN / ${prefs.length} 都道府県（${_pct(prefN, prefs.length)}）',
            style: t.headlineSmall,
          ),
          const SizedBox(height: 8),
          _bar(prefN / prefs.length, color: _prefLevel.color, height: 8),
          const SizedBox(height: 8),
          for (final region in regionNames)
            Builder(
              builder: (_) {
                final group = prefs.where((p) => p.region == region).toList();
                final m = group.where(prefCounted).length;
                return Text('$region: $m / ${group.length}');
              },
            ),
          const SizedBox(height: 16),
          ...breakdown(prefs, prefecture: true),
          section('都市圏'),
          _levelChips(_level, (s) => _level = s),
          const SizedBox(height: 12),
          Text(
            '${_levelLabel(_level)}　$n / ${areas.length} 都市圏（${_pct(n, areas.length)}）',
            style: t.headlineSmall,
          ),
          const SizedBox(height: 8),
          _bar(n / areas.length, color: _level.color, height: 8),
          const SizedBox(height: 8),
          for (final metro in [true, false])
            Builder(
              builder: (_) {
                final group = areas
                    .where((a) => a.isMetropolitan == metro)
                    .toList();
                final m = group.where(counted).length;
                return Text(
                  '${metro ? '大都市雇用圏' : '小都市雇用圏'}: $m / ${group.length}（${_pct(m, group.length)}）',
                );
              },
            ),
          const SizedBox(height: 16),
          ...breakdown(areas),
          section('都市圏の都道府県別（中心都市の所在地で集計）'),
          Text('${_levelLabel(_level)}の都市圏の数', style: t.bodySmall),
          const SizedBox(height: 8),
          for (final (code, m, d) in prefRows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: 72, child: Text(prefectureName(code))),
                  SizedBox(
                    width: 96,
                    child: Text('$m / $d 都市圏', textAlign: TextAlign.right),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: _bar(m / d, color: _level.color)),
                ],
              ),
            ),
          section('鉄道'),
          _RailStats(graph: widget.graph, ridden: store.riddenSegments),
          section('高速道路'),
          _ExpresswayStats(
            graph: widget.expressway,
            driven: store.riddenSegments,
          ),
        ],
      ),
    );
  }
}

/// 鉄道の統計。事業者種別ごとの合計と、開くと事業者ごとの合計・路線ごとの乗車距離・比率（S-5-3）
class _RailStats extends StatelessWidget {
  const _RailStats({required this.graph, required this.ridden});

  final RailGraph graph;
  final Set<String> ridden;

  static String _km(double v) => v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final byType = <String, List<RailRoute>>{};
    final closed = <RailRoute>[];
    for (final r in graph.routes) {
      (r.isClosed ? closed : byType.putIfAbsent(r.operatorType, () => [])).add(
        r,
      );
    }
    double done(Iterable<RailRoute> rs) =>
        rs.fold(0, (a, r) => a + r.riddenKm(ridden));
    double total(Iterable<RailRoute> rs) => rs.fold(0, (a, r) => a + r.km);
    final active = byType.values.expand((e) => e);
    final allDone = done(active), allTotal = total(active);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '乗車 ${allDone.toStringAsFixed(0)} / ${allTotal.toStringAsFixed(0)} km'
          '（${_StatsScreenState._pct(allDone, allTotal)}）',
          style: t.headlineSmall,
        ),
        const SizedBox(height: 8),
        _StatsScreenState._bar(allDone / allTotal, height: 8),
        const SizedBox(height: 8),
        Text('事業者種別をタップすると路線ごとの内訳を表示します', style: t.bodySmall),
        for (final type in RailRoute.operatorTypeOrder)
          if (byType[type] case final routes?)
            _routeGroup(context, type, routes),
        if (closed.isNotEmpty) _routeGroup(context, '廃線', closed),
      ],
    );
  }

  Widget _routeGroup(BuildContext context, String title, List<RailRoute> rs) {
    final t = Theme.of(context).textTheme;
    final routes = [...rs]..sort((a, b) => a.compareTo(b));
    final d = routes.fold<double>(0, (a, r) => a + r.riddenKm(ridden));
    final tot = routes.fold<double>(0, (a, r) => a + r.km);
    final complete = routes.where((r) => r.isComplete(ridden)).length;
    // 事業者ごとの合計（見出しに出す）
    final opDone = <String, double>{}, opTotal = <String, double>{};
    for (final r in routes) {
      opDone[r.operator] = (opDone[r.operator] ?? 0) + r.riddenKm(ridden);
      opTotal[r.operator] = (opTotal[r.operator] ?? 0) + r.km;
    }
    final children = <Widget>[];
    String? op;
    for (final r in routes) {
      if (r.operator != op) {
        final o = op = r.operator;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        o,
                        style: t.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${_km(opDone[o]!)} / ${_km(opTotal[o]!)} km'
                      '（${_StatsScreenState._pct(opDone[o]!, opTotal[o]!)}）',
                      style: t.titleSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                _StatsScreenState._bar(opDone[o]! / opTotal[o]!, height: 4),
              ],
            ),
          ),
        );
      }
      final rk = r.riddenKm(ridden);
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(r.line, overflow: TextOverflow.ellipsis),
                  ),
                  if (r.isComplete(ridden))
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(Icons.check_circle, size: 16),
                    ),
                  Text(
                    '${_km(rk)} / ${_km(r.km)} km'
                    '（${_StatsScreenState._pct(rk, r.km)}）',
                    style: t.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              _StatsScreenState._bar(r.km == 0 ? 0 : rk / r.km, height: 4),
            ],
          ),
        ),
      );
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_km(d)} / ${_km(tot)} km（${_StatsScreenState._pct(d, tot)}）'
            '・完乗 $complete / ${routes.length} 路線',
          ),
          const SizedBox(height: 2),
          _StatsScreenState._bar(tot == 0 ? 0 : d / tot),
        ],
      ),
      children: children,
    );
  }
}

/// 高速道路の統計。路線種別ごとの合計と、開くと路線ごとの走行距離・比率
class _ExpresswayStats extends StatelessWidget {
  const _ExpresswayStats({required this.graph, required this.driven});

  final ExpresswayGraph graph;
  final Set<String> driven;

  static String _km(double v) => v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // 全体は区間で数える（複数の路線が同じ区間を持っても1回だけ数える）
    final segs = graph.segments.values;
    final allTotal = segs.fold<double>(0, (a, s) => a + s.km);
    final allDone = segs
        .where((s) => driven.contains(s.id))
        .fold<double>(0, (a, s) => a + s.km);
    final byGroup = <String, List<ExpresswayRoute>>{};
    for (final r in graph.routes) {
      byGroup.putIfAbsent(r.group, () => []).add(r);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '走行 ${allDone.toStringAsFixed(0)} / ${allTotal.toStringAsFixed(0)} km'
          '（${_StatsScreenState._pct(allDone, allTotal)}）',
          style: t.headlineSmall,
        ),
        const SizedBox(height: 8),
        _StatsScreenState._bar(
          allTotal == 0 ? 0 : allDone / allTotal,
          height: 8,
        ),
        const SizedBox(height: 8),
        Text('路線の種別をタップすると路線ごとの内訳を表示します', style: t.bodySmall),
        for (final group in ExpresswayRoute.roadTypeGroups)
          if (byGroup[group] case final routes?)
            _routeGroup(context, group, routes),
      ],
    );
  }

  Widget _routeGroup(
    BuildContext context,
    String title,
    List<ExpresswayRoute> rs,
  ) {
    final t = Theme.of(context).textTheme;
    final routes = [...rs]..sort((a, b) => a.compareTo(b));
    final d = routes.fold<double>(0, (a, r) => a + r.riddenKm(driven));
    final tot = routes.fold<double>(0, (a, r) => a + r.km);
    final complete = routes.where((r) => r.isComplete(driven)).length;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_km(d)} / ${_km(tot)} km（${_StatsScreenState._pct(d, tot)}）'
            '・走破 $complete / ${routes.length} 路線',
          ),
          const SizedBox(height: 2),
          _StatsScreenState._bar(tot == 0 ? 0 : d / tot),
        ],
      ),
      children: [
        for (final r in routes)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(r.name, overflow: TextOverflow.ellipsis),
                    ),
                    if (r.isComplete(driven))
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(Icons.check_circle, size: 16),
                      ),
                    Text(
                      '${_km(r.riddenKm(driven))} / ${_km(r.km)} km'
                      '（${_StatsScreenState._pct(r.riddenKm(driven), r.km)}）',
                      style: t.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                _StatsScreenState._bar(
                  r.km == 0 ? 0 : r.riddenKm(driven) / r.km,
                  height: 4,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.color,
    required this.label,
    required this.count,
    required this.total,
  });

  final Color color;
  final String label;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Container(width: 14, height: 14, color: color),
        const SizedBox(width: 8),
        SizedBox(width: 64, child: Text(label)),
        SizedBox(width: 48, child: Text('$count', textAlign: TextAlign.right)),
        const SizedBox(width: 12),
        Expanded(
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : count / total,
            color: color,
            minHeight: 10,
          ),
        ),
      ],
    ),
  );
}
